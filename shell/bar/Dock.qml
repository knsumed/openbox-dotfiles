import QtQuick
import Quickshell
import qs.components
import qs.services

PanelWindow {
    id: dock

    readonly property bool shown: Daemon.config.dock
    readonly property bool hiding: !shown || (Ui.current === "wallpapers" && Ui.screen === screen)
    readonly property int count: Apps.dock.length + 1
    // Shrinks rather than leave the screen.
    readonly property real k: Math.min(1, ((screen?.width ?? 1920) - 60) / (count * 51 + 26))
    readonly property int cell: Math.floor(48 * k)

    anchors { left: true; right: true; bottom: true }
    // A bottom bar's zone lifts this window by 56; it comes back down 12 to leave room for the shadow.
    margins.bottom: Ui.bottom ? -12 : 0
    implicitHeight: 162
    exclusiveZone: Ui.barInset + 72
    visible: shown || slide.y < 90
    color: "transparent"

    // Tooltips and lifted icons need the space above, but only while the pointer is on the dock.
    readonly property bool active: hover.hovered || strip.activeFocus
    mask: Region { item: dock.active ? tall : low }
    Item { id: low; x: strip.x - 14; width: strip.width + 28; y: strip.y - 12; height: dock.height - y }
    Item { id: tall; x: strip.x - 100; width: strip.width + 200; height: dock.height }

    function publish() {
        const w = strip.width, sw = screen?.width ?? 0, sh = screen?.height ?? 0;
        Ui.setHole(screen?.name ?? "", "dock", shown ? Qt.rect((sw - w) / 2, sh - Ui.barInset - 62, w, 62) : Qt.rect(0, 0, 0, 0));
    }
    onShownChanged: publish()
    onExclusiveZoneChanged: publish()

    FocusScope {
        id: strip
        width: row.width + 16
        height: 62
        x: Math.round((dock.width - width) / 2)
        y: dock.height - 74
        opacity: dock.hiding ? 0 : 1
        onWidthChanged: dock.publish()
        Behavior on opacity { NumberAnimation { duration: 220 } }
        transform: Translate {
            id: slide
            y: dock.hiding ? 90 : 0
            Behavior on y { NumberAnimation { duration: 450; easing.type: Easing.BezierSpline; easing.bezierCurve: dock.hiding ? Theme.ease : Theme.spring } }
        }
        HoverHandler { id: hover }

        Shadow { target: bg; offset.y: 4; blur: 16; color: "#44000000" }
        Rectangle { id: bg; anchors.fill: parent; radius: 24; color: Theme.bar }

        component Cell: Press {
            id: c
            property alias icon: holder.data
            property bool running: false
            width: dock.cell
            height: 62
            radius: 14
            readonly property bool lifted: hovered || activeFocus
            Item {
                id: holder
                width: 54 * dock.k
                height: width
                anchors.centerIn: parent
                anchors.verticalCenterOffset: c.lifted ? -9.5 : -2.5
                scale: c.pressed ? .95 : c.lifted ? 1.14 : 1
                Behavior on scale { NumberAnimation { duration: 450; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
                Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 450; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
            }
            Rectangle { visible: c.running; anchors.horizontalCenter: parent.horizontalCenter; y: 54; width: 5; height: 5; radius: 2.5; color: Theme.barText }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: c.lifted ? -38 : -32
                width: Math.min(tip.implicitWidth, 200) + 24
                height: 28
                radius: 14
                color: Theme.bar
                opacity: c.lifted ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 150 } }
                Behavior on y { NumberAnimation { duration: 400; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
                Label { id: tip; anchors.centerIn: parent; width: Math.min(implicitWidth, 200); text: c.tipText; color: Theme.barText; font.pixelSize: 13 }
            }
            property string tipText: label
        }

        Row {
            id: row
            x: 8
            spacing: 3
            Repeater {
                model: ScriptModel { values: Apps.dock; objectProp: "id" }
                Cell {
                    id: app
                    required property var modelData
                    running: Apps.running(modelData.id)
                    tipText: Apps.name(modelData.id)
                    label: tipText + (running ? ", running" : "")
                    icon: AppIcon { anchors.fill: parent; size: 54; icon: Apps.entry(app.modelData.id)?.icon ?? app.modelData.id.toLowerCase(); name: app.tipText }
                    onClicked: Apps.activate(modelData.id, dock.screen)
                    onMenu: dockMenu.show(modelData.id, strip.x + row.x + x + width / 2)
                    NumberAnimation on opacity { from: 0; to: 1; duration: 200 }
                }
            }
            Item { width: 9; height: 62; Rectangle { x: 4; y: 16; width: 1; height: 30; color: Theme.barText; opacity: .3 } }
            Cell {
                label: "All applications"
                icon: Icon { anchors.centerIn: parent; name: "grid"; size: 24; weight: 3.4; color: Theme.barAcc }
                onClicked: Ui.toggle("launcher", dock.screen)
            }
        }
    }

    // The menu needs the whole screen to notice clicks outside it.
    Overlay {
        id: dockMenu
        property string appId
        property real atX
        function show(id, x) {
            appId = id;
            atX = x;
            Ui.open("dock:" + dock.screen.name, dock.screen);
        }
        name: "dock:" + (dock.screen?.name ?? "")
        content: Component {
            Menu {
                onClosed: if (Ui.current === dockMenu.name) Ui.close()
                Component.onCompleted: show(dockMenu.atX - 105, dock.screen.height - Ui.barInset - 72, appItems(dockMenu.appId, dock.screen), true)
            }
        }
    }
}
