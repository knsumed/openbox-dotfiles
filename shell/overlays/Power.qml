import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs.components
import qs.services

Overlay {
    id: win
    name: "power"
    content: Component {
        FocusScope {
            id: root
            focus: true
            property int sel: 1
            readonly property var entries: [
                { text: "Lock", icon: "lock", cmd: "lock" }, { text: "Sleep", icon: "moon", cmd: "sleep" }, { text: "Log out", icon: "out", cmd: "logout" },
                { text: "Restart", icon: "restart", cmd: "reboot" }, { text: "Power off", icon: "power", cmd: "poweroff" }]
            function run(i) {
                Ui.close();
                Daemon.send({ cmd: entries[i].cmd });
            }
            Keys.onLeftPressed: sel = (sel + 4) % 5
            Keys.onRightPressed: sel = (sel + 1) % 5
            Keys.onReturnPressed: run(sel)
            Keys.onEnterPressed: run(sel)

            // The wallpaper stands in for what is behind: a real blur of the windows needs the compositor.
            Rectangle {
                anchors.fill: parent
                color: Qt.darker(Theme.inset, 1.3)
                opacity: win.fade
                Image {
                    id: wall
                    anchors.fill: parent
                    source: Daemon.fileUrl(Daemon.config.wallpaper)
                    sourceSize.width: 240
                    fillMode: Image.PreserveAspectCrop
                    verticalAlignment: Image.AlignTop
                    visible: false
                }
                MultiEffect { anchors.fill: parent; source: wall; visible: wall.status === Image.Ready; autoPaddingEnabled: false; blurEnabled: true; blur: 1; blurMax: 64; colorization: 0; brightness: -.05 }
                Rectangle { anchors.fill: parent; color: Qt.alpha("#07050f", .68) }
            }

            FileView { id: up; path: "/proc/uptime"; blockLoading: true }
            readonly property string uptime: {
                const m = Math.floor(parseFloat(up.text()) / 60), d = Math.floor(m / 1440), h = Math.floor(m / 60) % 24;
                return "Up " + (d ? d + " d " : "") + (h ? h + " h " : "") + m % 60 + " min";
            }

            Shadow { target: card; offset.y: 18; blur: 44; color: "#66000000" }
            Rectangle {
                id: card
                anchors.centerIn: parent
                width: 620
                height: 294
                radius: 24
                color: Qt.alpha(Theme.card, .94)
                opacity: win.fade
                scale: .8 + .2 * win.grow
                Accessible.role: Accessible.Dialog
                Accessible.name: "Power menu"
                MouseArea { anchors.fill: parent }

                Rectangle {
                    x: 27
                    y: 33
                    width: 44
                    height: 44
                    radius: 22
                    color: "transparent"
                    border { width: 3; color: Theme.text }
                    Rectangle { x: 14; y: 9; width: 16; height: 16; radius: 8; color: Theme.text }
                    Item { x: 5; y: 28; width: 34; height: 11; clip: true; Rectangle { x: 3; width: 28; height: 28; radius: 14; color: Theme.text } }
                }
                Label { x: 88; y: 33; width: 330; height: 24; text: "See you soon, " + (Quickshell.env("USER") || "friend"); font { pixelSize: 18; weight: Font.DemiBold } }
                Label { x: 88; y: 59; width: 330; text: root.uptime + " · " + Time.shortDate; color: Theme.muted; font.pixelSize: 13 }
                Press {
                    x: Sys.hasBattery ? 447 : 565
                    y: 31
                    width: 28
                    height: 28
                    label: "Reload the interface"
                    onClicked: Quickshell.reload(true)
                    Icon { anchors.centerIn: parent; name: "restart"; size: 20; color: parent.hovered ? Theme.text : Theme.muted }
                }
                Row {
                    visible: Sys.hasBattery
                    anchors { right: parent.right; rightMargin: 32 }
                    y: 34
                    spacing: 7
                    Icon { anchors.verticalCenter: parent.verticalCenter; name: "batt"; level: Sys.batteryLevel / 100; size: 22; color: Theme.pop }
                    Label { height: 22; text: Sys.batteryLevel + "%"; color: Theme.muted; font.pixelSize: 13 }
                }

                Row {
                    x: 18
                    y: 103
                    Repeater {
                        model: root.entries
                        Press {
                            id: b
                            required property var modelData
                            required property int index
                            readonly property bool on: index === root.sel
                            width: 117
                            height: 122
                            ring: false
                            activeFocusOnTab: false // arrows move here
                            label: modelData.text
                            onHoveredChanged: if (hovered) root.sel = index
                            onClicked: root.run(index)
                            Rectangle {
                                id: face
                                anchors.centerIn: parent
                                width: 108
                                height: 122
                                radius: b.pressed ? 54 : 38
                                color: b.on ? Theme.hot : Qt.alpha(Theme.hot, 0)
                                scale: b.pressed ? .92 : 1
                                Behavior on color { ColorAnimation { duration: 220 } }
                                Behavior on radius { NumberAnimation { duration: 250 } }
                                Behavior on scale { NumberAnimation { duration: 400; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
                                Icon { anchors.horizontalCenter: parent.horizontalCenter; y: 31; size: 30; name: b.modelData.icon; filled: b.on && name === "moon"; color: b.on ? Theme.hotText : Theme.text }
                                Label { anchors.horizontalCenter: parent.horizontalCenter; y: 85; text: b.modelData.text; font.pixelSize: 14; color: b.on ? Theme.hotText : Theme.text }
                            }
                        }
                    }
                }
                Label { y: 250; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "Arrows to move · Enter to confirm · Esc to close"; color: Theme.muted; font.pixelSize: 13 }
            }
        }
    }
}
