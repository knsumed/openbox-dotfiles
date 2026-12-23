//! Records a shortcut with an active keyboard grab: Openbox already owns the
//! combinations that are in use, so the interface would never see them.
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{Duration, Instant};
use x11rb::connection::Connection;
use x11rb::protocol::xproto::*;
use x11rb::protocol::Event;
use x11rb::CURRENT_TIME;

static TURN: AtomicU64 = AtomicU64::new(0);

pub fn cancel() {
    TURN.fetch_add(1, Ordering::SeqCst);
}

/// X names of the keys that are not a plain letter or digit.
const NAMES: [(u32, &str); 71] = [
    (0x20, "space"), (0x21, "exclam"), (0x22, "quotedbl"), (0x23, "numbersign"), (0x24, "dollar"), (0x25, "percent"), (0x26, "ampersand"),
    (0x27, "apostrophe"), (0x28, "parenleft"), (0x29, "parenright"), (0x2a, "asterisk"), (0x2b, "plus"), (0x2c, "comma"), (0x2d, "minus"),
    (0x2e, "period"), (0x2f, "slash"), (0x3a, "colon"), (0x3b, "semicolon"), (0x3c, "less"), (0x3d, "equal"), (0x3e, "greater"),
    (0x3f, "question"), (0x40, "at"), (0x5b, "bracketleft"), (0x5c, "backslash"), (0x5d, "bracketright"), (0x5f, "underscore"),
    (0x60, "grave"), (0x7c, "bar"), (0xa7, "section"), (0xb2, "twosuperior"), (0xb5, "mu"), (0xdf, "ssharp"), (0xe0, "agrave"),
    (0xe4, "adiaeresis"), (0xe7, "ccedilla"), (0xe8, "egrave"), (0xe9, "eacute"), (0xf1, "ntilde"), (0xf6, "odiaeresis"), (0xf9, "ugrave"),
    (0xfc, "udiaeresis"), (0xfe52, "dead_circumflex"), (0xfe57, "dead_diaeresis"), (0xff08, "BackSpace"), (0xff09, "Tab"), (0xff0d, "Return"),
    (0xff1b, "Escape"), (0xff50, "Home"), (0xff51, "Left"), (0xff52, "Up"), (0xff53, "Right"), (0xff54, "Down"), (0xff55, "Prior"),
    (0xff56, "Next"), (0xff57, "End"), (0xff61, "Print"), (0xff63, "Insert"), (0xff67, "Menu"), (0xff8d, "KP_Enter"), (0xffff, "Delete"),
    (0x1008ff02, "XF86MonBrightnessUp"), (0x1008ff03, "XF86MonBrightnessDown"), (0x1008ff11, "XF86AudioLowerVolume"), (0x1008ff12, "XF86AudioMute"),
    (0x1008ff13, "XF86AudioRaiseVolume"), (0x1008ff14, "XF86AudioPlay"), (0x1008ff15, "XF86AudioStop"), (0x1008ff16, "XF86AudioPrev"),
    (0x1008ff17, "XF86AudioNext"), (0x1008ff18, "XF86HomePage"),
];

fn name(sym: u32) -> Option<String> {
    match sym {
        0x30..=0x39 | 0x41..=0x5a | 0x61..=0x7a => char::from_u32(sym).map(|c| c.to_ascii_lowercase().to_string()),
        0xffbe..=0xffc9 => Some(format!("F{}", sym - 0xffbe + 1)),
        _ => NAMES.iter().find(|n| n.0 == sym).map(|n| n.1.into()),
    }
}

fn combination(sym: u32, state: KeyButMask) -> Option<String> {
    let mods = [(KeyButMask::MOD4, "W-"), (KeyButMask::CONTROL, "C-"), (KeyButMask::MOD1, "A-"), (KeyButMask::SHIFT, "S-")];
    let key = name(sym)?; // None: a modifier alone, keep waiting
    Some(mods.iter().filter(|m| state.contains(m.0)).map(|m| m.1).collect::<String>() + &key)
}

/// Empty when cancelled, on Escape or after ten seconds.
pub fn record() -> Result<String, Box<dyn std::error::Error>> {
    let turn = TURN.fetch_add(1, Ordering::SeqCst) + 1;
    let (conn, root) = crate::screens::screen_conn()?;
    let setup = conn.setup();
    let (min, max) = (setup.min_keycode, setup.max_keycode);
    let map = conn.get_keyboard_mapping(min, max - min + 1)?.reply()?;
    let end = Instant::now() + Duration::from_secs(10);
    let running = || Instant::now() < end && TURN.load(Ordering::SeqCst) == turn;
    // The key that started the recording may still hold a passive grab.
    while conn.grab_keyboard(false, root, CURRENT_TIME, GrabMode::ASYNC, GrabMode::ASYNC)?.reply()?.status != GrabStatus::SUCCESS {
        if !running() {
            return Ok(String::new());
        }
        std::thread::sleep(Duration::from_millis(50));
    }
    // The grab ends with this connection.
    while running() {
        while let Some(e) = conn.poll_for_event()? {
            let Event::KeyPress(k) = e else { continue };
            let sym = map.keysyms[(k.detail - min) as usize * map.keysyms_per_keycode as usize];
            if let Some(keys) = combination(sym, k.state) {
                return Ok(if keys == "Escape" { String::new() } else { keys });
            }
        }
        std::thread::sleep(Duration::from_millis(15));
    }
    Ok(String::new())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn names_are_valid_shortcuts() {
        for sym in NAMES.iter().map(|n| n.0).chain(0x30..=0x39).chain(0x61..=0x7a).chain(0xffbe..=0xffc9) {
            let k = combination(sym, KeyButMask::MOD4 | KeyButMask::SHIFT).unwrap();
            assert!(k.starts_with("W-S-"));
            crate::keybinds::check(&k).unwrap();
        }
        assert_eq!(combination(0xffeb, KeyButMask::default()), None); // Super alone
        assert_eq!(combination(0x41, KeyButMask::MOD4).unwrap(), "W-a");
    }
}
