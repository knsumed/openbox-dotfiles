use crate::keybinds;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::collections::BTreeMap;
use std::io::Write;
use std::path::{Path, PathBuf};

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Config {
    pub palette: String,
    pub dark: bool,
    pub wallpaper: String,
    pub bar_color: String,
    pub bar_position: String,
    pub dock: bool,
    pub pins: Vec<String>,
    pub widgets: BTreeMap<String, bool>,
    pub positions: BTreeMap<String, [f64; 2]>,
    pub keybinds: BTreeMap<String, String>,
    pub screens: Vec<ScreenCfg>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct ScreenCfg {
    pub name: String,
    pub on: bool,
    #[serde(default)]
    pub primary: bool,
    pub x: i32,
    pub y: i32,
    pub width: u32,
    pub height: u32,
    pub hz: f64,
    /// As xrandr names it; empty keeps the current one.
    #[serde(default)]
    pub rotate: String,
}

impl Default for Config {
    fn default() -> Self {
        Config {
            palette: "jinx".into(),
            dark: true,
            wallpaper: String::new(),
            bar_color: String::new(),
            bar_position: "top".into(),
            dock: true,
            pins: ["kitty", "thunar", "firefox", "org.gnome.Rhythmbox3", "dots-settings"].map(String::from).to_vec(),
            widgets: ["player", "lyrics", "clock"].map(|w| (w.to_string(), true)).into(),
            positions: BTreeMap::new(),
            keybinds: keybinds::defaults(),
            screens: Vec::new(),
        }
    }
}

pub fn home() -> PathBuf {
    PathBuf::from(std::env::var_os("HOME").expect("HOME is not set"))
}
fn xdg(var: &str, fallback: &str) -> PathBuf {
    std::env::var_os(var).filter(|v| !v.is_empty()).map(PathBuf::from).unwrap_or_else(|| home().join(fallback))
}
pub fn config_home() -> PathBuf {
    xdg("XDG_CONFIG_HOME", ".config")
}
pub fn data_dir() -> PathBuf {
    xdg("XDG_DATA_HOME", ".local/share").join("dots")
}
pub fn cache_dir() -> PathBuf {
    xdg("XDG_CACHE_HOME", ".cache").join("dots")
}
pub fn path() -> PathBuf {
    config_home().join("dots/config.toml")
}

/// Writes through a temporary file, so a crash never leaves half a config.
pub fn write_atomic(path: &Path, content: &str) -> std::io::Result<()> {
    // Follow a symlinked dotfile instead of replacing the link.
    let path = std::fs::canonicalize(path).unwrap_or_else(|_| path.to_path_buf());
    let dir = path.parent().unwrap_or(Path::new("."));
    std::fs::create_dir_all(dir)?;
    let tmp = dir.join(format!(".{}.dots-tmp", path.file_name().unwrap_or_default().to_string_lossy()));
    let mut f = std::fs::File::create(&tmp)?;
    f.write_all(content.as_bytes())?;
    f.sync_all()?;
    std::fs::rename(&tmp, &path)
}

pub fn is_hex(c: &str) -> bool {
    c.len() == 7 && c.starts_with('#') && c[1..].bytes().all(|b| b.is_ascii_hexdigit())
}

impl Config {
    /// A missing file means defaults; a broken one is an error the caller must report.
    pub fn load(path: &Path) -> Result<Config, String> {
        match std::fs::read_to_string(path) {
            Ok(s) => Config::parse(&s),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(Config::default()),
            Err(e) => Err(format!("Cannot read {}: {e}", path.display())),
        }
    }

    pub fn parse(s: &str) -> Result<Config, String> {
        let mut c: Config = toml::from_str(s).map_err(|e| format!("config.toml: {}", e.message()))?;
        // Partial tables keep the other defaults.
        let d = Config::default();
        for (k, v) in d.widgets {
            c.widgets.entry(k).or_insert(v);
        }
        for (k, v) in d.keybinds {
            c.keybinds.entry(k).or_insert(v);
        }
        c.validate()?;
        Ok(c)
    }

    fn validate(&self) -> Result<(), String> {
        if self.palette != "auto" && crate::theme::palette(&self.palette).is_none() {
            return Err(format!("Unknown palette \"{}\"", self.palette));
        }
        if !matches!(self.bar_position.as_str(), "top" | "bottom") {
            return Err("bar_position must be \"top\" or \"bottom\"".into());
        }
        if !(self.bar_color.is_empty() || self.bar_color == "accent" || is_hex(&self.bar_color)) {
            return Err("bar_color must be empty, \"accent\" or #rrggbb".into());
        }
        for keys in self.keybinds.values() {
            keybinds::check(keys)?;
        }
        Ok(())
    }

    pub fn save(&self, path: &Path) -> Result<(), String> {
        let s = toml::to_string_pretty(self).map_err(|e| e.to_string())?;
        write_atomic(path, &s).map_err(|e| format!("Cannot save {}: {e}", path.display()))
    }

    /// Sets a dotted key ("widgets.clock"); self is untouched when the result is invalid.
    pub fn set(&mut self, key: &str, value: Value) -> Result<(), String> {
        if key == "keybinds" || key.starts_with("keybinds.") {
            return Err("Use set_keybind for shortcuts".into());
        }
        let mut root = serde_json::to_value(&*self).map_err(|e| e.to_string())?;
        let parts: Vec<&str> = key.split('.').collect();
        let (last, parents) = parts.split_last().unwrap();
        let mut node = &mut root;
        for p in parents {
            node = node.get_mut(*p).ok_or_else(|| format!("Unknown setting \"{key}\""))?;
        }
        let obj = node.as_object_mut().ok_or_else(|| format!("Unknown setting \"{key}\""))?;
        if parents.is_empty() && !obj.contains_key(*last) {
            return Err(format!("Unknown setting \"{key}\""));
        }
        obj.insert(last.to_string(), value);
        let next: Config = serde_json::from_value(root).map_err(|e| format!("Invalid value for {key}: {e}"))?;
        next.validate()?;
        *self = next;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn defaults_match_the_design() {
        let c = Config::default();
        assert_eq!(c.palette, "jinx");
        assert_eq!(c.keybinds["open_settings"], "W-h");
        assert_eq!(c.keybinds["close_window"], "W-a");
        assert_eq!(c.bar_position, "top");
        c.validate().unwrap();
    }

    #[test]
    fn round_trip_and_partial_files() {
        let d = tempfile::tempdir().unwrap();
        let p = d.path().join("sub/config.toml");
        let mut c = Config::default();
        c.positions.insert("player".into(), [10.0, 20.5]);
        c.save(&p).unwrap();
        assert_eq!(Config::load(&p).unwrap(), c);
        assert_eq!(Config::load(&d.path().join("none")).unwrap(), Config::default());
        let c = Config::parse("dark = false\nfuture_key = 1\n[widgets]\nclock = false\n").unwrap();
        assert!(!c.dark && !c.widgets["clock"] && c.widgets["player"]);
    }

    #[test]
    fn broken_files_are_errors() {
        for s in ["dark = ", "dark = 3", "palette = \"nope\"", "bar_position = \"left\"", "[keybinds]\nlock = \"a\""] {
            assert!(Config::parse(s).is_err(), "{s}");
        }
    }

    #[test]
    fn save_keeps_symlinks() {
        let d = tempfile::tempdir().unwrap();
        let (real, link) = (d.path().join("real.toml"), d.path().join("link.toml"));
        std::fs::write(&real, "").unwrap();
        std::os::unix::fs::symlink(&real, &link).unwrap();
        Config::default().save(&link).unwrap();
        assert!(link.is_symlink());
        assert!(std::fs::read_to_string(&real).unwrap().contains("jinx"));
    }

    #[test]
    fn set_changes_one_key_or_nothing() {
        let mut c = Config::default();
        c.set("widgets.clock", json!(false)).unwrap();
        assert!(!c.widgets["clock"]);
        c.set("positions.clock", json!([1, 2])).unwrap();
        c.set("bar_color", json!("#ff0000")).unwrap();
        let before = c.clone();
        for (k, v) in [("bar_color", json!("red")), ("nope", json!(1)), ("dark", json!("x")), ("a.b", json!(1)), ("keybinds.lock", json!("W-a"))] {
            assert!(c.set(k, v).is_err(), "{k}");
            assert_eq!(c, before);
        }
    }
}
