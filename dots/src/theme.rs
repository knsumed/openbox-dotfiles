use crate::config::{is_hex, Config};
use serde::Serialize;
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::time::SystemTime;

type Rgb = [f64; 3];

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Colors {
    pub bg: String,
    pub surface: String,
    pub surface2: String,
    pub text: String,
    pub muted: String,
    pub primary: String,
    pub on_primary: String,
    pub secondary: String,
    pub on_secondary: String,
    pub accent: String,
    pub copper: String,
    pub bar: String,
    pub on_bar: String,
}

/// surface, bg, text, muted, primary, secondary, surface2, accent, copper
type Pal = [&'static str; 9];
/// id, name, dark, light
const PALETTES: [(&str, &str, Pal, Pal); 7] = [
    ("jinx", "Jinx",
     ["#1a1730", "#100d20", "#eeecfa", "#aca8cc", "#3db4ee", "#f364b6", "#3b3660", "#b4e04a", "#d99b6c"],
     ["#f5f2fd", "#e5e0f7", "#1d1935", "#534c78", "#0b639a", "#a81f6c", "#cac3e8", "#486000", "#874c22"]),
    ("catppuccin", "Catppuccin",
     ["#1e1e2e", "#11111b", "#cdd6f4", "#a6adc8", "#cba6f7", "#f2a7b3", "#45475a", "#cba6f7", "#f2a7b3"],
     ["#eff1f5", "#dce0e8", "#4c4f69", "#5c5f77", "#8839ef", "#c43450", "#c6cad5", "#8839ef", "#c43450"]),
    ("gruvbox", "Gruvbox",
     ["#282828", "#1d2021", "#ebdbb2", "#bdae93", "#fabd2f", "#fe8f55", "#504945", "#fabd2f", "#fe8f55"],
     ["#fbf1c7", "#ebdbb2", "#3c3836", "#665c54", "#8f5300", "#af3a03", "#d5c4a1", "#8f5300", "#af3a03"]),
    ("nord", "Nord",
     ["#2e3440", "#242933", "#eceff4", "#aeb7c8", "#88c0d0", "#e0967f", "#4c566a", "#88c0d0", "#e0967f"],
     ["#eceff4", "#dde3ec", "#2e3440", "#4c566a", "#45658f", "#a34b36", "#c3ccd9", "#45658f", "#a34b36"]),
    ("rose-pine", "Rosé Pine",
     ["#1f1d2e", "#14121f", "#e0def4", "#a6a2c0", "#c4a7e7", "#ebbcba", "#403d52", "#c4a7e7", "#ebbcba"],
     ["#fffaf3", "#f2e9e1", "#464261", "#6a6582", "#286983", "#a8506a", "#d5cfd2", "#286983", "#a8506a"]),
    ("tokyo-night", "Tokyo Night",
     ["#1f2335", "#16161e", "#c0caf5", "#9aa5ce", "#7aa2f7", "#ff9e64", "#3b4261", "#7aa2f7", "#ff9e64"],
     ["#e1e2e7", "#d0d5e3", "#343b58", "#4f587d", "#2a58ad", "#9a4408", "#b4bad0", "#2a58ad", "#9a4408"]),
    ("everforest", "Everforest",
     ["#2d353b", "#232a2e", "#d3c6aa", "#a7ad9c", "#a7c080", "#e69875", "#48525a", "#a7c080", "#e69875"],
     ["#fdf6e3", "#efebd4", "#44525a", "#616c5a", "#5a6d00", "#a84a18", "#d8d3ba", "#5a6d00", "#a84a18"]),
];

pub fn palette(id: &str) -> Option<[Pal; 2]> {
    PALETTES.iter().find(|p| p.0 == id).map(|p| [p.2, p.3])
}

fn parse(hex: &str) -> Rgb {
    let b = |i: usize| u8::from_str_radix(hex.get(i..i + 2).unwrap_or("00"), 16).unwrap_or(0) as f64 / 255.0;
    [b(1), b(3), b(5)]
}
fn hex(c: Rgb) -> String {
    let b = |v: f64| (v.clamp(0.0, 1.0) * 255.0).round() as u8;
    format!("#{:02x}{:02x}{:02x}", b(c[0]), b(c[1]), b(c[2]))
}
fn linear(v: f64) -> f64 {
    if v <= 0.04045 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) }
}
fn gamma(v: f64) -> f64 {
    if v <= 0.0031308 { v * 12.92 } else { 1.055 * v.powf(1.0 / 2.4) - 0.055 }
}

