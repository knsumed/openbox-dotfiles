use crate::config::{self, Config, ScreenCfg};
use crate::{keybinds, lyrics, record, render, screens, system, theme, x11::X};
use serde::Deserialize;
use serde_json::{json, Value};
use std::collections::HashMap;
use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::PathBuf;
use std::sync::mpsc::{channel, sync_channel, Receiver, Sender, SyncSender};
use std::sync::{Arc, Mutex, MutexGuard};
use std::thread;
use std::time::Duration;

const CONFIRM_SECONDS: u64 = 15;

pub fn socket_path() -> PathBuf {
    std::env::var_os("XDG_RUNTIME_DIR").map(PathBuf::from).unwrap_or_else(config::cache_dir).join("dots.sock")
}

#[derive(Deserialize)]
#[serde(tag = "cmd", rename_all = "snake_case")]
enum Cmd {
    Set { key: String, value: Value },
    ResetKeybinds,
    RecordKeys,
    CancelKeys,
    SetKeybind { action: String, keys: String },
    FocusWindow { id: u32 },
    CloseWindow { id: u32 },
    CloseActive,
    GotoDesktop { index: u32 },
    FocusShell,
    ApplyScreens { screens: Vec<ScreenCfg> },
    ConfirmScreens,
    RevertScreens,
    AddWallpaper { path: String },
    SetBrightness { id: String, value: f64 },
    Lyrics(lyrics::Track),
    Ui { action: String },
    Lock,
    Sleep,
    Logout,
    Reboot,
    Poweroff,
}

#[derive(Default)]
struct Hub {
    topics: Vec<(&'static str, String)>,
    clients: HashMap<u64, SyncSender<String>>,
    next: u64,
}

struct State {
    cfg: Config,
    saved: String,
    /// Layout to go back to, while the new one waits for confirmation.
    pending: Option<(Vec<ScreenCfg>, Vec<ScreenCfg>)>,
    turn: u64,
    lights: Vec<system::Light>,
}

struct App {
    hub: Mutex<Hub>,
    state: Mutex<State>,
    dim: Mutex<Sender<(String, u32)>>,
}

fn lock<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|e| e.into_inner())
}
fn text<T>(r: Result<T, Box<dyn std::error::Error>>) -> Result<T, String> {
    r.map_err(|e| e.to_string())
}

impl App {
    fn send(&self, kind: &'static str, mut v: Value, keep: bool) {
        v["type"] = kind.into();
        let line = v.to_string() + "\n";
        let mut hub = lock(&self.hub);
        if keep {
            match hub.topics.iter_mut().find(|t| t.0 == kind) {
                Some(t) if t.1 == line => return,
                Some(t) => t.1 = line.clone(),
                None => hub.topics.push((kind, line.clone())),
            }
        }
        // A client that stopped reading is dropped rather than waited for.
        hub.clients.retain(|_, c| c.try_send(line.clone()).is_ok());
    }
    fn error(&self, message: String) {
        eprintln!("dots: {message}");
        self.send("error", json!({ "message": message }), false);
    }

    fn publish_config(&self, c: &Config) {
        let mut v = serde_json::to_value(c).unwrap_or_default();
        v["wallpaper"] = system::resolve(c).into();
        self.send("config", v, true);
    }
    /// Colours everywhere: the shell, Openbox, GTK, kitty...
    fn publish_theme(&self, c: &Config) {
        let c = Config { wallpaper: system::resolve(c), ..c.clone() };
        let (colors, warning) = theme::colors(&c);
        self.send("theme", json!({ "dark": c.dark, "colors": colors, "palettes": theme::swatches(&c) }), true);
        for e in render::apply(&c, &colors).into_iter().chain(warning) {
            self.error(e);
        }
    }
    fn publish_wallpaper(&self, c: &Config) {
        let now = read_screens().unwrap_or_default();
        if let Err(e) = system::set_wallpaper(&system::resolve(c), &now) {
            self.error(e);
        }
    }
    fn write_keybinds(&self, c: &Config) {
        if let Err(e) = write_keybinds(c) {
            self.error(e);
        }
    }
    /// A hand edit that the watcher has not seen yet must survive a change made in Settings.
    fn catch_up(&self, st: &mut State) {
        let Ok(now) = std::fs::read_to_string(config::path()) else { return };
        if now == st.saved {
            return;
        }
        match Config::parse(&now) {
            Ok(c) => {
                st.saved = now;
                let _ = self.adopt(st, c, false);
            }
            Err(_) => {
                let copy = config::path().with_extension("toml.bak");
                match std::fs::write(&copy, now) {
                    Ok(()) => self.error(format!("config.toml has a mistake. It was replaced, your version is in {}", copy.display())),
                    Err(e) => self.error(e.to_string()),
                }
            }
        }
    }

