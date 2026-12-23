use crate::config::{cache_dir, data_dir, Config};
use crate::screens::Screen;
use serde::Serialize;
use std::fs;
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

fn silent(cmd: &str) -> Command {
    let mut c = Command::new(cmd);
    c.stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
    c
}
fn succeeds(cmd: &str, args: &[&str]) -> Result<(), String> {
    match silent(cmd).args(args).status() {
        Ok(s) if s.success() => Ok(()),
        Ok(s) => Err(format!("{cmd} failed ({s})")),
        Err(e) => Err(format!("{cmd}: {e}")),
    }
}

// ---- wallpapers

fn is_image(p: &Path) -> bool {
    p.extension().and_then(|e| e.to_str()).is_some_and(|e| matches!(e.to_lowercase().as_str(), "jpg" | "jpeg" | "png" | "webp"))
}

pub fn wallpapers() -> Vec<String> {
    let mut v: Vec<PathBuf> = fs::read_dir(data_dir().join("wallpapers")).into_iter().flatten().flatten().map(|e| e.path()).filter(|p| is_image(p)).collect();
    // The user's own Jinx picture leads, as in the mockup.
    v.sort_by_key(|p| (["jinx", "iris"].iter().position(|n| p.file_stem().is_some_and(|s| s == *n)).unwrap_or(9), p.clone()));
    v.into_iter().map(|p| p.to_string_lossy().into()).collect()
}

/// The configured wallpaper, or the first available one when it is gone.
pub fn resolve(c: &Config) -> String {
    if Path::new(&c.wallpaper).is_file() { c.wallpaper.clone() } else { wallpapers().into_iter().next().unwrap_or_default() }
}

pub fn add_wallpaper(src: &str) -> Result<String, String> {
    let src = Path::new(src.strip_prefix("file://").unwrap_or(src));
    if !is_image(src) {
        return Err("Choose a JPEG, PNG or WebP picture".into());
    }
    image::ImageReader::open(src).and_then(|r| r.with_guessed_format()).map_err(|e| e.to_string())?.decode().map_err(|_| "This picture cannot be read".to_string())?;
    let dir = data_dir().join("wallpapers");
    fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    let (stem, ext) = (src.file_stem().unwrap_or_default().to_string_lossy(), src.extension().unwrap_or_default().to_string_lossy());
    let dest = (0..).map(|i| dir.join(if i == 0 { format!("{stem}.{ext}") } else { format!("{stem}-{i}.{ext}") })).find(|p| !p.exists()).unwrap();
    fs::copy(src, &dest).map_err(|e| e.to_string())?;
    Ok(dest.to_string_lossy().into())
}

/// The part of a picture that fills the screen, from the top: a tall one loses its bottom, not a head.
fn cover(iw: u32, ih: u32, w: u32, h: u32) -> (u32, u32, u32) {
    let (iw, ih, w, h) = (iw as u64, ih as u64, w.max(1) as u64, h.max(1) as u64);
    let (cw, ch) = if iw * h > ih * w { (ih * w / h, ih) } else { (iw, iw * h / w) };
    (((iw - cw) / 2) as u32, cw.max(1) as u32, ch.max(1) as u32)
}

/// A copy at the exact size of the screen; feh leaves a thin line when it scales by itself.
fn fitted(path: &str, w: u32, h: u32) -> Option<PathBuf> {
    let (iw, ih) = image::image_dimensions(path).ok()?;
    if (iw, ih) == (w, h) {
        return None;
    }
    let time = fs::metadata(path).and_then(|m| m.modified()).ok()?.duration_since(std::time::UNIX_EPOCH).ok()?.as_secs();
    let stem = Path::new(path).file_stem()?.to_string_lossy().into_owned();
    let out = cache_dir().join(format!("wall/{stem}-{time}-{iw}x{ih}-{w}x{h}.png"));
    if !out.exists() {
        fs::create_dir_all(out.parent()?).ok()?;
        let tmp = out.with_extension("tmp");
        let (x, cw, ch) = cover(iw, ih, w, h);
        let img = image::ImageReader::open(path).ok()?.with_guessed_format().ok()?.decode().ok()?;
        let img = img.crop_imm(x, 0, cw, ch).resize_exact(w, h, image::imageops::FilterType::CatmullRom);
        img.to_rgb8().save_with_format(&tmp, image::ImageFormat::Png).ok()?;
        fs::rename(&tmp, &out).ok()?;
    }
    Some(out)
}

pub fn set_wallpaper(path: &str, screens: &[Screen]) -> Result<(), String> {
    if path.is_empty() {
        return Err("No wallpaper found".into());
    }
    let files: Vec<PathBuf> = screens.iter().filter(|s| s.on).map(|s| fitted(path, s.width, s.height).unwrap_or(path.into())).collect();
    let mut c = silent("feh");
    c.args(["--no-fehbg", "--bg-fill"]);
    if files.is_empty() { c.arg(path) } else { c.args(files) };
    match c.status() {
        Ok(s) if s.success() => Ok(()),
        Ok(_) => Err("The wallpaper could not be shown".into()),
        Err(e) => Err(format!("feh: {e}")),
    }
}

