import QtQuick
import Quickshell
import qs.components
import qs.services

PanelWindow {
    id: bar

    readonly property bool bottom: Ui.bottom
    readonly property string screenName: screen?.name ?? ""

    anchors { left: true; right: true; top: !bottom; bottom: bottom }
    implicitHeight: 56
    exclusiveZone: 56
    color: "transparent"

    // Between the pills, clicks reach the desktop. The margin keeps the shadows.
    mask: Region {
        Region { item: leftHit }
        Region { item: rightHit }
    }
    Item { id: leftHit; x: 0; width: left.x + left.width + 10; height: bar.height }
    Item { id: rightHit; x: right.x - 10; width: bar.width - x; height: bar.height }

    function publish() {
        const y = bottom ? (screen?.height ?? 0) - 46 : 10;
        Ui.setHole(screenName, "left", Qt.rect(left.x, y, left.width, 36));
        Ui.setHole(screenName, "right", Qt.rect(right.x, y, right.width, 36));
    }
    onBottomChanged: publish()
    onScreenNameChanged: publish()

    component Pill: Press {
        id: p
        default property alias inside: row.data
        property real pad: 14
        property alias gap: row.spacing
        implicitHeight: 36
        implicitWidth: row.implicitWidth + pad * 2
        scale: pressed ? .94 : 1
        Behavior on scale { NumberAnimation { duration: 400; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
        readonly property color fg: hovered ? Theme.barAcc : Theme.barText
        Shadow { target: bg; offset.y: 2; blur: 10; color: "#33000000" }
        Rectangle { id: bg; anchors.fill: parent; radius: 18; color: Theme.bar }
        Row { id: row; x: p.pad; height: parent.height; spacing: 8 }
    }

    Row {
        id: left
        x: 12
        y: 10
        spacing: 8
        onWidthChanged: bar.publish()

        Pill {
            id: appsPill
            label: "Applications"
            onClicked: Ui.toggle("launcher", bar.screen)
            Icon { anchors.verticalCenter: parent.verticalCenter; name: "stars"; size: 18; color: Theme.barAcc }
            Label { height: parent.height; text: "Applications"; color: appsPill.fg }
        }
        Item { // desktops
            width: desks.width + 14
            height: 36
            Shadow { target: deskBg; offset.y: 2; blur: 10; color: "#33000000" }
            Rectangle { id: deskBg; anchors.fill: parent; radius: 18; color: Theme.bar }
            Row {
                id: desks
                x: 7
                Repeater {
                    model: Daemon.desktops.count
                    Press {
                        id: d
                        required property int index
                        readonly property bool on: index === Daemon.desktops.current
                        label: "Desktop " + (index + 1) + (on ? ", current" : "")
                        width: dot.width + 8
                        height: 36
                        radius: 14
                        onClicked: Daemon.send({ cmd: "goto_desktop", index: index })
                        Rectangle {
                            id: dot
                            anchors.centerIn: parent
                            width: d.on ? 22 : 8
                            height: 8
                            radius: 4
                            color: Theme.barAcc
                            opacity: d.on ? 1 : d.hovered ? .8 : .35
                            Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
                            Behavior on opacity { NumberAnimation { duration: 200 } }
                        }
                    }
                }
            }
        }
    }

    Row {
        id: right
        anchors { right: parent.right; rightMargin: 12 }
        y: 10
        spacing: 8
        onXChanged: bar.publish()
        onWidthChanged: bar.publish()

        Pill {
            id: status
            pad: 16
            gap: 18
            label: ["Quick settings", Sys.hasWifi ? "Wi-Fi " + (Sys.wifiOn ? Sys.network?.name ?? "not connected" : "off") : "",
                Sys.hasSink ? "volume " + (Sys.muted ? "muted" : Math.round(Sys.volume * 100) + "%") : "",
                Sys.hasBattery ? "battery " + Sys.batteryLevel + "%" : ""].filter(s => s).join(", ")
            onClicked: Ui.toggle("quick", bar.screen)
            Icon { visible: Sys.hasWifi; anchors.verticalCenter: parent.verticalCenter; name: "wifi"; size: 17; color: status.fg; opacity: Sys.wifiOn ? 1 : .45 }
            Icon { visible: Sys.hasSink; anchors.verticalCenter: parent.verticalCenter; name: Sys.muted || Sys.volume === 0 ? "mute" : "vol"; size: 17; color: status.fg }
            Row {
                visible: Sys.hasBattery
                height: parent.height
                spacing: 6
                Icon { anchors.verticalCenter: parent.verticalCenter; name: "batt"; level: Sys.batteryLevel / 100; size: 17; color: Theme.barPop }
                Label { height: parent.height; text: Sys.batteryLevel + "%"; font.pixelSize: 14; color: status.fg }
            }
            Label { height: parent.height; text: Time.hm; color: status.fg; font.features: { "tnum": 1 } }
        }
        Pill {
            id: power
            pad: 9.5
            label: "Power menu"
            onClicked: Ui.toggle("power", bar.screen)
            Icon { anchors.verticalCenter: parent.verticalCenter; name: "power"; size: 17; color: power.fg }
        }
    }
}