    /// Makes `next` the live config and updates only what changed.
    fn adopt(&self, st: &mut State, next: Config, save: bool) -> Result<(), String> {
        if save {
            next.save(&config::path())?;
            st.saved = std::fs::read_to_string(config::path()).unwrap_or_default();
        }
        let old = std::mem::replace(&mut st.cfg, next);
        let c = &st.cfg;
        lock(&self.hub).topics.retain(|t| t.0 != "error");
        self.publish_config(c);
        let wall = old.wallpaper != c.wallpaper;
        if wall {
            self.publish_wallpaper(c);
        }
        let look = wall || (&old.palette, old.dark, &old.bar_color) != (&c.palette, c.dark, &c.bar_color);
        if look {
            self.publish_theme(c);
        }
        if old.keybinds != c.keybinds {
            self.write_keybinds(c);
        }
        if look || old.keybinds != c.keybinds {
            render::reload_openbox();
        }
        Ok(())
    }
    fn change(&self, f: impl FnOnce(&mut Config) -> Result<(), String>) -> Result<(), String> {
        let mut st = lock(&self.state);
        self.catch_up(&mut st);
        let mut next = st.cfg.clone();
        f(&mut next)?;
        if next == st.cfg { Ok(()) } else { self.adopt(&mut st, next, true) }
    }

    fn refresh_windows(&self, x: &X) {
        if let Ok(w) = x.windows() {
            w.iter().for_each(|w| x.watch_window(w.id));
            self.send("windows", json!({ "windows": w }), true);
        }
        if let Ok((count, current)) = x.desktops() {
            self.send("desktops", json!({ "count": count, "current": current }), true);
        }
    }
    fn refresh_screens(&self) {
        if let Ok(s) = read_screens() {
            self.send("screens", json!({ "screens": s }), true);
        }
    }
    fn send_lights(&self, l: &[system::Light]) {
        self.send("brightness", json!({ "items": l }), true);
    }

    fn settle(self: &Arc<Self>, keep: bool) -> Result<(), String> {
        let mut st = lock(&self.state);
        let Some((before, wanted)) = st.pending.take() else { return Ok(()) };
        st.turn += 1;
        self.send("screens_confirm", json!({ "seconds": 0 }), false);
        if keep {
            let next = Config { screens: wanted, ..st.cfg.clone() };
            return self.adopt(&mut st, next, true);
        }
        let r = read_screens().and_then(|now| screens::apply(&before, &now));
        self.refresh_screens();
        r
    }

    fn apply_screens(self: &Arc<Self>, want: Vec<ScreenCfg>) -> Result<(), String> {
        let mut st = lock(&self.state);
        let now = read_screens()?;
        let before = st.pending.take().map(|p| p.0).unwrap_or_else(|| screens::layout(&now));
        if let Err(e) = screens::apply(&want, &now) {
            // Undo a change that stopped half way.
            let _ = read_screens().and_then(|now| screens::apply(&before, &now));
            self.send("screens_confirm", json!({ "seconds": 0 }), false);
            self.refresh_screens();
            return Err(e);
        }
        st.pending = Some((before, want));
        st.turn += 1;
        let turn = st.turn;
        drop(st);
        self.refresh_screens();
        self.send("screens_confirm", json!({ "seconds": CONFIRM_SECONDS }), false);
        let app = self.clone();
        thread::spawn(move || {
            thread::sleep(Duration::from_secs(CONFIRM_SECONDS));
            let same = lock(&app.state).turn == turn;
            if same {
                if let Err(e) = app.settle(false) {
                    app.error(e);
                }
            }
        });
        Ok(())
    }

