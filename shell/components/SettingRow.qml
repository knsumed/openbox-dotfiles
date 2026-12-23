import QtQuick
import QtQuick.Layouts
import qs.services

// A settings line: icon, title, small text, then its controls.
Rectangle {
    id: root

    property string icon
    property string title
    property string sub
    property color subColor: Theme.muted
    property int indent: 0
    default property alias controls: slot.data

    width: parent?.width ?? 0
    implicitHeight: Math.max(54, line.implicitHeight + 12)
    radius: 18
    color: Theme.inset

    RowLayout {
        id: line
        anchors { fill: parent; leftMargin: 20 + root.indent; rightMargin: 20 }
        spacing: 16
        Icon { visible: root.icon !== ""; name: root.icon; size: 20; color: Theme.acc; Layout.preferredWidth: 20 }
        ColumnLayout {
            spacing: 0
            Layout.fillWidth: true
            Layout.minimumWidth: 90
            Label { text: root.title; Layout.fillWidth: true }
            Label { visible: text !== ""; text: root.sub; color: root.subColor; font.pixelSize: 13; wrapMode: Text.WordWrap; Layout.fillWidth: true }
        }
        RowLayout { id: slot; spacing: 12 }
    }
}