// ---- brightness

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Light {
    pub id: String,
    pub name: String,
    pub value: u32,
}

/// (display number, connector) for each monitor in `ddcutil detect --terse`.
fn parse_detect(out: &str) -> Vec<(String, String)> {
    let mut v = Vec::new();
    let mut display = None;
    for l in out.lines() {
        if let Some(n) = l.strip_prefix("Display ") {
            display = Some(n.trim().to_string());
        } else if l.starts_with("Invalid") {
            display = None;
        } else if let (Some(c), Some(d)) = (l.trim().strip_prefix("DRM connector:").or(l.trim().strip_prefix("DRM_connector:")), &display) {
            let name = c.trim();
            let name = name.split_once('-').filter(|(a, _)| a.starts_with("card")).map_or(name, |(_, b)| b);
            v.push((d.clone(), name.to_string()));
            display = None;
        }
    }
    v
}
/// "VCP 10 C 70 100" gives 70 %.
fn parse_vcp(out: &str) -> Option<u32> {
    let f: Vec<&str> = out.split_whitespace().collect();
    let (now, max): (u32, u32) = (f.get(3)?.parse().ok()?, f.get(4)?.parse().ok()?);
    (f.first() == Some(&"VCP") && max > 0).then(|| (now * 100 / max).min(100))
}

fn output(cmd: &str, args: &[&str]) -> Option<String> {
    let o = Command::new(cmd).args(args).stdin(Stdio::null()).stderr(Stdio::null()).output().ok()?;
    o.status.success().then(|| String::from_utf8_lossy(&o.stdout).into())
}

/// Slow: asks every external monitor over DDC.
pub fn lights() -> Vec<Light> {
    let mut v = Vec::new();
    for e in fs::read_dir("/sys/class/backlight").into_iter().flatten().flatten() {
        let n = |f: &str| fs::read_to_string(e.path().join(f)).ok()?.trim().parse::<u64>().ok();
        if let (Some(now), Some(max @ 1..)) = (n("brightness"), n("max_brightness")) {
            v.push(Light { id: format!("sys:{}", e.file_name().to_string_lossy()), name: "Built-in display".into(), value: (now * 100 / max) as u32 });
        }
    }
    for (d, name) in parse_detect(&output("ddcutil", &["detect", "--terse"]).unwrap_or_default()) {
        if let Some(value) = output("ddcutil", &["--display", &d, "getvcp", "10", "--terse"]).as_deref().and_then(parse_vcp) {
            v.push(Light { id: format!("ddc:{d}"), name, value });
        }
    }
    v
}

pub fn set_light(id: &str, value: u32) -> Result<(), String> {
    let value = value.min(100);
    match id.split_once(':') {
        // 1 % at least: 0 turns some laptop panels fully off.
        Some(("sys", dev)) => succeeds("brightnessctl", &["-q", "-d", dev, "set", &format!("{}%", value.max(1))]),
        Some(("ddc", d)) if d.parse::<u32>().is_ok() => succeeds("ddcutil", &["--display", d, "setvcp", "10", &value.to_string()]),
        _ => Err("Unknown screen".into()),
    }
}

// ---- session

fn lock_image() -> Option<String> {
    let p = data_dir().join("lock.jpg");
    if p.is_file() { Some(p.to_string_lossy().into()) } else { Some(resolve(&Config::load(&crate::config::path()).unwrap_or_default())).filter(|s| !s.is_empty()) }
}

/// Resizing for the screens takes seconds, so it is done ahead of time.
pub fn prepare_lock(screens: &[Screen]) {
    let Some(img) = lock_image() else { return };
    let time = fs::metadata(&img).and_then(|m| m.modified()).ok();
    let stamp = format!("{img} {time:?} {:?}", screens.iter().filter(|s| s.on).map(|s| (s.x, s.y, s.width, s.height)).collect::<Vec<_>>());
    let file = cache_dir().join("lock-stamp");
    if fs::read_to_string(&file).is_ok_and(|s| s == stamp) {
        return;
    }
    if succeeds("betterlockscreen", &["-u", &img, "--fx", ""]).is_ok() {
        let _ = crate::config::write_atomic(&file, &stamp);
    }
}

