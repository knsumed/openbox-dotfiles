pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Link to `dots daemon`. Every property keeps its last known value while the daemon is away.
Singleton {
    id: root

    readonly property alias connected: sock.connected
    property var config: ({
        palette: "jinx", dark: true, wallpaper: "", bar_color: "", bar_position: "top", dock: true,
        pins: ["kitty", "thunar", "firefox", "org.gnome.Rhythmbox3", "dots-settings"],
        widgets: { player: true, lyrics: true, clock: true }, positions: {}, keybinds: {}
    })
    property var theme: ({
        dark: true, palettes: [],
        colors: {
            bg: "#100d20", surface: "#1a1730", surface2: "#3b3660", text: "#eeecfa", muted: "#aca8cc",
            primary: "#3db4ee", on_primary: "#100d20", secondary: "#f364b6", on_secondary: "#100d20",
            accent: "#b4e04a", copper: "#d99b6c", bar: "#100d20", on_bar: "#eeecfa"
        }
    })
    property var windows: []
    property var desktops: ({ count: 4, current: 0 })
    property var screens: []
    property var wallpapers: []
    property var brightness: []
    property var lyrics: null
    property int confirmSeconds: 0

    signal uiAction(string action)
    signal keysRecorded(string keys)
    signal error(string message)
    signal lost()

    function send(obj) {
        if (!sock.connected)
            return;
        sock.write(JSON.stringify(obj) + "\n");
        sock.flush();
    }

    // Applied here at once so controls never lag; the daemon's next `config` is authoritative.
    function set(key, value) {
        const c = JSON.parse(JSON.stringify(config)), path = key.split("."), last = path.pop();
        let o = c;
        for (const p of path)
            o = o[p];
        o[last] = value;
        config = c;
        send({ cmd: "set", key: key, value: value });
    }

    function setBrightness(id, value) {
        brightness = brightness.map(b => b.id === id ? Object.assign({}, b, { value: value }) : b);
        send({ cmd: "set_brightness", id: id, value: value });
    }

    function fileUrl(path) { return path ? "file://" + path.split("/").map(encodeURIComponent).join("/") : ""; }
    function receive(line) {
        let m;
        try {
            m = JSON.parse(line);
        } catch (e) {
            console.warn("dots daemon sent a line that is not JSON");
            return;
        }
        switch (m.type) {
        case "config": config = m; break;
        case "theme": theme = m; break;
        case "windows": windows = m.windows; break;
        case "desktops": desktops = m; break;
        case "screens": screens = m.screens; break;
        case "wallpapers": wallpapers = m.items; break;
        case "brightness": brightness = m.items; break;
        case "lyrics": lyrics = m; break;
        case "screens_confirm": confirmSeconds = m.seconds; break;
        case "keys": keysRecorded(m.keys); break;
        case "ui": uiAction(m.action); break;
        case "error": error(m.message); break;
        }
    }

    Socket {
        id: sock
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/dots.sock"
        connected: true
        parser: SplitParser { onRead: line => root.receive(line) }
    }

    // One try per second; every tenth one also starts the daemon again (a second instance exits by itself).
    Timer {
        property int tries: 0
        interval: 1000
        repeat: true
        running: !sock.connected
        onRunningChanged: tries = 0
        onTriggered: {
            if (++tries % 10 === 3) {
                Quickshell.execDetached(["sh", "-c", "command -v dots >/dev/null && exec dots daemon"]);
                if (tries === 3)
                    root.lost();
            }
            sock.connected = true;
        }
    }
}