    /// Goes back to the saved layout, and never leaves every screen dark.
    fn replugged(&self) {
        let st = lock(&self.state);
        let now = read_screens().unwrap_or_default();
        if st.pending.is_none() && !st.cfg.screens.is_empty() {
            let _ = screens::apply(&st.cfg.screens, &now); // refused when it would light nothing
        }
        let now = read_screens().unwrap_or_default();
        if !now.is_empty() && !now.iter().any(|s| s.on) {
            screens::light_all();
        }
    }

    fn run(self: &Arc<Self>, cmd: Cmd) -> Result<(), String> {
        let x = || text(X::new());
        match cmd {
            Cmd::Set { key, value } => self.change(|c| c.set(&key, value)),
            Cmd::SetKeybind { keys, .. } if keybinds::taken(&std::fs::read_to_string(rc_path()).unwrap_or_default(), &keys) => Err("Already used in rc.xml".into()),
            Cmd::SetKeybind { action, keys } => self.change(|c| keybinds::set(&mut c.keybinds, &action, &keys)),
            Cmd::ResetKeybinds => self.change(|c| { c.keybinds = keybinds::defaults(); Ok(()) }),
            Cmd::RecordKeys => {
                let app = self.clone();
                thread::spawn(move || {
                    let keys = record::record().unwrap_or_else(|e| { app.error(e.to_string()); String::new() });
                    app.send("keys", json!({ "keys": keys }), false);
                });
                Ok(())
            }
            Cmd::CancelKeys => { record::cancel(); Ok(()) }
            Cmd::FocusWindow { id } => text(x()?.focus(id)),
            Cmd::CloseWindow { id } => text(x()?.close(id)),
            Cmd::CloseActive => {
                let x = x()?;
                let id = text(x.active())?;
                if id == 0 { Ok(()) } else { text(x.close(id)) }
            }
            Cmd::GotoDesktop { index } => text(x()?.goto(index)),
            Cmd::FocusShell => {
                let x = x()?;
                // The overlay may still be on its way to the screen.
                for _ in 0..25 {
                    if text(x.focus_shell())? {
                        break;
                    }
                    thread::sleep(Duration::from_millis(20));
                }
                Ok(())
            }
            Cmd::ApplyScreens { screens } => self.apply_screens(screens),
            Cmd::ConfirmScreens => self.settle(true),
            Cmd::RevertScreens => self.settle(false),
            Cmd::AddWallpaper { path } => {
                system::add_wallpaper(&path)?;
                self.send("wallpapers", json!({ "items": system::wallpapers() }), true);
                Ok(())
            }
            Cmd::SetBrightness { id, value } => {
                let value = value.clamp(0.0, 100.0).round() as u32;
                let mut st = lock(&self.state);
                let l = st.lights.iter_mut().find(|l| l.id == id).ok_or("Unknown screen")?;
                l.value = value;
                self.send_lights(&st.lights);
                lock(&self.dim).send((id, value)).map_err(|e| e.to_string())
            }
            Cmd::Lyrics(t) => {
                let app = self.clone();
                thread::spawn(move || {
                    let l = lyrics::find(&t);
                    app.send("lyrics", json!({ "key": t.key(), "synced": l.synced, "lines": l.lines }), false);
                });
                Ok(())
            }
            Cmd::Ui { action } => {
                if !matches!(action.as_str(), "launcher" | "wallpapers" | "settings" | "power" | "quick") {
                    return Err(format!("Unknown panel \"{action}\""));
                }
                self.send("ui", json!({ "action": action }), false);
                Ok(())
            }
            Cmd::Lock => {
                let app = self.clone();
                thread::spawn(move || system::lock().unwrap_or_else(|e| app.error(e)));
                Ok(())
            }
            Cmd::Sleep => system::power("sleep"),
            Cmd::Reboot => system::power("reboot"),
            Cmd::Poweroff => system::power("poweroff"),
            Cmd::Logout => system::power("logout"),
        }
    }

