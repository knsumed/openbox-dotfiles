import QtQuick
import qs.services

// Small round icon button.
Press {
    id: root
    property string icon
    property real iconSize: 15
    property color tint: Theme.acc
    property color fill: Theme.inset
    implicitWidth: 30
    implicitHeight: 30
    Rectangle { anchors.fill: parent; radius: height / 2; color: root.hovered ? Theme.track : root.fill }
    Icon { anchors.centerIn: parent; name: root.icon; size: root.iconSize; color: root.tint }
}
