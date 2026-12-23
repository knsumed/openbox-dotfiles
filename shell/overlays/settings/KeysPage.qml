import QtQuick
import qs.components
import qs.services

Column {
    id: root
    spacing: 6

    readonly property var actions: [
        ["open_applications", "Open applications"], ["open_wallpapers", "Open wallpapers"], ["open_settings", "Open settings"], ["open_power", "Open power menu"],
        ["lock", "Lock screen"], ["open_terminal", "Open terminal"], ["close_window", "Close window"], ["next_desktop", "Next desktop"],
        ["previous_desktop", "Previous desktop"], ["play_pause", "Play or pause"]]
    property string recording: ""
    property string errorFor: ""
    property string errorText: ""

    // "W-S-Return" becomes "Super + Shift + Enter"
    function pretty(keys) {
        const p = keys.split("-"), k = p.pop();
        const names = { W: "Super", C: "Ctrl", A: "Alt", S: "Shift", Return: "Enter", space: "Space", Prior: "Page Up", Next: "Page Down" };
        return p.map(m => names[m] ?? m).concat(names[k] ?? (k.length === 1 ? k.toUpperCase() : k)).join(" + ");
    }
    function record(action) {
        const again = recording === action;
        stop();
        if (again || !Daemon.connected)
            return;
        recording = action;
        errorFor = "";
        Daemon.send({ cmd: "record_keys" });
    }
    function stop() {
        if (recording)
            Daemon.send({ cmd: "cancel_keys" });
        recording = "";
    }

    Component.onDestruction: {
        stop();
        Ui.takesErrors = false;
    }
    Connections {
        target: Daemon
        function onKeysRecorded(keys) {
            const a = root.recording;
            root.recording = "";
            if (!a || !keys)
                return;
            root.errorFor = a;
            root.errorText = "";
            Ui.takesErrors = true;
            answer.restart();
            Daemon.send({ cmd: "set_keybind", action: a, keys: keys });
        }
        function onError(message) {
            if (Ui.takesErrors)
                root.errorText = message;
        }
    }
    Timer { id: answer; interval: 1500; onTriggered: Ui.takesErrors = false }

    Label { height: 28; verticalAlignment: Text.AlignTop; text: Daemon.connected ? "Select a shortcut, then press the new keys. Esc cancels." : "Shortcuts cannot be changed: the desktop service is not running"; color: Theme.muted; font.pixelSize: 14 }
    Repeater {
        model: root.actions
        SettingRow {
            id: line
            required property var modelData
            readonly property string action: modelData[0]
            readonly property bool rec: root.recording === action
            implicitHeight: sub ? 58 : 46
            title: modelData[1]
            sub: root.errorFor === action ? root.errorText : ""
            subColor: Theme.hot
            Press {
                implicitWidth: Math.max(150, t.implicitWidth + 28)
                implicitHeight: 36
                radius: 12
                enabled: Daemon.connected
                label: `${line.title}: ${t.text}`
                onClicked: root.record(line.action)
                Rectangle { anchors.fill: parent; radius: 12; color: line.rec ? Theme.acc : Theme.card }
                Label {
                    id: t
                    anchors.centerIn: parent
                    text: line.rec ? "Press keys" : root.pretty(Daemon.config.keybinds[line.action] ?? "Not set")
                    color: line.rec ? Theme.accText : parent.hovered ? Theme.acc : Theme.text
                    font { family: Theme.mono; pixelSize: 13; weight: Font.Medium }
                }
            }
        }
    }
    Item { width: 1; height: 2 }
    Bt { anchors.right: parent.right; quiet: true; enabled: Daemon.connected; text: "Restore defaults"; onClicked: { root.stop(); root.errorFor = ""; Daemon.send({ cmd: "reset_keybinds" }); } }
}