fn to_oklab(c: Rgb) -> [f64; 3] {
    let [r, g, b] = c.map(linear);
    let l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b).cbrt();
    let m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b).cbrt();
    let s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b).cbrt();
    [
        0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
        1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
        0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
    ]
}

/// OKLCH to sRGB; chroma is reduced until the colour exists.
fn oklch(l: f64, mut c: f64, h: f64) -> Rgb {
    let (sin, cos) = h.to_radians().sin_cos();
    loop {
        let (a, b) = (c * cos, c * sin);
        let l_ = (l + 0.3963377774 * a + 0.2158037573 * b).powi(3);
        let m = (l - 0.1055613458 * a - 0.0638541728 * b).powi(3);
        let s = (l - 0.0894841775 * a - 1.2914855480 * b).powi(3);
        let rgb = [
            4.0767416621 * l_ - 3.3077115913 * m + 0.2309699292 * s,
            -1.2684380046 * l_ + 2.6097574011 * m - 0.3413193965 * s,
            -0.0041960863 * l_ - 0.7034186147 * m + 1.7076147010 * s,
        ];
        if c <= 0.0 || rgb.iter().all(|v| (-0.001..=1.001).contains(v)) {
            return rgb.map(|v| gamma(v.clamp(0.0, 1.0)));
        }
        c -= 0.005;
    }
}

pub fn contrast(a: &str, b: &str) -> f64 {
    let lum = |h: &str| {
        let [r, g, b] = parse(h).map(linear);
        0.2126 * r + 0.7152 * g + 0.0722 * b
    };
    let (x, y) = (lum(a), lum(b));
    (x.max(y) + 0.05) / (x.min(y) + 0.05)
}

/// The preferred colour if it reads well on `on`, else a near-black or near-white that does.
fn readable(preferred: &str, on: &str) -> String {
    let mut best = preferred;
    for c in [preferred, "#17181a", "#f6f3ee", "#000000", "#ffffff"] {
        if contrast(c, on) >= 4.5 {
            return c.into();
        }
        if contrast(c, on) > contrast(best, on) {
            best = c;
        }
    }
    best.into()
}

type Hue = Result<(f64, f64), String>;

/// Remembers the last wallpaper, which is asked for several times per theme change.
fn extract_cached(path: &Path) -> Hue {
    static LAST: Mutex<Option<(PathBuf, Option<SystemTime>, Hue)>> = Mutex::new(None);
    let time = std::fs::metadata(path).and_then(|m| m.modified()).ok();
    let mut last = LAST.lock().unwrap_or_else(|e| e.into_inner());
    if let Some((p, t, r)) = &*last {
        if p == path && *t == time {
            return r.clone();
        }
    }
    let r = extract(path);
    *last = Some((path.into(), time, r.clone()));
    r
}

