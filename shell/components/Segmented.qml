import QtQuick
import qs.services

// One choice among a few. options: [{value, text}]
Rectangle {
    id: root

    property var options: []
    property var value
    property string label
    property real maxWidth: 420
    signal picked(var value)

    color: Theme.card
    radius: 22
    implicitWidth: flow.width + 8
    implicitHeight: flow.height + 8
    Accessible.role: Accessible.Grouping
    Accessible.name: label

    Flow {
        id: flow
        x: 4
        y: 4
        // Flow has no natural width: take one line when it fits.
        width: {
            let w = 0;
            for (let i = 0; i < rep.count; i++)
                w += rep.itemAt(i)?.implicitWidth ?? 0;
            return Math.min(w, root.maxWidth);
        }
        Repeater {
            id: rep
            model: root.options
            Press {
                id: opt
                required property var modelData
                readonly property bool on: modelData.value === root.value
                role: Accessible.RadioButton
                Accessible.checkable: true
                Accessible.checked: on
                label: modelData.text
                implicitWidth: Math.min(t.implicitWidth + 36, root.maxWidth)
                implicitHeight: 36
                onClicked: root.picked(modelData.value)
                Rectangle { anchors.fill: parent; radius: 18; color: Theme.acc; opacity: opt.on ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 200 } } }
                Label {
                    id: t
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, opt.width - 24)
                    text: opt.modelData.text
                    color: opt.on ? Theme.accText : opt.hovered ? Theme.acc : Theme.text
                    font { pixelSize: 14; weight: opt.on ? Font.Medium : Font.Normal }
                }
            }
        }
    }
}
