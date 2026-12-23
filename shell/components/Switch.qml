import QtQuick
import qs.services

Press {
    id: root
    property bool on: false
    role: Accessible.CheckBox
    Accessible.checkable: true
    Accessible.checked: on
    implicitWidth: 52
    implicitHeight: 30
    opacity: enabled ? 1 : .5

    Rectangle {
        anchors.fill: parent
        radius: 15
        color: root.on ? Theme.acc : Theme.track
        Behavior on color { ColorAnimation { duration: 250 } }
    }
    Rectangle {
        x: root.on ? 27 : 5
        y: 5
        width: 20
        height: 20
        radius: 10
        color: root.on ? Theme.accText : Theme.text
        Behavior on x { NumberAnimation { duration: 450; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
    }
}
