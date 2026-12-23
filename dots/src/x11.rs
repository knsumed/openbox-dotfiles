use serde::Serialize;
use std::error::Error;
use x11rb::connection::Connection;
use x11rb::protocol::randr::{ConnectionExt as _, NotifyMask};
use x11rb::protocol::xproto::*;
use x11rb::rust_connection::RustConnection;
use x11rb::CURRENT_TIME;

x11rb::atom_manager! {
    pub Atoms: AtomsCookie {
        _NET_CLIENT_LIST, _NET_CLIENT_LIST_STACKING, _NET_ACTIVE_WINDOW, _NET_CLOSE_WINDOW,
        _NET_CURRENT_DESKTOP, _NET_NUMBER_OF_DESKTOPS, _NET_WM_DESKTOP, _NET_WM_NAME,
        _NET_WM_STATE, _NET_WM_STATE_SKIP_TASKBAR, _NET_WM_WINDOW_TYPE,
        _NET_WM_WINDOW_TYPE_DOCK, _NET_WM_WINDOW_TYPE_DESKTOP, UTF8_STRING,
    }
}

type Res<T> = Result<T, Box<dyn Error>>;

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Win {
    pub id: u32,
    pub class: String,
    pub title: String,
    pub desktop: u32,
    pub active: bool,
}

pub struct X {
    pub conn: RustConnection,
    pub root: u32,
    atoms: Atoms,
}

impl X {
    pub fn new() -> Res<X> {
        let (conn, root) = crate::screens::screen_conn()?;
        let atoms = Atoms::new(&conn)?.reply()?;
        Ok(X { conn, root, atoms })
    }

    fn cards(&self, w: u32, p: u32) -> Res<Vec<u32>> {
        Ok(self.conn.get_property(false, w, p, AtomEnum::ANY, 0, 4096)?.reply()?.value32().map(|v| v.collect()).unwrap_or_default())
    }
    fn text(&self, w: u32, p: u32) -> Res<Vec<u8>> {
        Ok(self.conn.get_property(false, w, p, AtomEnum::ANY, 0, 1024)?.reply()?.value)
    }

    fn window(&self, id: u32, active: u32) -> Res<Option<Win>> {
        let a = &self.atoms;
        let kind = self.cards(id, a._NET_WM_WINDOW_TYPE)?;
        if kind.contains(&a._NET_WM_WINDOW_TYPE_DOCK) || kind.contains(&a._NET_WM_WINDOW_TYPE_DESKTOP) || self.cards(id, a._NET_WM_STATE)?.contains(&a._NET_WM_STATE_SKIP_TASKBAR) {
            return Ok(None);
        }
        let mut title = self.text(id, a._NET_WM_NAME)?;
        if title.is_empty() {
            title = self.text(id, AtomEnum::WM_NAME.into())?;
        }
        Ok(Some(Win {
            id,
            class: self.class(id)?,
            title: String::from_utf8_lossy(&title).into(),
            desktop: self.cards(id, a._NET_WM_DESKTOP)?.first().copied().unwrap_or(0),
            active: id == active,
        }))
    }
    fn class(&self, id: u32) -> Res<String> {
        let v = self.text(id, AtomEnum::WM_CLASS.into())?;
        Ok(v.split(|b| *b == 0).nth(1).map(|b| String::from_utf8_lossy(b).into()).unwrap_or_default())
    }

    pub fn active(&self) -> Res<u32> {
        Ok(self.cards(self.root, self.atoms._NET_ACTIVE_WINDOW)?.first().copied().unwrap_or(0))
    }

    pub fn windows(&self) -> Res<Vec<Win>> {
        let active = self.active()?;
        let ids = self.cards(self.root, self.atoms._NET_CLIENT_LIST)?;
        // A window may close while it is being read.
        Ok(ids.into_iter().filter_map(|id| self.window(id, active).ok().flatten()).collect())
    }

    /// (count, current)
    pub fn desktops(&self) -> Res<(u32, u32)> {
        let one = |p| self.cards(self.root, p).map(|v| v.first().copied());
        Ok((one(self.atoms._NET_NUMBER_OF_DESKTOPS)?.unwrap_or(1), one(self.atoms._NET_CURRENT_DESKTOP)?.unwrap_or(0)))
    }

    fn ask(&self, win: u32, kind: u32, data: [u32; 5]) -> Res<()> {
        let ev = ClientMessageEvent::new(32, win, kind, data);
        self.conn.send_event(false, self.root, EventMask::SUBSTRUCTURE_NOTIFY | EventMask::SUBSTRUCTURE_REDIRECT, ev)?;
        self.sync()
    }
    /// Waits for the server: a connection closed too early loses its last requests.
    fn sync(&self) -> Res<()> {
        self.conn.get_input_focus()?.reply()?;
        Ok(())
    }
    // Source 2 means "a pager asked", which Openbox always honours.
    pub fn focus(&self, id: u32) -> Res<()> {
        self.ask(id, self.atoms._NET_ACTIVE_WINDOW, [2, 0, 0, 0, 0])
    }
    pub fn close(&self, id: u32) -> Res<()> {
        self.ask(id, self.atoms._NET_CLOSE_WINDOW, [0, 2, 0, 0, 0])
    }
    pub fn goto(&self, i: u32) -> Res<()> {
        self.ask(self.root, self.atoms._NET_CURRENT_DESKTOP, [i, 0, 0, 0, 0])
    }

    /// Openbox never focuses panels: give the keyboard to the topmost fullscreen shell overlay.
    pub fn focus_shell(&self) -> Res<bool> {
        let sizes: Vec<(u16, u16)> = crate::screens::read(&self.conn, self.root)?.iter().filter(|s| s.on).map(|s| (s.width as u16, s.height as u16)).collect();
        for id in self.cards(self.root, self.atoms._NET_CLIENT_LIST_STACKING)?.into_iter().rev() {
            // Quickshell panels carry no class, but no other dock covers a whole screen.
            if !self.cards(id, self.atoms._NET_WM_WINDOW_TYPE)?.contains(&self.atoms._NET_WM_WINDOW_TYPE_DOCK) {
                continue;
            }
            let (Ok(g), Ok(a)) = (self.conn.get_geometry(id)?.reply(), self.conn.get_window_attributes(id)?.reply()) else { continue };
            if a.map_state == MapState::VIEWABLE && sizes.iter().any(|(w, h)| g.width >= *w && g.height >= *h) {
                self.conn.set_input_focus(InputFocus::POINTER_ROOT, id, CURRENT_TIME)?;
                self.sync()?;
                return Ok(true);
            }
        }
        Ok(false)
    }

    pub fn watch(&self) -> Res<()> {
        self.conn.change_window_attributes(self.root, &ChangeWindowAttributesAux::new().event_mask(EventMask::PROPERTY_CHANGE))?.check()?;
        self.conn.randr_select_input(self.root, NotifyMask::SCREEN_CHANGE | NotifyMask::OUTPUT_CHANGE | NotifyMask::CRTC_CHANGE)?.check()?;
        self.conn.flush()?;
        Ok(())
    }
    /// Titles change on the windows themselves, not on the root.
    pub fn watch_window(&self, id: u32) {
        let _ = self.conn.change_window_attributes(id, &ChangeWindowAttributesAux::new().event_mask(EventMask::PROPERTY_CHANGE)).map(|c| c.ignore_error());
    }
}
