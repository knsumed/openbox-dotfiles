import QtQuick
import qs.components
import qs.services

Overlay {
    id: win
    name: "quick"
    overBar: false
    content: Component {
        FocusScope {
            id: root
            focus: true
            property real phase: 0
            FrameAnimation { running: win.open; onTriggered: root.phase += frameTime * 1000 / 420 }

            component Tile: Press {
                id: tile
                property string icon
                property string sub
                property bool on: false
                property bool arrow: false
                role: Accessible.CheckBox
                Accessible.checkable: true
                Accessible.checked: on
                width: 196
                height: 68
                radius: on ? 32 : 24
                scale: pressed ? .95 : 1
                Behavior on scale { NumberAnimation { duration: 400; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
                Behavior on radius { NumberAnimation { duration: 350; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.ease } }
                readonly property color fg: on ? Theme.accText : Theme.text
                Rectangle { anchors.fill: parent; radius: tile.radius; color: tile.on ? Theme.acc : Theme.inset; Behavior on color { ColorAnimation { duration: 300 } } }
                Icon { x: 14; anchors.verticalCenter: parent.verticalCenter; name: tile.icon; size: 21; color: tile.on ? Theme.accText : Theme.acc }
                Column {
                    x: 45
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - (tile.arrow ? 40 : 14)
                    Label { width: parent.width; text: tile.label; color: tile.fg }
                    Label { width: parent.width; text: tile.sub; color: tile.on ? Theme.accText : Theme.muted; font.pixelSize: 13 }
                }
                Press {
                    visible: tile.arrow
                    x: parent.width - 40
                    y: 16
                    width: 36
                    height: 36
                    label: tile.label + " settings"
                    onClicked: Ui.open("settings", win.screen, "Wi-Fi & Bluetooth")
                    Rectangle { anchors.fill: parent; radius: 18; color: "#888888"; opacity: parent.hovered ? .2 : 0 }
                    Icon { anchors.centerIn: parent; rotation: -90; name: "chev"; size: 17; color: tile.on ? Theme.accText : Theme.muted }
                }
            }
            component Level: Item {
                id: level
                property string icon
                property alias wave: w
                width: parent?.width ?? 0
                height: 46
                Icon { x: 8; anchors.verticalCenter: parent.verticalCenter; name: level.icon; size: 20; color: Theme.acc }
                Wave { id: w; x: 42; width: parent.width - 42 - 64; anchors.verticalCenter: parent.verticalCenter; phase: root.phase }
                Label { x: parent.width - 50; width: 42; height: parent.height; horizontalAlignment: Text.AlignRight; text: Math.round(w.value * 100) + "%"; font.pixelSize: 14 }
            }

            Shadow { target: card; offset.y: 18; blur: 44; color: "#66000000" }
            Rectangle {
                id: card
                x: parent.width - 56 - width
                y: Ui.bottom ? parent.height - 56 - height : 56
                width: 440
                height: col.height + 40
                radius: 36
                color: Theme.card
                opacity: win.fade
                scale: .8 + .2 * win.grow
                transformOrigin: Ui.bottom ? Item.BottomRight : Item.TopRight
                Accessible.role: Accessible.Dialog
                Accessible.name: "Quick settings"
                MouseArea { anchors.fill: parent }

                Column {
                    id: col
                    x: 20
                    y: 22
                    width: 400
                    Item {
                        width: parent.width
                        height: 68
                        Text { id: big; x: 6; y: -7; text: Time.hm; color: Theme.acc; font { family: Theme.font; pixelSize: 52; weight: Font.DemiBold; features: { "tnum": 1 } } }
                        Text { anchors { right: parent.right; rightMargin: 6; baseline: big.baseline }
                            text: Time.date; color: Theme.muted; font { family: Theme.font; pixelSize: 15 } }
                    }
                    Flow {
                        width: parent.width
                        spacing: 8
                        Tile { visible: Sys.hasWifi; icon: "wifi"; label: "Wi-Fi"; arrow: true; on: Sys.wifiOn; sub: on ? Sys.network?.name ?? "Not connected" : "Off"; onClicked: Sys.setWifi(!on) }
                        Tile { visible: Sys.hasBt; icon: "bt"; label: "Bluetooth"; arrow: true; on: Sys.btOn; sub: on ? Sys.btDevice?.name ?? "No device" : "Off"; onClicked: Sys.bt.enabled = !on }
                        Tile { icon: "moon"; label: "Dark theme"; on: Daemon.config.dark; sub: on ? "On" : "Off"; onClicked: Daemon.set("dark", !on) }
                        Tile { visible: Sys.hasSink; icon: "mute"; label: "Mute"; on: Sys.muted; sub: on ? "On" : "Off"; onClicked: Sys.sink.audio.muted = !on }
                    }
                    Item { width: 1; height: 12 }
                    Level { visible: Sys.hasSink; icon: Sys.muted ? "mute" : "vol"; wave { label: "Volume"; value: Sys.volume; onMoved: v => Sys.setVolume(v) } }
                    Level {
                        id: light
                        // The screen the panel is on, else the first that can be dimmed.
                        readonly property var item: Daemon.brightness.find(b => b.name === win.screen?.name) ?? Daemon.brightness[0] ?? null
                        visible: item !== null
                        icon: "sun"
                        wave { label: "Brightness"; from: .05; value: (light.item?.value ?? 0) / 100; onMoved: v => Daemon.setBrightness(light.item.id, Math.round(v * 100)) }
                    }
                    Item {
                        width: parent.width
                        height: 54
                        Icon { visible: Sys.hasBattery; x: 8; y: 22; name: "batt"; level: Sys.batteryLevel / 100; size: 23; color: Theme.pop }
                        Column {
                            visible: Sys.hasBattery
                            x: 43
                            y: 14
                            Label { text: Sys.batteryLevel + "%" }
                            Label { text: Sys.batteryTime; color: Theme.muted; font.pixelSize: 13 }
                        }
                        Bt { quiet: true; text: "All settings"; anchors.right: parent.right; y: 13; onClicked: Ui.open("settings", win.screen) }
                    }
                }
            }
        }
    }
}
