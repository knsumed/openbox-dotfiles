use crate::config::ScreenCfg;
use serde::Serialize;
use std::process::Command;
use x11rb::connection::Connection;
use x11rb::protocol::randr::{self, ConnectionExt as _, ModeFlag, Rotation, SetConfig};
use x11rb::rust_connection::RustConnection;

#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Screen {
    pub name: String,
    pub connected: bool,
    pub on: bool,
    pub primary: bool,
    pub x: i32,
    pub y: i32,
    pub width: u32,
    pub height: u32,
    pub hz: f64,
    pub rotate: String,
    /// Sizes as seen on the desk: swapped when the screen stands on its side.
    pub modes: Vec<Mode>,
}
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Mode {
    pub width: u32,
    pub height: u32,
    pub hz: Vec<f64>,
}

fn sideways(rotate: &str) -> bool {
    matches!(rotate, "left" | "right")
}
fn turned(rotate: &str, w: u32, h: u32) -> (u32, u32) {
    if sideways(rotate) { (h, w) } else { (w, h) }
}

fn rate(m: &randr::ModeInfo) -> f64 {
    let mut lines = m.vtotal as f64;
    if m.mode_flags.contains(ModeFlag::DOUBLE_SCAN) {
        lines *= 2.0;
    }
    if m.mode_flags.contains(ModeFlag::INTERLACE) {
        lines /= 2.0;
    }
    let total = m.htotal as f64 * lines;
    if total == 0.0 { 0.0 } else { (m.dot_clock as f64 / total * 100.0).round() / 100.0 }
}

pub fn read(conn: &RustConnection, root: u32) -> Result<Vec<Screen>, Box<dyn std::error::Error>> {
    let res = conn.randr_get_screen_resources_current(root)?.reply()?;
    let primary = conn.randr_get_output_primary(root)?.reply()?.output;
    let mode = |id: u32| res.modes.iter().find(|m| m.id == id);
    let mut out = Vec::new();
    for &o in &res.outputs {
        let i = conn.randr_get_output_info(o, res.config_timestamp)?.reply()?;
        if i.connection != randr::Connection::CONNECTED {
            continue;
        }
        let mut s = Screen { name: String::from_utf8_lossy(&i.name).into(), connected: true, primary: o == primary, ..Screen::default() };
        let crtc = if i.crtc != 0 { Some(conn.randr_get_crtc_info(i.crtc, res.config_timestamp)?.reply()?) } else { None };
        s.rotate = match &crtc {
            Some(c) if c.rotation.contains(Rotation::ROTATE90) => "left",
            Some(c) if c.rotation.contains(Rotation::ROTATE180) => "inverted",
            Some(c) if c.rotation.contains(Rotation::ROTATE270) => "right",
            _ => "normal",
        }
        .into();
        for m in i.modes.iter().filter_map(|m| mode(*m)) {
            let ((w, h), hz) = (turned(&s.rotate, m.width as u32, m.height as u32), rate(m));
            match s.modes.iter_mut().find(|x| (x.width, x.height) == (w, h)) {
                Some(x) if !x.hz.contains(&hz) => x.hz.push(hz),
                Some(_) => {}
                None => s.modes.push(Mode { width: w, height: h, hz: vec![hz] }),
            }
        }
        for m in &mut s.modes {
            m.hz.sort_by(|a, b| b.total_cmp(a));
        }
        s.modes.sort_by_key(|m| std::cmp::Reverse((m.width * m.height, m.width)));
        if let Some(c) = crtc {
            if c.status == SetConfig::SUCCESS && c.mode != 0 {
                s.on = true;
                (s.x, s.y, s.width, s.height) = (c.x as i32, c.y as i32, c.width as u32, c.height as u32);
                s.hz = mode(c.mode).map(rate).unwrap_or(0.0);
            }
        }
        out.push(s);
    }
    Ok(out)
}

pub fn layout(now: &[Screen]) -> Vec<ScreenCfg> {
    now.iter().map(|s| ScreenCfg { name: s.name.clone(), on: s.on, primary: s.primary, x: s.x, y: s.y, width: s.width, height: s.height, hz: s.hz, rotate: s.rotate.clone() }).collect()
}

/// xrandr arguments for a layout, or why it is refused. Screens no longer plugged in are skipped.
pub fn arguments(want: &[ScreenCfg], now: &[Screen]) -> Result<Vec<String>, String> {
    let known: Vec<(&ScreenCfg, &Screen)> = want.iter().filter_map(|w| now.iter().find(|s| s.name == w.name).map(|s| (w, s))).collect();
    let on: Vec<_> = known.iter().filter(|(w, _)| w.on).collect();
    // A connected screen the layout does not mention keeps its state, so it counts as lit.
    let untouched = now.iter().any(|s| s.on && !known.iter().any(|(w, _)| w.name == s.name));
    if on.is_empty() && !untouched {
        return Err("At least one screen must stay on".into());
    }
    let (x0, y0) = (on.iter().map(|w| w.0.x).min().unwrap_or(0), on.iter().map(|w| w.0.y).min().unwrap_or(0));
    let main = on.iter().find(|w| w.0.primary).or(on.first()).map(|w| w.0.name.as_str());
    let mut args = Vec::new();
    for (w, s) in &known {
        args.extend(["--output".into(), w.name.clone()]);
        if !w.on {
            args.push("--off".into());
            continue;
        }
        let rotate = if w.rotate.is_empty() { &s.rotate } else { &w.rotate };
        let (mw, mh) = turned(rotate, w.width, w.height);
        let mode = s.modes.iter().find(|m| turned(&s.rotate, m.width, m.height) == (mw, mh)).ok_or(format!("{} does not support {}x{}", w.name, w.width, w.height))?;
        let hz = mode.hz.iter().min_by(|a, b| (*a - w.hz).abs().total_cmp(&(*b - w.hz).abs())).ok_or("No refresh rate")?;
        args.extend(["--mode".into(), format!("{mw}x{mh}"), "--rate".into(), format!("{hz:.2}"), "--pos".into(), format!("{}x{}", w.x - x0, w.y - y0)]);
        if !rotate.is_empty() {
            args.extend(["--rotate".into(), rotate.clone()]);
        }
        if main == Some(w.name.as_str()) {
            args.push("--primary".into());
        }
    }
    Ok(args)
}