pub fn lock() -> Result<(), String> {
    let c = Config::load(&crate::config::path()).unwrap_or_default();
    // The picture is dark, whatever the desktop theme is.
    let k = crate::theme::colors(&Config { dark: true, wallpaper: resolve(&c), ..c }).0;
    let col = |c: &str| format!("{}ff", &c[1..]);
    let (primary, secondary, text, track) = (col(&k.primary), col(&k.secondary), col(&k.text), col(&k.surface2));
    let args = [
        "--ind-pos=x+w*0.42:y+h*0.875".into(), "--radius=80".into(), "--ring-width=9".into(),
        "--inside-color=00000000".into(), "--insidever-color=00000000".into(), "--insidewrong-color=00000000".into(),
        format!("--ring-color={track}"), format!("--ringver-color={primary}"), format!("--ringwrong-color={secondary}"),
        format!("--keyhl-color={primary}"), format!("--bshl-color={secondary}"), "--separator-color=00000000".into(), "--line-uses-inside".into(), "--force-clock".into(),
        "--pass-media-keys".into(), "--pass-screen-keys".into(), "--pass-volume-keys".into(),
        "--time-pos=x+w*0.49:y+h*0.885".into(), "--time-align=1".into(), "--time-size=92".into(), "--time-font=Outfit".into(), format!("--time-color={text}"), "--time-str=%H:%M".into(),
        "--date-pos=x+w*0.492:y+h*0.925".into(), "--date-align=1".into(), "--date-size=24".into(), "--date-font=Outfit".into(), format!("--date-color={text}"), "--date-str=%A %-d %B".into(),
        "--greeter-text=".into(), "--verif-text=".into(), "--wrong-text=".into(), "--noinput-text=".into(), "--lock-text=".into(), "--lockfailed-text=".into(),
    ];
    let mut args: Vec<String> = args.into();
    let picture = cache_dir().with_file_name("betterlockscreen/current/lock_resize.png");
    if picture.is_file() {
        args.push(format!("--image={}", picture.display()));
    }
    run_lock(&args, &["--color=0a0818"])
}

/// xss-lock delays sleep until every copy of this descriptor is closed.
fn release_sleep() {
    use std::os::fd::{FromRawFd, OwnedFd};
    if let Some(fd) = std::env::var("XSS_SLEEP_LOCK_FD").ok().and_then(|v| v.parse::<i32>().ok()).filter(|fd| *fd > 2) {
        // SAFETY: xss-lock opened it for us and nothing else here uses it.
        drop(unsafe { OwnedFd::from_raw_fd(fd) });
    }
}

/// betterlockscreen only prepares the picture: it reports success even when nothing was locked.
fn run_lock(pretty: &[String], plain: &[&str]) -> Result<(), String> {
    // Ends once unlocked. Never leave the session open because the pretty version failed.
    if let Ok(mut lock) = Command::new("i3lock-color").arg("--nofork").args(plain).args(pretty).spawn() {
        // Refused options end it at once. After that, sleep may go on as soon as the lock is up.
        std::thread::sleep(std::time::Duration::from_millis(400));
        if matches!(lock.try_wait(), Ok(None)) {
            release_sleep();
        }
        if lock.wait().is_ok_and(|s| s.success()) {
            return Ok(());
        }
    }
    let r = succeeds("i3lock-color", &[&["--nofork"], plain].concat());
    // The second try also fails when our own lock is already there. Processes that ended do not count.
    let me = fs::metadata("/proc/self").map(|m| std::os::unix::fs::MetadataExt::uid(&m).to_string()).unwrap_or_default();
    if r.is_ok() || succeeds("pgrep", &["-u", &me, "-r", "S,R,D", "-x", "i3lock-color"]).is_ok() {
        return Ok(());
    }
    r.map_err(|e| format!("The screen could not be locked: {e}"))
}

pub fn power(action: &str) -> Result<(), String> {
    match action {
        "sleep" => succeeds("systemctl", &["suspend"]), // xss-lock locks first
        "reboot" => succeeds("systemctl", &["reboot"]),
        "poweroff" => succeeds("systemctl", &["poweroff"]),
        _ => succeeds("openbox", &["--exit"]),
    }
}

/// Starts the interface with the icon variant that fits the theme.
pub fn shell() -> Result<(), String> {
    let c = Config::load(&crate::config::path()).unwrap_or_default();
    let e = Command::new("qs").args(["-p", &data_dir().join("shell").to_string_lossy()]).env("QT_QPA_PLATFORM", "xcb").env("QS_ICON_THEME", crate::render::icon_theme(c.dark)).exec();
    Err(format!("Quickshell: {e}"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn wallpapers_cover_the_screen() {
        assert_eq!(cover(1920, 1200, 1920, 1080), (0, 1920, 1080));
        assert_eq!(cover(4000, 1000, 1000, 1000), (1500, 1000, 1000));
        assert_eq!(cover(1, 1, 1920, 1080), (0, 1, 1));
    }

    #[test]
    fn reads_ddcutil() {
        let out = "Display 1\n   I2C bus:          /dev/i2c-4\n   DRM connector:    card1-DP-1\n   Monitor: X:Y:Z\n\nInvalid display\n   DRM connector:    card1-eDP-1\n\nDisplay 2\n   DRM_connector:    card0-HDMI-A-1\n";
        assert_eq!(parse_detect(out), [("1".into(), "DP-1".into()), ("2".into(), "HDMI-A-1".into())]);
        assert_eq!(parse_vcp("VCP 10 C 35 50"), Some(70));
        for bad in ["", "VCP 10 ERR", "VCP 10 C 5 0"] {
            assert_eq!(parse_vcp(bad), None);
        }
    }

    #[test]
    fn rejects_unknown_lights() {
        for id in ["", "sys", "ddc:1; rm", "x:1"] {
            assert!(set_light(id, 50).is_err());
        }
    }
}
