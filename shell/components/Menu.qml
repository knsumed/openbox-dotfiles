import QtQuick
import qs.services

// Right-click menu inside an overlay. items: [{text, icon (glyph), app (desktop id), run}]
FocusScope {
    id: root

    property var items: []
    property bool up: false // opens upwards from its point
    property point at
    property bool shown: false
    signal closed()

    anchors.fill: parent
    visible: shown || card.opacity > 0
    z: 40

    function show(x, y, list, upwards) {
        items = list;
        up = !!upwards;
        at = Qt.point(x, y);
        shown = true;
        forceActiveFocus();
        rep.itemAt(0)?.forceActiveFocus();
    }
    function hide() {
        if (!shown)
            return;
        shown = false;
        closed();
    }
    function step(d) {
        for (let i = 0; i < rep.count; i++)
            if (rep.itemAt(i).activeFocus)
                return rep.itemAt((i + d + rep.count) % rep.count).forceActiveFocus();
    }

    Keys.onEscapePressed: hide()
    Keys.onDownPressed: step(1)
    Keys.onUpPressed: step(-1)
    Keys.onTabPressed: hide()

    MouseArea { anchors.fill: parent; enabled: root.shown; acceptedButtons: Qt.AllButtons; onPressed: root.hide() }

    Shadow { target: card; offset.y: 12; blur: 30; color: "#60000000" }
    Rectangle {
        id: card
        x: Math.max(8, Math.min(root.at.x, root.width - width - 8))
        y: root.up ? root.at.y - height : Math.min(root.at.y, root.height - height - 12)
        width: 210
        height: col.height + 16
        radius: 20
        color: Theme.card
        transformOrigin: root.up ? Item.Bottom : Item.TopLeft
        opacity: root.shown ? 1 : 0
        scale: root.shown ? 1 : .8
        Behavior on opacity { NumberAnimation { duration: 180 } }
        Behavior on scale { NumberAnimation { duration: root.shown ? 500 : 200; easing.type: Easing.BezierSpline; easing.bezierCurve: root.shown ? Theme.spring : Theme.ease } }
        Accessible.role: Accessible.PopupMenu

        Column {
            id: col
            x: 8
            y: 8
            width: parent.width - 16
            Repeater {
                id: rep
                model: root.items
                Press {
                    id: it
                    required property var modelData
                    width: col.width
                    height: 38
                    radius: 14
                    ring: false
                    role: Accessible.MenuItem
                    label: modelData.text
                    onClicked: {
                        root.hide();
                        modelData.run();
                    }
                    Rectangle { anchors.fill: parent; radius: 14; color: Theme.inset; visible: it.hovered || it.activeFocus }
                    AppIcon { visible: !!it.modelData.app; x: 9; anchors.verticalCenter: parent.verticalCenter; size: 26; icon: Apps.entry(it.modelData.app ?? "")?.icon ?? ""; name: it.label }
                    Icon { visible: !it.modelData.app; x: 14; anchors.verticalCenter: parent.verticalCenter; size: 17; color: Theme.acc; name: it.modelData.icon ?? "" }
                    Label { x: 43; width: parent.width - 53; height: parent.height; text: it.label }
                }
            }
        }
    }

    // The same entries for the dock and the launcher.
    function appItems(id, screen) {
        const r = Apps.running(id), l = [{ text: r ? "Show" : "Open", app: id, run: () => Apps.activate(id, screen) }];
        if (Apps.entry(id))
            l.push({ text: Apps.pinned(id) ? "Unpin from dock" : "Pin to dock", icon: "pin", run: () => Apps.togglePin(id) });
        if (r)
            l.push({ text: "Close", icon: "x", run: () => Apps.closeAll(id) });
        return l;
    }
}