pub fn apply(want: &[ScreenCfg], now: &[Screen]) -> Result<(), String> {
    let args = arguments(want, now)?;
    if args.is_empty() {
        return Ok(());
    }
    let out = Command::new("xrandr").args(&args).output().map_err(|e| format!("xrandr: {e}"))?;
    if out.status.success() { Ok(()) } else { Err(format!("Screens not changed: {}", String::from_utf8_lossy(&out.stderr).trim())) }
}

/// Lights every connected screen, for when the only lit one was unplugged.
pub fn light_all() {
    let _ = Command::new("xrandr").arg("--auto").status();
}

pub fn screen_conn() -> Result<(RustConnection, u32), Box<dyn std::error::Error>> {
    let (c, n) = x11rb::connect(None)?;
    let root = c.setup().roots[n].root;
    Ok((c, root))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn screen(name: &str, on: bool) -> Screen {
        Screen {
            name: name.into(), connected: true, on, width: 1920, height: 1080, hz: 60.0,
            modes: vec![Mode { width: 1920, height: 1080, hz: vec![144.0, 59.94] }, Mode { width: 1280, height: 720, hz: vec![60.0] }],
            ..Screen::default()
        }
    }
    fn want(name: &str, on: bool, x: i32) -> ScreenCfg {
        ScreenCfg { name: name.into(), on, primary: false, x, y: 0, width: 1920, height: 1080, hz: 60.0, rotate: String::new() }
    }

    #[test]
    fn layout_becomes_arguments() {
        let now = [screen("A", true), screen("B", true)];
        let a = arguments(&[want("A", true, -1920), want("B", true, 0)], &now).unwrap().join(" ");
        assert_eq!(a, "--output A --mode 1920x1080 --rate 59.94 --pos 0x0 --primary --output B --mode 1920x1080 --rate 59.94 --pos 1920x0");
        let a = arguments(&[want("A", false, 0), want("B", true, 500)], &now).unwrap().join(" ");
        assert_eq!(a, "--output A --off --output B --mode 1920x1080 --rate 59.94 --pos 0x0 --primary");
    }

    #[test]
    fn never_leaves_everything_dark() {
        let now = [screen("A", true), screen("B", false)];
        assert!(arguments(&[want("A", false, 0), want("B", false, 0)], &now).is_err());
        assert!(arguments(&[want("A", false, 0)], &now).is_err());
        // Saved for two screens, the lit one is unplugged and the other was saved as off.
        assert!(arguments(&[want("GONE", true, 0), want("A", false, 0), want("B", false, 0)], &now).is_err());
    }

    #[test]
    fn unplugged_screens_are_skipped() {
        let a = arguments(&[want("GONE", true, 0), want("A", true, 1920)], &[screen("A", true)]).unwrap().join(" ");
        assert_eq!(a, "--output A --mode 1920x1080 --rate 59.94 --pos 0x0 --primary");
        assert_eq!(arguments(&[want("GONE", true, 0)], &[screen("A", true)]).unwrap(), Vec::<String>::new());
    }

    #[test]
    fn unknown_modes_are_refused() {
        let w = ScreenCfg { width: 999, ..want("A", true, 0) };
        assert!(arguments(&[w], &[screen("A", true)]).unwrap_err().contains("999"));
    }

    #[test]
    fn rotated_screens_can_come_back() {
        let mut a = screen("A", true);
        (a.rotate, a.width, a.height) = ("left".into(), 1080, 1920);
        a.modes = vec![Mode { width: 1080, height: 1920, hz: vec![60.0] }];
        let before = layout(&[a.clone()]);
        let expected = "--output A --mode 1920x1080 --rate 60.00 --pos 0x0 --rotate left --primary";
        assert_eq!(arguments(&before, &[a]).unwrap().join(" "), expected);
        // Once off, the screen reports no rotation any more.
        let off = Screen { rotate: "normal".into(), on: false, modes: vec![Mode { width: 1920, height: 1080, hz: vec![60.0] }], ..screen("A", false) };
        assert_eq!(arguments(&before, &[off]).unwrap().join(" "), expected);
    }

    #[test]
    fn layout_is_reversible() {
        let mut b = screen("B", true);
        b.x = 1920;
        let now = [screen("A", true), b];
        assert!(arguments(&layout(&now), &now).unwrap().join(" ").contains("--output B --mode 1920x1080 --rate 59.94 --pos 1920x0"));
    }
}
