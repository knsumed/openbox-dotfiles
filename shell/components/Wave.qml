import QtQuick
import QtQuick.Shapes
import qs.services

// Slider: a wave up to the handle, then a thin line with an end dot.
Item {
    id: root

    property real value: 0 // 0 to 1
    property real from: 0
    property real step: .05
    property string label
    property real amplitude: 2.7
    property real phase: 0 // radians
    signal moved(real value)

    readonly property bool dragging: mouse.pressed
    readonly property real handleX: 2 + (width - 8) * value

    implicitHeight: 24
    activeFocusOnTab: enabled
    Accessible.role: Accessible.Slider
    Accessible.name: `${label} ${Math.round(value * 100)}%`
    Accessible.focusable: true
    Accessible.onIncreaseAction: go(value + step)
    Accessible.onDecreaseAction: go(value - step)
    Keys.onLeftPressed: go(value - step)
    Keys.onRightPressed: go(value + step)

    function go(v) { moved(Math.max(from, Math.min(1, v))); }

    Rectangle { // what remains
        x: root.handleX + 9
        y: 10.7
        width: Math.max(0, root.width - 2 - x)
        height: 2.6
        color: Theme.mix(Theme.text, Theme.card, .26)
    }
    Rectangle { x: root.width - 3.9; y: 10.1; width: 3.8; height: 3.8; radius: 1.9; color: Theme.text }

    // The wave is drawn once, one period too long, and slides under the clip: no new geometry per frame.
    Item {
        width: Math.max(0, root.handleX - 5)
        height: parent.height
        clip: true
        Shape {
            x: root.phase / (2 * Math.PI) * 25.8 % 25.8 - 25.8
            width: root.width + 26
            height: 24
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Theme.acc
                strokeWidth: 3
                fillColor: "transparent"
                joinStyle: ShapePath.RoundJoin
                PathPolyline {
                    path: {
                        const p = [];
                        for (let q = 0; q <= root.width + 26; q += 1.5)
                            p.push(Qt.point(q, 12 - root.amplitude * Math.sin(q * 2 * Math.PI / 25.8)));
                        return p;
                    }
                }
            }
        }
    }
    Rectangle { x: root.handleX; y: 2.7; width: 4; height: 18.6; radius: 1.5; color: Theme.acc; visible: root.enabled }

    Rectangle {
        anchors { fill: parent; margins: -4 }
        radius: 8
        color: "transparent"
        border { width: 2; color: Theme.acc }
        visible: root.activeFocus
    }
    MouseArea {
        id: mouse
        anchors { fill: parent; topMargin: -4; bottomMargin: -4 }
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        onPressed: e => root.go((e.x - 4) / (root.width - 8))
        onPositionChanged: e => root.go((e.x - 4) / (root.width - 8))
        onWheel: e => root.go(root.value + (e.angleDelta.y > 0 ? root.step : -root.step))
    }
}
