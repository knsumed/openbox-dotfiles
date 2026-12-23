import QtQuick
import QtQuick.Shapes

// Scalloped disc
Shape {
    id: s
    property color color
    property int bumps: 12
    property real depth: 0.055
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        strokeWidth: -1
        fillColor: s.color
        PathPolyline {
            path: {
                const pts = [], r = s.width / 2, n = 360;
                for (let i = 0; i <= n; i++) {
                    const a = i / n * 2 * Math.PI, k = r * (1 - s.depth + s.depth * Math.cos(s.bumps * a));
                    pts.push(Qt.point(r + k * Math.cos(a), r + k * Math.sin(a)));
                }
                return pts;
            }
        }
    }
}
