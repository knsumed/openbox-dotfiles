# Openbox "Jinx" desktop: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans. Steps use checkboxes.

**Goal:** a complete Openbox desktop matching the approved mockup, installable on Arch, Fedora 43+ and Debian 13+.
**Architecture:** Quickshell (QML, `shell/`) draws everything. A Rust daemon (`dots/`) owns config, themes, X11 windows/desktops/screens, wallpapers, lyrics, brightness, keybinds and lock, and talks to the shell over a JSON-lines Unix socket. `install.sh` installs packages and links configs.
**Tech stack:** Quickshell >= 0.3.0, Rust 2021 (x11rb, serde, serde_json, toml, image, ureq), Openbox 3.6, picom >= 12, SDDM (Qt6), betterlockscreen.
**Spec:** `docs/superpowers/specs/2026-12-23-openbox-jinx-design.md`

## Global constraints
- UI text in English. No Wayland code.
- Every overlay is a fullscreen focusable `PanelWindow`; Openbox never focuses dock windows, so the shell sends `focus_shell` after showing one (proved in the spike).
- Never commit the user's two images: they live in `local/` (gitignored). A generated wallpaper is the fallback.
- Mignon icons are installed from upstream (AGPL-3.0), never copied here.
- Never overwrite a user's file without a dated backup.

## Protocol (`$XDG_RUNTIME_DIR/dots.sock`, one JSON object per line)

Daemon to shell; the first seven are sent on connect and again on every change:

| type | fields |
|---|---|
| `config` | `palette, dark, wallpaper, bar_color ("" = theme, "accent" or #rrggbb), bar_position ("top"/"bottom"), dock, pins [desktop id], widgets {player,lyrics,clock: bool}, positions {name: [x,y]}, keybinds {action: "W-h"}` |
| `theme` | `dark, colors {bg, surface, surface2, text, muted, primary, on_primary, secondary, on_secondary, accent, copper, bar, on_bar}` as `#rrggbb`, `palettes [{id, name, swatches [5]}]` |
| `windows` | `windows [{id, class, title, desktop, active}]` |
| `desktops` | `count, current` |
| `screens` | `screens [{name, connected, on, primary, x, y, width, height, hz, modes [{width, height, hz [f64]}]}]` |
| `wallpapers` | `items [path]` |
| `brightness` | `items [{id, name, value 0-100}]` |
| `lyrics` | `key, synced, lines [{t seconds, text}]` (empty: none found) |
| `screens_confirm` | `seconds` (15, or 0 when settled) |
| `keys` | `keys` (answer to `record_keys`, empty if cancelled) |
| `ui` | `action`: `launcher, wallpapers, settings, power, quick` |
| `error` | `message` |

Shell to daemon, field `cmd`: `set {key, value}` (dotted key), `reset_keybinds`, `record_keys`, `cancel_keys`, `set_keybind {action, keys}`, `focus_window {id}`, `close_window {id}`, `close_active`, `goto_desktop {index}`, `focus_shell`, `apply_screens {screens}`, `confirm_screens`, `revert_screens`, `add_wallpaper {path}`, `set_brightness {id, value}`, `lyrics {title, artist, album, duration, url}`, `ui {action}`, `lock`, `sleep`, `logout`, `reboot`, `poweroff`.

CLI: `dots daemon`, `dots send '<json>'`, `dots ui <action>`, `dots lock`, `dots fetch`, `dots apply` (write theme files once).

## Files
- `dots/src/`: `main.rs` (CLI), `server.rs` (socket, state), `config.rs`, `theme.rs` (palettes, extraction, contrast), `render.rs` (Openbox, GTK, kitty, Vencord, Spicetify files), `keybinds.rs`, `x11.rs` (EWMH, focus), `screens.rs`, `lyrics.rs`, `system.rs` (brightness, lock, power, wallpaper), `fetch.rs`
- `shell/`: `shell.qml`, `services/`, `components/`, `bar/`, `overlays/`, `widgets/`
- `config/`: `openbox/`, `picom/`, `kitty/`, `prompt.sh`; `sddm/dots/`; `install.sh`; `tests/`

## Review focus
1. Config broken by hand: last good config stays active, an `error` is sent (Task 1).
2. Second screen unplugged while saved in the layout: skipped, never a black desktop (Task 3).
3. Track without artist or duration, or a livestream: no crash, "No lyrics found" (Task 4).
4. Wallpaper deleted, corrupt or not an image: fallback wallpaper, palette kept (Task 2).
5. Installer interrupted then rerun: the first backup is not overwritten by our own files (Task 7).

## Tasks

### Task 1: config, keybinds, server
- [ ] Tests: defaults (`palette=jinx`, `open_settings=W-h`, `close_window=W-a`); TOML round trip; unknown keys tolerated; broken file returns Err and the live config is unchanged; `set("widgets.clock", false)`; conflict detected in `set_keybind`; `rc.xml` keyboard block replaced between markers, user content outside kept, special characters escaped.
- [ ] Implement `Config::load/save (atomic)/set`, `keybinds::render/inject/conflict`, socket server with broadcast.
- [ ] `cargo test` green, commit.

### Task 2: themes and wallpaper
- [ ] Tests: every palette, dark and light, has text/bg, on_primary/primary, on_secondary/secondary, on_bar/bar >= 4.5:1; any `bar_color` gives a readable `on_bar`; extraction from a blue image gives a blue primary; grey image and corrupt file do not panic; rendered files contain the colours.
- [ ] Port palettes and extraction from the mockup. Commit.

### Task 3: X11
- [ ] Tests (pure): layout to `xrandr` arguments; last screen cannot be turned off; missing output skipped; revert returns the previous layout.
- [ ] Live test on Xorg dummy + Openbox: list, focus, close, change desktop, focus the shell overlay, apply then auto-revert.
- [ ] Commit.

### Task 4: lyrics, brightness, session
- [ ] Tests: LRC parsing (`[mm:ss.xx]`, several stamps per line, offset, junk lines); missing artist/duration; cache hit makes no request.
- [ ] Commit.

### Task 5: shell
- [ ] Bar, launcher with pin menu, dock, quick panel, power, settings (six pages), carousel, notifications, player, lyrics, clock, screens confirmation. Values taken from the mockup.
- [ ] Verify each against the mockup by screenshot in the container; no QML warnings. Commit.

### Task 6: Openbox, picom, kitty, prompt, SDDM, lock
- [ ] `openbox --config-file` accepts `rc.xml`; `sddm-greeter-qt6 --test-mode` renders the theme; picom accepts its config. Commit.

### Task 7: installer
- [ ] `tests/install.sh`: dry run on the three distributions, backup, rerun, uninstall restores the original files byte for byte.
- [ ] Commit, README, final review, push.
