import QtQuick
import QtQuick.Shapes

// Scalloped disc.
Shape {
    id: root

    property color color
    property real radius: width / 2 - amplitude
    property real amplitude: width * .034
    property int lobes: 12

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        fillColor: root.color
        strokeColor: "transparent"
        strokeWidth: -1
        PathPolyline {
            path: {
                const p = [], c = root.width / 2;
                for (let i = 0; i <= 180; i++) {
                    const a = i / 90 * Math.PI, r = root.radius + root.amplitude * Math.cos(root.lobes * a);
                    p.push(Qt.point(c + r * Math.sin(a), c - r * Math.cos(a)));
                }
                return p;
            }
        }
    }
}