/// Dominant hue and its chroma, weighted by how colourful each pixel is.
fn extract(path: &Path) -> Hue {
    let img = image::ImageReader::open(path)
        .and_then(|r| r.with_guessed_format())
        .map_err(|e| format!("Cannot read {}: {e}", path.display()))?
        .decode()
        .map_err(|e| format!("{} is not a usable image: {e}", path.display()))?
        .thumbnail(96, 96)
        .to_rgb8();
    let mut bins = [(0.0f64, 0.0f64, 0.0f64); 24]; // weight, a, b
    for p in img.pixels() {
        let [_, a, b] = to_oklab([0, 1, 2].map(|i| p[i] as f64 / 255.0));
        let c = a.hypot(b);
        if c < 0.02 {
            continue;
        }
        let bin = &mut bins[(b.atan2(a).to_degrees().rem_euclid(360.0) / 15.0) as usize % 24];
        // Squared, so a vivid subject beats a large dull area.
        bin.0 += c * c;
        bin.1 += a * c * c;
        bin.2 += b * c * c;
    }
    let (w, a, b) = bins.into_iter().max_by(|x, y| x.0.total_cmp(&y.0)).unwrap();
    if w == 0.0 {
        return Ok((285.0, 0.0)); // a grey image gets a neutral palette
    }
    Ok(((b / w).atan2(a / w).to_degrees().rem_euclid(360.0), (a / w).hypot(b / w)))
}

fn generated((h, c): (f64, f64), dark: bool) -> [String; 9] {
    let n = (0.006 + c * 0.32).min(0.03);
    let a = if c == 0.0 { 0.0 } else { (0.02 + c * 1.15).min(0.11) };
    let hh = 30.0 + if h > 200.0 { -14.0 } else { 0.0 };
    let o = |l: f64, k: f64| hex(oklch(l, k, h));
    let v = if dark {
        [o(0.285, n * 0.75), o(0.22, n * 0.75), o(0.94, n * 0.4), o(0.75, n * 0.7), o(0.84, a), hex(oklch(0.8, 0.1, hh)), o(0.4, n)]
    } else {
        [o(0.955, n * 0.6), o(0.9, n), o(0.27, n), o(0.45, n), o(0.47, a), hex(oklch(0.52, 0.13, hh)), o(0.81, n * 1.3)]
    };
    let [s, b, t, m, p, q, s2] = v;
    [s, b, t, m, p.clone(), q.clone(), s2, p, q]
}

/// Never fails: a wallpaper that cannot be read falls back to the Jinx palette, with a message.
pub fn colors(c: &Config) -> (Colors, Option<String>) {
    let mut warning = None;
    let fixed = |id: &str| palette(id).unwrap_or_else(|| palette("jinx").unwrap())[!c.dark as usize].map(String::from);
    let p: [String; 9] = if c.palette == "auto" {
        match extract_cached(Path::new(&c.wallpaper)) {
            Ok(hc) => generated(hc, c.dark),
            Err(e) => {
                warning = Some(e);
                fixed("jinx")
            }
        }
    } else {
        fixed(&c.palette)
    };
    let [surface, bg, text, muted, primary, secondary, surface2, accent, copper] = p;
    let on = if c.dark { &bg } else { &surface };
    let on_primary = readable(on, &primary);
    let on_secondary = readable(on, &secondary);
    let (bar, on_bar) = match c.bar_color.as_str() {
        "accent" => (primary.clone(), on_primary.clone()),
        b if is_hex(b) => (b.to_string(), readable(if contrast("#f6f3ee", b) >= 4.5 { "#f6f3ee" } else { "#17181a" }, b)),
        _ => (bg.clone(), text.clone()),
    };
    (Colors { on_primary, on_secondary, bg, surface, surface2, text, muted, primary, secondary, accent, copper, bar, on_bar }, warning)
}

#[derive(Serialize)]
pub struct Swatches {
    id: String,
    name: String,
    swatches: [String; 5],
}

