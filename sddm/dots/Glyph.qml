import QtQuick
import QtQuick.Shapes

// 24x24 line icon
Shape {
    id: g
    property color color
    property alias path: svg.path
    width: 24
    height: 24
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        strokeColor: g.color
        strokeWidth: 2
        fillColor: "transparent"
        capStyle: ShapePath.RoundCap
        joinStyle: ShapePath.RoundJoin
        PathSvg { id: svg }
    }
}
