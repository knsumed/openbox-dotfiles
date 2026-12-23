import QtQuick
import qs.services

// Text button.
Press {
    id: root
    property bool quiet: false
    label: text
    property string text
    implicitWidth: t.implicitWidth + 40
    implicitHeight: 40
    opacity: enabled ? 1 : .5
    scale: pressed ? .94 : 1
    Behavior on scale { NumberAnimation { duration: 400; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.quiet ? Theme.track : Theme.acc
        opacity: root.hovered ? .88 : 1
    }
    Label {
        id: t
        anchors.centerIn: parent
        text: root.text
        color: root.quiet ? Theme.text : Theme.accText
        font { pixelSize: 14; weight: Font.Medium }
    }
}
