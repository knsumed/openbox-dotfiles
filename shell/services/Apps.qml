pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Installed applications, their icons and their open windows.
Singleton {
    id: root

    readonly property string settingsId: "dots-settings"
    readonly property var all: DesktopEntries.applications.values.slice().sort((a, b) => a.name.localeCompare(b.name))

    function search(query) {
        const q = query.trim().toLowerCase();
        if (!q)
            return all;
        const rank = a => {
            const n = a.name.toLowerCase();
            return n.startsWith(q) ? 0 : n.includes(q) ? 1 : (a.genericName + " " + a.keywords.join(" ")).toLowerCase().includes(q) ? 2 : 3;
        };
        return all.map(a => [rank(a), a]).filter(x => x[0] < 3).sort((x, y) => x[0] - y[0]).map(x => x[1]);
    }

    function entryFor(cls) {
        if (!cls)
            return null; // an empty name would match any app
        return DesktopEntries.heuristicLookup(cls) ?? DesktopEntries.heuristicLookup(cls.toLowerCase());
    }

    // {id: [window]}; a window without a desktop file is kept under its class or title.
    readonly property var windowsById: {
        const all = DesktopEntries.applications.values, out = {}; // reading it refreshes this when apps change
        for (const w of Daemon.windows) {
            const id = entryFor(w.class)?.id ?? (w.class || w.title);
            out[id] = (out[id] ?? []).concat(w);
        }
        return out;
    }

    readonly property var dock: {
        const installed = DesktopEntries.applications.values;
        const pins = Daemon.config.pins.filter(id => DesktopEntries.byId(id));
        return pins.concat(Object.keys(windowsById).filter(id => id && !pins.includes(id))).map(id => ({ id: id }));
    }

    function entry(id) { return DesktopEntries.byId(id); }
    function name(id) { return entry(id)?.name ?? windowsById[id]?.[0].title ?? id; }
    function running(id) { return id === settingsId ? Ui.current === "settings" : (windowsById[id]?.length ?? 0) > 0; }
    function pinned(id) { return Daemon.config.pins.includes(id); }
    function togglePin(id) {
        const p = Daemon.config.pins;
        Daemon.set("pins", pinned(id) ? p.filter(x => x !== id) : p.concat(id));
    }

    function launch(id, screen) {
        if (id === settingsId)
            return Ui.open("settings", screen);
        Ui.close();
        const e = entry(id);
        if (!e)
            return;
        // execute() ignores Terminal=true
        if (e.runInTerminal)
            Quickshell.execDetached({ command: ["kitty"].concat(e.command), workingDirectory: e.workingDirectory });
        else
            e.execute();
    }

    // Opens the app, focuses it, or moves to its next window when it is already in front.
    function activate(id, screen) {
        const w = windowsById[id] ?? [];
        if (!w.length)
            return launch(id, screen);
        Ui.close();
        Daemon.send({ cmd: "focus_window", id: w[(w.findIndex(x => x.active) + 1) % w.length].id });
    }
    function closeAll(id) {
        if (id === settingsId)
            return Ui.close();
        for (const w of windowsById[id] ?? [])
            Daemon.send({ cmd: "close_window", id: w.id });
    }

    // Qt cannot change its icon theme while running, so the Mignon variant that matches
    // the light or dark theme is read from its folder. Other icons use the system theme.
    readonly property string mignon: `${Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share"}/icons/Mignon-pastel-`
    property var mignonNames: ({})
    function icon(name) {
        if (!name)
            return "";
        if (name.startsWith("/"))
            return Daemon.fileUrl(name);
        if (name.includes("://"))
            return name;
        if (mignonNames[name])
            return `file://${mignon}${Theme.dark ? "dark" : "light"}/scalable/apps/${name}.svg`;
        return Quickshell.iconPath(name, true);
    }

    Process {
        // Another icon theme chosen by the user wins.
        running: /^(Mignon-pastel.*)?$/.test(Quickshell.env("QS_ICON_THEME") ?? "")
        // Names present in both variants.
        command: ["sh", "-c", "cd \"$1dark/scalable/apps\" 2>/dev/null && for f in *.svg; do [ -e \"$1light/scalable/apps/$f\" ] && printf '%s\\n' \"${f%.svg}\"; done; true", "sh", root.mignon]
        stdout: StdioCollector {
            onStreamFinished: {
                const n = {};
                for (const l of text.split("\n"))
                    if (l)
                        n[l] = true;
                root.mignonNames = n;
            }
        }
    }
}
