import QtQuick
import Quickshell
import qs.services

// Full screen, focusable window for one entry of Ui.current. Its content exists only while it shows.
PanelWindow {
    id: win

    property string name
    property bool open: Ui.current === name
    property bool overBar: true // false: bar and dock stay clickable
    property Component content
    signal dismissed()
    onDismissed: Ui.close()

    // Animation values for the content.
    property real fade: open ? 1 : 0
    property real grow: open ? 1 : 0
    Behavior on fade { NumberAnimation { duration: 200 } }
    Behavior on grow { NumberAnimation { duration: win.open ? 600 : 260; easing.type: Easing.BezierSpline; easing.bezierCurve: win.open ? Theme.spring : Theme.ease } }

    screen: Ui.screen
    visible: open || fade > 0
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    focusable: true
    color: "transparent"
    // Openbox maps panels inside the work area, under the bar. A second request is accepted, unless
    // the window seems to grow from y = 0 (Quickshell always asks for 0,0,0,0 first): so end at -1.
    margins.top: placed ? -1 : -2
    property bool placed: false
    onVisibleChanged: placed = false
    Timer { interval: 16; running: win.visible && !win.placed; onTriggered: win.placed = true }

    readonly property var hole: overBar ? undefined : Ui.holes[screen?.name ?? ""]
    mask: Region {
        width: win.width
        height: win.height
        Region { intersection: Intersection.Subtract; radius: 18; x: win.hole?.left?.x ?? 0; y: win.hole?.left?.y ?? 0; width: win.hole?.left?.width ?? 0; height: win.hole?.left?.height ?? 0 }
        Region { intersection: Intersection.Subtract; radius: 18; x: win.hole?.right?.x ?? 0; y: win.hole?.right?.y ?? 0; width: win.hole?.right?.width ?? 0; height: win.hole?.right?.height ?? 0 }
        Region { intersection: Intersection.Subtract; radius: 24; x: win.hole?.dock?.x ?? 0; y: win.hole?.dock?.y ?? 0; width: win.hole?.dock?.width ?? 0; height: win.hole?.dock?.height ?? 0 }
    }

    MouseArea { anchors.fill: parent; enabled: win.open; acceptedButtons: Qt.AllButtons; onPressed: win.dismissed() }

    FocusScope {
        id: scope
        anchors { fill: parent; topMargin: 1 }
        focus: true
        Keys.onEscapePressed: win.dismissed()
        Loader {
            anchors.fill: parent
            focus: true
            active: win.visible
            sourceComponent: win.content
        }
        // Openbox never focuses panels, and the window needs a moment to be mapped.
        Timer {
            property int tries: 0
            interval: 60
            repeat: true
            running: win.open && !scope.Window.active && tries < 8
            onTriggered: {
                tries++;
                Daemon.send({ cmd: "focus_shell" });
            }
        }
    }
    onOpenChanged: if (open) scope.forceActiveFocus()
}
