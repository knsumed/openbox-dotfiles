import QtQuick
import qs.services

// Icon of an application, or its first letter on a tile when the theme has none.
Item {
    id: root

    property string icon
    property string name
    property real size: 54
    readonly property string source: Apps.icon(icon)

    implicitWidth: size
    implicitHeight: size

    Image {
        id: img
        anchors.fill: parent
        source: root.source
        sourceSize: Qt.size(root.size * 1.5, root.size * 1.5) // stays sharp when an icon grows
        asynchronous: true
        smooth: true
        mipmap: true
    }
    Rectangle {
        visible: root.source === "" || img.status === Image.Error
        anchors { fill: parent; margins: root.size * .07 }
        radius: root.size * .25
        color: Theme.track
        Label { anchors.centerIn: parent; text: (root.name[0] ?? "?").toUpperCase(); font { pixelSize: root.size * .42; weight: Font.DemiBold } }
    }
}
