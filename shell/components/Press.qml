import QtQuick
import qs.services

// Base of everything clickable: mouse, keyboard, focus ring and accessible name.
Item {
    id: root

    property string label
    property int role: Accessible.Button
    property real radius: height / 2
    property bool ring: true
    readonly property bool hovered: mouse.containsMouse
    readonly property bool pressed: mouse.pressed
    property alias hoverEnabled: mouse.hoverEnabled
    signal clicked()
    signal menu() // right click or the Menu key

    activeFocusOnTab: enabled
    Accessible.role: role
    Accessible.name: label
    Accessible.focusable: true
    Accessible.onPressAction: clicked()
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    Keys.onSpacePressed: clicked()
    Keys.onMenuPressed: menu()

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: e => e.button === Qt.RightButton ? root.menu() : root.clicked()
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: -4
        z: 9
        radius: root.radius + 4
        color: "transparent"
        border { width: 2; color: Theme.acc }
        visible: root.ring && root.activeFocus
    }
}
