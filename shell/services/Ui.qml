pragma Singleton
import QtQuick
import Quickshell

// Which overlay is open, and where. Only one at a time.
Singleton {
    id: root

    property string current: ""
    property string page: "Screens"
    property ShellScreen screen: primary
    property bool lyricsMini: false
    property bool takesErrors: false // the Keybinds page shows the daemon's errors itself

    readonly property var names: ["launcher", "wallpapers", "settings", "power", "quick"]
    readonly property bool bottom: Daemon.config.bar_position === "bottom"
    // Work area: the bar takes 56 px, the dock 72 px on top of its margin.
    readonly property int areaTop: bottom ? 12 : 56
    readonly property int barInset: bottom ? 56 : 12
    readonly property int areaBottom: barInset + (Daemon.config.dock ? 72 : 0)

    readonly property ShellScreen primary: {
        const p = Daemon.screens.find(s => s.primary && s.on);
        return Quickshell.screens.find(s => p && s.name === p.name) ?? Quickshell.screens[0] ?? null;
    }

    // Bar and dock rectangles per screen, so overlays can let clicks through to them.
    property var holes: ({})
    function setHole(screenName, key, rect) {
        const h = Object.assign({}, holes);
        h[screenName] = Object.assign({}, h[screenName], { [key]: rect });
        holes = h;
    }

    function open(name, on, pg) {
        if (pg)
            page = pg;
        screen = on ?? primary;
        current = name;
    }
    function close() { current = ""; }
    function toggle(name, on) {
        if (current === name)
            close();
        else
            open(name, on);
    }

    Connections {
        target: Daemon
        function onUiAction(action) {
            if (root.names.includes(action))
                root.toggle(action);
        }
        // The question must be visible and alone.
        function onConfirmSecondsChanged() {
            if (Daemon.confirmSeconds > 0)
                root.close();
        }
    }
}
