import QtQuick
import Quickshell
import qs.components
import qs.services

// A movable card on the desktop, under the windows.
PanelWindow {
    id: win

    property string name
    property bool wanted: true
    property real w
    property real h
    property point home // default place
    default property alias content: body.data
    readonly property int pad: 26 // room for the shadow and the bounce

    readonly property bool shown: wanted && (Daemon.config.widgets[name] ?? true)
    readonly property real sw: screen?.width ?? 1920
    readonly property real sh: screen?.height ?? 1080
    readonly property var saved: Daemon.config.positions[name]
    property var drag: null // place while it is being moved
    readonly property point place: {
        const p = drag ?? (saved ? Qt.point(saved[0], saved[1]) : home);
        return Qt.point(Math.max(12, Math.min(sw - 12 - w, p.x)), Math.max(Ui.areaTop, Math.min(sh - Ui.areaBottom - h, p.y)));
    }

    screen: Ui.primary
    visible: shown || body.opacity > 0
    aboveWindows: false
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    anchors { left: true; top: true }
    margins { left: Math.round(place.x) - pad; top: Math.round(place.y) - pad }
    implicitWidth: w + pad * 2
    implicitHeight: h + pad * 2

    MouseArea {
        x: win.pad
        y: win.pad
        width: win.w
        height: win.h
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property point grab
        property point from
        onPressed: e => {
            grab = mapToGlobal(e.x, e.y);
            from = win.place;
        }
        onPositionChanged: e => {
            const g = mapToGlobal(e.x, e.y), dx = g.x - grab.x, dy = g.y - grab.y;
            if (win.drag || Math.hypot(dx, dy) > 3)
                win.drag = Qt.point(from.x + dx, from.y + dy);
        }
        onReleased: {
            if (win.drag)
                Daemon.set("positions." + win.name, [Math.round(win.place.x), Math.round(win.place.y)]);
            win.drag = null;
        }
        onCanceled: win.drag = null
    }

    Item {
        id: body
        x: win.pad
        y: win.pad
        width: win.w
        height: win.h
        opacity: win.shown ? 1 : 0
        scale: !win.shown ? .8 : win.drag ? 1.02 : 1
        Behavior on opacity { NumberAnimation { duration: 300 } }
        Behavior on scale { NumberAnimation { duration: 400; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
    }
}
