use std::collections::BTreeMap;

pub const START: &str = "<!-- dots:keybinds:start -->";
pub const END: &str = "<!-- dots:keybinds:end -->";

fn run(cmd: &str) -> String {
    format!("<action name=\"Execute\"><command>{cmd}</command></action>")
}

/// (action, label, default keys, Openbox action)
fn table() -> Vec<(&'static str, &'static str, &'static str, String)> {
    let desk = |to| format!("<action name=\"GoToDesktop\"><to>{to}</to><wrap>yes</wrap></action>");
    vec![
        ("open_applications", "Open applications", "W-space", run("dots ui launcher")),
        ("open_wallpapers", "Open wallpapers", "W-w", run("dots ui wallpapers")),
        ("open_settings", "Open settings", "W-h", run("dots ui settings")),
        ("open_power", "Open power menu", "W-Escape", run("dots ui power")),
        ("lock", "Lock screen", "W-l", run("dots lock")),
        ("open_terminal", "Open terminal", "W-Return", run("kitty")),
        ("close_window", "Close window", "W-a", "<action name=\"Close\"/>".into()),
        ("next_desktop", "Next desktop", "W-Right", desk("right")),
        ("previous_desktop", "Previous desktop", "W-Left", desk("left")),
        ("play_pause", "Play or pause", "W-p", run("playerctl play-pause")),
    ]
}

pub fn defaults() -> BTreeMap<String, String> {
    table().into_iter().map(|(a, _, k, _)| (a.into(), k.into())).collect()
}

/// Accepts Openbox notation: modifiers C S A W, then one X key name.
pub fn check(keys: &str) -> Result<(), String> {
    let mut parts: Vec<&str> = keys.split('-').collect();
    let key = parts.pop().unwrap_or("");
    let mods_ok = parts.iter().all(|m| matches!(*m, "C" | "S" | "A" | "W"));
    let key_ok = !key.is_empty() && key.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'_');
    if !mods_ok || !key_ok {
        return Err(format!("\"{keys}\" is not a valid shortcut"));
    }
    // A bare letter would stop being typable everywhere.
    let standalone = key.starts_with("XF86") || key == "Print" || (key.len() > 1 && key.starts_with('F') && key[1..].parse::<u8>().is_ok());
    if !standalone && !parts.iter().any(|m| *m != "S") {
        return Err("Add Super, Ctrl or Alt to this shortcut".into());
    }
    Ok(())
}

fn normal(keys: &str) -> String {
    let mut p: Vec<&str> = keys.split('-').collect();
    let key = p.pop().unwrap_or("").to_lowercase();
    p.sort();
    p.dedup();
    format!("{}-{key}", p.join("-"))
}

/// The label of the other action already using these keys.
pub fn conflict(binds: &BTreeMap<String, String>, action: &str, keys: &str) -> Option<&'static str> {
    table().into_iter().find(|(a, ..)| *a != action && binds.get(*a).is_some_and(|k| normal(k) == normal(keys))).map(|t| t.1)
}

pub fn set(binds: &mut BTreeMap<String, String>, action: &str, keys: &str) -> Result<(), String> {
    if !table().iter().any(|t| t.0 == action) {
        return Err(format!("Unknown action \"{action}\""));
    }
    check(keys)?;
    if let Some(other) = conflict(binds, action, keys) {
        return Err(format!("Already used by {other}"));
    }
    binds.insert(action.into(), keys.into());
    Ok(())
}

/// Shortcuts written by hand in rc.xml, outside of the generated block.
pub fn taken(rc: &str, keys: &str) -> bool {
    let (a, b) = (rc.split(START).next().unwrap_or(""), rc.split_once(END).map_or("", |r| r.1));
    [a, b].iter().flat_map(|s| s.split("<keybind key=\"").skip(1)).filter_map(|s| s.split('"').next()).any(|k| normal(k) == normal(keys))
}

/// Replaces the generated block of rc.xml and leaves the rest alone.
pub fn inject(rc: &str, binds: &BTreeMap<String, String>) -> Result<String, String> {
    let (a, b) = match (rc.find(START), rc.find(END)) {
        (Some(a), Some(b)) if a < b => (a + START.len(), b),
        _ => return Err("rc.xml has no dots:keybinds markers, shortcuts were not updated".into()),
    };
    let block: String = table()
        .into_iter()
        .filter_map(|(action, _, _, xml)| binds.get(action).filter(|k| check(k).is_ok()).map(|k| format!("    <keybind key=\"{k}\">{xml}</keybind>\n")))
        .collect();
    Ok(format!("{}\n{block}    {}", &rc[..a], &rc[b..]))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn checks_notation() {
        for ok in ["W-h", "C-A-Delete", "F12", "XF86AudioPlay", "Print", "W-S-1"] {
            check(ok).unwrap();
        }
        for bad in ["", "a", "S-a", "W-", "X-a", "W-<b>", "W-a b", "F", "Return"] {
            assert!(check(bad).is_err(), "{bad}");
        }
    }

    #[test]
    fn conflicts_ignore_case_and_order() {
        let mut b = defaults();
        assert!(set(&mut b, "lock", "W-H").unwrap_err().contains("Open settings"));
        set(&mut b, "lock", "C-A-l").unwrap();
        assert!(set(&mut b, "open_power", "A-C-l").is_err());
        set(&mut b, "lock", "C-A-l").unwrap(); // same action, same keys
        assert!(set(&mut b, "nope", "W-z").is_err());
    }

    #[test]
    fn defaults_have_no_conflict() {
        let b = defaults();
        for (a, k) in &b {
            assert_eq!(conflict(&b, a, k), None);
        }
    }

    #[test]
    fn inject_only_touches_the_block() {
        let rc = format!("<keyboard>\n<mine/>\n{START}\nold\n{END}\n<also-mine/></keyboard>");
        let out = inject(&rc, &defaults()).unwrap();
        assert!(out.contains("<mine/>") && out.contains("<also-mine/>") && !out.contains("old"));
        assert!(out.contains("<keybind key=\"W-a\"><action name=\"Close\"/>"));
        assert_eq!(inject(&out, &defaults()).unwrap(), out);
        let rc = out.replace("<mine/>", "<keybind key=\"A-F4\"/>");
        assert!(taken(&rc, "A-f4") && !taken(&rc, "W-a") && !taken("", "W-a"));
        assert!(inject("<keyboard/>", &defaults()).is_err());
    }
}