    fn serve(self: Arc<Self>, stream: UnixStream) -> std::io::Result<()> {
        let mut out = stream.try_clone()?;
        out.set_write_timeout(Some(Duration::from_secs(5)))?;
        let (tx, rx) = sync_channel::<String>(512);
        let id = {
            let mut hub = lock(&self.hub);
            for t in &hub.topics {
                let _ = tx.try_send(t.1.clone());
            }
            hub.next += 1;
            let id = hub.next;
            hub.clients.insert(id, tx);
            id
        };
        let writer = thread::spawn(move || {
            for line in rx {
                if out.write_all(line.as_bytes()).is_err() {
                    break;
                }
            }
            let _ = out.shutdown(std::net::Shutdown::Both);
        });
        for line in BufReader::new(stream).lines() {
            let Ok(line) = line else { break };
            if line.trim().is_empty() {
                continue;
            }
            let r = serde_json::from_str::<Cmd>(&line).map_err(|e| format!("Bad command: {e}")).and_then(|c| self.run(c));
            if let Err(e) = r {
                self.error(e);
            }
        }
        lock(&self.hub).clients.remove(&id);
        let _ = writer.join();
        Ok(())
    }
}

fn rc_path() -> PathBuf {
    config::config_home().join("openbox/rc.xml")
}
pub fn write_keybinds(c: &Config) -> Result<(), String> {
    let p = rc_path();
    let rc = std::fs::read_to_string(&p).map_err(|e| format!("{}: {e}", p.display()))?;
    let new = keybinds::inject(&rc, &c.keybinds)?;
    if new == rc { Ok(()) } else { config::write_atomic(&p, &new).map_err(|e| e.to_string()) }
}

fn read_screens() -> Result<Vec<screens::Screen>, String> {
    text(screens::screen_conn().and_then(|(c, root)| screens::read(&c, root)))
}

/// Slider moves arrive faster than monitors obey, so only the latest value of each is sent.
fn dimmer(app: Arc<App>, rx: Receiver<(String, u32)>) {
    while let Ok(first) = rx.recv() {
        let mut last = HashMap::from([first]);
        last.extend(rx.try_iter());
        for (id, v) in last {
            if let Err(e) = system::set_light(&id, v) {
                app.error(e);
            }
        }
    }
}

fn names() -> Vec<String> {
    read_screens().unwrap_or_default().into_iter().map(|s| s.name).collect()
}

fn watch_x(app: Arc<App>) {
    use x11rb::connection::Connection;
    use x11rb::protocol::Event;
    let run = || -> Result<(), Box<dyn std::error::Error>> {
        let x = X::new()?;
        x.watch()?;
        app.refresh_windows(&x);
        let mut plugged = names();
        loop {
            let mut screens = false;
            let mut ev = Some(x.conn.wait_for_event()?);
            thread::sleep(Duration::from_millis(25)); // several properties change at once
            while let Some(e) = ev {
                screens |= matches!(e, Event::RandrNotify(_) | Event::RandrScreenChangeNotify(_));
                ev = x.conn.poll_for_event()?;
            }
            app.refresh_windows(&x);
            if screens {
                let now = names();
                if now != plugged {
                    plugged = now;
                    app.replugged();
                }
                app.refresh_screens();
                let c = lock(&app.state).cfg.clone();
                app.publish_wallpaper(&c);
                system::prepare_lock(&read_screens().unwrap_or_default());
            }
        }
    };
    if let Err(e) = run() {
        // The X server is gone, so is the session.
        eprintln!("dots: display: {e}");
        std::process::exit(1);
    }
}

