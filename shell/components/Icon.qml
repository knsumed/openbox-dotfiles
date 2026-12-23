import QtQuick
import QtQuick.Shapes

// Line icons drawn on a 24 x 24 grid.
Shape {
    id: root

    property string name
    property color color
    property real size: 20
    property bool filled: name === "stars"
    property real weight: 2

    property real level: 1 // battery charge

    implicitWidth: size
    implicitHeight: size
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        scale: Qt.size(root.size / 24, root.size / 24)
        strokeColor: root.color
        strokeWidth: (root.filled ? 1 : root.weight) * root.size / 24
        fillColor: root.filled ? root.color : "transparent"
        capStyle: ShapePath.RoundCap
        joinStyle: ShapePath.RoundJoin
        PathSvg { path: (Glyphs.paths[root.name] ?? "") + (root.name === "batt" ? `M6 10.5h${1 + 7.5 * root.level}v3H6z` : "") }
    }
}
