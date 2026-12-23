import QtQuick
import QtQuick.Effects

// Soft shadow under its target. Declare it before the target.
// Not RectangularShadow: Debian 13 has Qt 6.8, which lacks it. 1.6 gives the same softness.
Item {
    id: root
    property Item target
    property vector2d offset: Qt.vector2d(0, 6)
    property real blur: 22
    property color color: "#38000000"
    anchors.fill: target
    opacity: target?.opacity ?? 1
    scale: target?.scale ?? 1
    transformOrigin: target?.transformOrigin ?? Item.Center
    readonly property int pad: Math.round(blur * 1.6)
    Item {
        id: shape
        visible: false
        width: root.width + root.pad * 2
        height: root.height + root.pad * 2
        Rectangle { anchors.fill: parent; anchors.margins: root.pad; radius: root.target?.radius ?? 0; color: root.color }
    }
    MultiEffect {
        source: shape
        x: root.offset.x - root.pad
        y: root.offset.y - root.pad
        width: shape.width
        height: shape.height
        autoPaddingEnabled: false // its own padding is not updated when the target grows
        blurEnabled: true
        blur: 1
        blurMax: root.pad
        layer.enabled: true // drawn once, not again for every frame of the window
    }
}