/// shortcut: looks once a second, use inotify if that ever shows up in power use.
fn watch_config(app: Arc<App>) {
    let mut rejected = String::new();
    loop {
        thread::sleep(Duration::from_secs(1));
        app.send("wallpapers", json!({ "items": system::wallpapers() }), true); // only sent when it changed
        let mut st = lock(&app.state);
        // Read under the lock, so our own saves are never mistaken for the user's.
        let Ok(now) = std::fs::read_to_string(config::path()) else { continue };
        if now == st.saved || now == rejected {
            continue;
        }
        match Config::parse(&now) {
            Ok(c) => {
                st.saved = now;
                rejected.clear();
                let _ = app.adopt(&mut st, c, false);
            }
            Err(e) => {
                rejected = now;
                app.error(format!("{e}. The previous settings stay active."));
            }
        }
    }
}

pub fn daemon() -> Result<(), String> {
    let path = socket_path();
    if UnixStream::connect(&path).is_ok() {
        return Ok(()); // already running
    }
    let _ = std::fs::remove_file(&path);
    let _ = std::fs::create_dir_all(path.parent().unwrap());
    let listener = UnixListener::bind(&path).map_err(|e| format!("{}: {e}", path.display()))?;
    let _ = std::fs::set_permissions(&path, std::os::unix::fs::PermissionsExt::from_mode(0o600));

    let saved = std::fs::read_to_string(config::path()).unwrap_or_default();
    let (cfg, problem) = match Config::load(&config::path()) {
        Ok(c) => (c, None),
        Err(e) => (Config::default(), Some(e)),
    };
    // A file with a mistake is not "saved": the first change in Settings keeps a copy of it.
    let saved = if problem.is_some() { String::new() } else { saved };
    let (dim, dim_rx) = channel();
    let app = Arc::new(App {
        hub: Mutex::default(),
        state: Mutex::new(State { cfg: cfg.clone(), saved, pending: None, turn: 0, lights: Vec::new() }),
        dim: Mutex::new(dim),
    });
    app.publish_config(&cfg);
    app.send("wallpapers", json!({ "items": system::wallpapers() }), true);
    app.send_lights(&[]);
    app.publish_theme(&cfg);
    if let Some(e) = problem {
        app.send("error", json!({ "message": format!("{e}. Default settings are used."), "startup": true }), true);
    }

    let a = app.clone();
    thread::spawn(move || {
        a.replugged();
        a.refresh_screens();
        a.publish_wallpaper(&cfg);
        a.write_keybinds(&cfg);
        render::reload_openbox();
        system::prepare_lock(&read_screens().unwrap_or_default());
    });
    let a = app.clone();
    thread::spawn(move || {
        let l = system::lights();
        lock(&a.state).lights = l.clone();
        a.send_lights(&l);
    });
    for f in [watch_x, watch_config] {
        let a = app.clone();
        thread::spawn(move || f(a));
    }
    let a = app.clone();
    thread::spawn(move || dimmer(a, dim_rx));

    for s in listener.incoming().flatten() {
        let a = app.clone();
        thread::spawn(move || a.serve(s));
    }
    Ok(())
}

/// Sends one command, waits until it is done and reports its error, if any.
pub fn client(line: &str) -> Result<(), String> {
    let mut s = UnixStream::connect(socket_path()).map_err(|_| "dots is not running (start it with: dots daemon)".to_string())?;
    writeln!(s, "{line}").map_err(|e| e.to_string())?;
    s.shutdown(std::net::Shutdown::Write).map_err(|e| e.to_string())?;
    let mut problem = Ok(());
    for l in BufReader::new(s).lines().map_while(Result::ok) {
        let v: Value = serde_json::from_str(&l).unwrap_or_default();
        if v["type"] == "error" && v["startup"] != true {
            problem = Err(v["message"].as_str().unwrap_or("error").to_string());
        }
    }
    problem
}
