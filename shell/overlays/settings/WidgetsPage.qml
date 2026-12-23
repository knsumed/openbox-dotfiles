import QtQuick
import qs.components
import qs.services

Column {
    id: root
    spacing: 6
    readonly property string color: Daemon.config.bar_color
    readonly property var presets: ["#16181c", "#f1ebe0", "#1f3a2e", "#1d2b4f", "#3d2447", "#b5573a"]

    Heading { first: true; text: "Desktop widgets" }
    Repeater {
        model: [["player", "music", "Music player"], ["lyrics", "lines", "Lyrics"], ["clock", "clock", "Clock"]]
        SettingRow {
            id: line
            required property var modelData
            icon: modelData[1]
            title: modelData[2]
            Switch { label: line.title; on: Daemon.config.widgets[line.modelData[0]] ?? true; onClicked: Daemon.set("widgets." + line.modelData[0], !on) }
        }
    }
    SettingRow {
        title: "Widget positions"
        sub: "Drag widgets on the desktop to move them"
        Bt { quiet: true; text: "Reset positions"; onClicked: Daemon.set("positions", {}) }
    }
    Heading { text: "Bar and dock" }
    SettingRow { title: "Dock"; sub: "Right-click an app to pin or unpin it"; Switch { label: "Show dock"; on: Daemon.config.dock; onClicked: Daemon.set("dock", !on) } }
    SettingRow {
        title: "Bar position"
        Segmented { label: "Bar position"; value: Daemon.config.bar_position; options: [{ value: "top", text: "Top" }, { value: "bottom", text: "Bottom" }]; onPicked: v => Daemon.set("bar_position", v) }
    }

    component Dot: Press {
        id: dot
        property color fill
        property string icon
        property color iconColor: Theme.acc
        property bool on: false
        role: Accessible.RadioButton
        Accessible.checkable: true
        Accessible.checked: on
        implicitWidth: 32
        implicitHeight: 32
        Rectangle { visible: dot.on; anchors { fill: parent; margins: -5 } radius: 15; color: "transparent"; border { width: 3; color: Theme.acc } }
        Rectangle {
            anchors.fill: parent
            radius: dot.on ? 10 : 16
            color: dot.fill
            border { width: 1; color: "#88888866" }
            Behavior on radius { NumberAnimation { duration: 400; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.ease } }
        }
        Icon { visible: dot.icon !== ""; anchors.centerIn: parent; name: dot.icon; size: 17; color: dot.iconColor }
    }
    SettingRow {
        implicitHeight: 72
        title: "Bar and dock colour"
        sub: root.color === "" ? "Follows the theme" : root.color === "accent" ? "Theme accent" : "Independent of the theme"
        Dot { label: "Follow the theme"; fill: Theme.card; icon: "palette"; on: root.color === ""; onClicked: Daemon.set("bar_color", "") }
        Dot { label: "Theme accent"; fill: Theme.acc; on: root.color === "accent"; onClicked: Daemon.set("bar_color", "accent") }
        Repeater {
            model: root.presets
            Dot { required property string modelData; label: "Colour " + modelData; fill: modelData; on: root.color === modelData; onClicked: Daemon.set("bar_color", modelData) }
        }
        Dot {
            label: "Choose another colour"
            on: root.color.startsWith("#") && !root.presets.includes(root.color)
            fill: on ? root.color : Theme.card
            icon: "plus"
            iconColor: on ? Theme.barText : Theme.text
            onClicked: root.custom = !root.custom
        }
    }

    property bool custom: false
    // Starts from the current colour; kept apart so that grey does not lose its hue.
    property var hsl: { const c = Qt.color(color.startsWith("#") ? color : String(Theme.acc)); return [Math.max(0, c.hslHue), c.hslSaturation, c.hslLightness]; }
    function tune(i, v) {
        const n = hsl.slice();
        n[i] = v;
        hsl = n;
        save.restart();
    }
    Timer { id: save; interval: 120; onTriggered: Daemon.set("bar_color", String(Qt.hsla(root.hsl[0], root.hsl[1], root.hsl[2], 1))) }
    Rectangle {
        visible: root.custom
        width: parent.width
        height: 116
        radius: 18
        color: Theme.inset
        Column {
            x: 20
            y: 10
            Repeater {
                model: ["Hue", "Saturation", "Lightness"]
                Row {
                    required property int index
                    required property string modelData
                    height: 32
                    Label { width: 110; height: 32; text: parent.modelData }
                    Wave { width: 330; anchors.verticalCenter: parent.verticalCenter; label: parent.modelData; value: root.hsl[parent.index]; onMoved: v => root.tune(parent.index, v) }
                }
            }
        }
        Field {
            id: hex
            readonly property bool good: /^#[0-9a-f]{6}$/i.test(text.trim())
            anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
            width: 150
            label: "Colour code"
            hint: "#3db2ee"
            text: root.color.startsWith("#") ? root.color : ""
            onAccepted: if (good) { root.hsl = [Math.max(0, Qt.color(text.trim()).hslHue), Qt.color(text.trim()).hslSaturation, Qt.color(text.trim()).hslLightness]; Daemon.set("bar_color", text.trim().toLowerCase()); }
            onCancelled: root.forceActiveFocus()
        }
    }
}