/// What Settings shows for each palette, "From wallpaper" first.
pub fn swatches(c: &Config) -> Vec<Swatches> {
    std::iter::once(("auto", "From wallpaper"))
        .chain(PALETTES.iter().map(|p| (p.0, p.1)))
        .map(|(id, name)| {
            let k = colors(&Config { palette: id.into(), ..c.clone() }).0;
            Swatches { id: id.into(), name: name.into(), swatches: [k.primary, k.secondary, k.muted, k.surface2, k.surface] }
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn cfg(palette: &str, dark: bool) -> Config {
        Config { palette: palette.into(), dark, ..Config::default() }
    }
    fn assert_readable(k: &Colors, what: &str) {
        for (n, a, b) in [
            ("text/bg", &k.text, &k.bg), ("text/surface", &k.text, &k.surface), ("muted/surface", &k.muted, &k.surface),
            ("primary/surface", &k.primary, &k.surface), ("on_primary", &k.on_primary, &k.primary),
            ("on_secondary", &k.on_secondary, &k.secondary), ("on_bar", &k.on_bar, &k.bar),
        ] {
            assert!(contrast(a, b) >= 4.5, "{what} {n}: {a} on {b} = {:.2}", contrast(a, b));
        }
    }
    fn picture(dir: &Path, name: &str, rgb: [u8; 3]) -> String {
        let p = dir.join(name);
        image::RgbImage::from_pixel(40, 30, image::Rgb(rgb)).save(&p).unwrap();
        p.to_string_lossy().into()
    }

    #[test]
    fn every_fixed_palette_is_readable() {
        for p in PALETTES {
            for dark in [true, false] {
                assert_readable(&colors(&cfg(p.0, dark)).0, &format!("{} dark={dark}", p.0));
            }
        }
    }

    #[test]
    fn every_generated_palette_is_readable() {
        for h in (0..360).step_by(15) {
            for c in [0.0, 0.03, 0.15, 0.3] {
                for dark in [true, false] {
                    let p = generated((h as f64, c), dark);
                    let on = if dark { &p[1] } else { &p[0] };
                    for (a, b) in [(&p[2], &p[0]), (&p[3], &p[0]), (&p[4], &p[0]), (on, &p[4])] {
                        assert!(contrast(a, b) >= 4.5, "h{h} c{c} dark={dark}: {a} on {b} {:.2}", contrast(a, b));
                    }
                }
            }
        }
    }

    #[test]
    fn any_bar_colour_has_readable_text() {
        for r in (0..=255u8).step_by(51) {
            for g in (0..=255u8).step_by(51) {
                for b in (0..=255u8).step_by(51) {
                    let bar = format!("#{r:02x}{g:02x}{b:02x}");
                    let k = colors(&Config { bar_color: bar.clone(), ..Config::default() }).0;
                    assert!(contrast(&k.on_bar, &bar) >= 4.5, "{bar} {}", k.on_bar);
                }
            }
        }
    }

    #[test]
    fn extraction_follows_the_image() {
        let d = tempfile::tempdir().unwrap();
        for (name, rgb, lead) in [("b.png", [20, 60, 230], 2), ("r.png", [220, 30, 30], 0), ("g.png", [30, 200, 40], 1)] {
            let c = Config { wallpaper: picture(d.path(), name, rgb), ..cfg("auto", true) };
            let (k, w) = colors(&c);
            assert_eq!(w, None);
            let p = parse(&k.primary);
            assert!((0..3).all(|i| p[i] <= p[lead]), "{name} gave {}", k.primary);
            assert_readable(&k, name);
        }
    }

    #[test]
    fn unusable_images_do_not_break_the_theme() {
        let d = tempfile::tempdir().unwrap();
        let grey = Config { wallpaper: picture(d.path(), "grey.png", [128; 3]), ..cfg("auto", true) };
        assert_eq!(colors(&grey).1, None);
        let bad = d.path().join("bad.jpg");
        std::fs::write(&bad, "not an image").unwrap();
        for w in [bad.to_string_lossy().to_string(), "/nope.png".into(), String::new()] {
            let (k, warn) = colors(&Config { wallpaper: w, ..cfg("auto", true) });
            assert!(warn.is_some());
            assert_eq!(k.primary, "#3db4ee");
        }
    }
}
