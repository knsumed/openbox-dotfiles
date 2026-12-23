import QtQuick
import qs.components
import qs.services

// "Keep this layout?" The daemon reverts by itself at the end of the countdown.
Overlay {
    id: win
    name: "confirm"
    open: Daemon.confirmSeconds > 0
    screen: Ui.primary
    onDismissed: {} // only an answer or the countdown closes it

    property int left: 0
    onOpenChanged: left = Daemon.confirmSeconds
    Timer { interval: 1000; repeat: true; running: win.open && win.left > 0; onTriggered: win.left-- }

    content: Component {
        FocusScope {
            focus: true
            Keys.onEscapePressed: Daemon.send({ cmd: "revert_screens" })
            Rectangle { anchors.fill: parent; color: "#80000000"; opacity: win.fade }
            Shadow { target: card; offset.y: 18; blur: 44; color: "#66000000" }
            Rectangle {
                id: card
                anchors.centerIn: parent
                width: 460
                height: col.height + 56
                radius: 36
                color: Theme.card
                opacity: win.fade
                scale: .8 + .2 * win.grow
                Accessible.role: Accessible.AlertMessage
                Accessible.name: "Keep this screen layout?"
                MouseArea { anchors.fill: parent }
                Column {
                    id: col
                    x: 30
                    y: 28
                    width: 400
                    spacing: 8
                    Label { text: "Keep this screen layout?"; font { pixelSize: 20; weight: Font.DemiBold } }
                    Label { width: parent.width; text: `The previous layout comes back in ${win.left} second${win.left === 1 ? "" : "s"}.`; color: Theme.muted }
                    Item { width: 1; height: 8 }
                    Rectangle {
                        width: parent.width
                        height: 6
                        radius: 3
                        color: Theme.track
                        Rectangle { height: 6; radius: 3; color: Theme.acc; width: parent.width * win.left / 15; Behavior on width { NumberAnimation { duration: 1000 } } }
                    }
                    Item { width: 1; height: 8 }
                    Row {
                        anchors.right: parent.right
                        spacing: 10
                        Bt { text: "Revert"; quiet: true; focus: true; KeyNavigation.right: keep; onClicked: Daemon.send({ cmd: "revert_screens" }) }
                        Bt { id: keep; text: "Keep"; onClicked: Daemon.send({ cmd: "confirm_screens" }) }
                    }
                }
            }
        }
    }
}
