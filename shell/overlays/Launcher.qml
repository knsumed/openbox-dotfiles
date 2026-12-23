import QtQuick
import qs.components
import qs.services

Overlay {
    id: win
    name: "launcher"
    overBar: false
    content: Component {
        FocusScope {
            id: root
            focus: true
            property int sel: 0
            property var found: Apps.search(query.text)
            onFoundChanged: sel = 0
            function move(d) {
                sel = Math.max(0, Math.min(found.length - 1, sel + d));
                grid.positionViewAtIndex(sel, GridView.Contain);
            }
            function menuFor(i, x, y) {
                if (found[i])
                    menu.show(x, y, menu.appItems(found[i].id, win.screen));
            }

            Shadow { target: card; offset.y: 18; blur: 44; color: "#66000000" }
            Rectangle {
                id: card
                x: 12
                y: Ui.bottom ? parent.height - 56 - height : 56
                width: 500
                height: 466
                radius: 40
                color: Theme.card
                opacity: win.fade
                scale: .8 + .2 * win.grow
                transformOrigin: Ui.bottom ? Item.BottomLeft : Item.TopLeft
                Accessible.role: Accessible.Dialog
                Accessible.name: "Applications"
                MouseArea { anchors.fill: parent }

                Rectangle {
                    x: 20
                    y: 20
                    width: 460
                    height: 48
                    radius: 24
                    color: Theme.inset
                    border { width: query.activeFocus ? 2 : 0; color: Theme.acc }
                    Icon { x: 18; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 17; color: Theme.muted }
                    Label { visible: query.text === ""; x: 47; height: parent.height; text: "Search applications"; color: Theme.muted; font.pixelSize: 16 }
                    TextInput {
                        id: query
                        focus: true
                        x: 47
                        width: parent.width - 65
                        height: parent.height
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        color: Theme.text
                        selectionColor: Theme.acc
                        selectedTextColor: Theme.accText
                        font { family: Theme.font; pixelSize: 16 }
                        Accessible.role: Accessible.EditableText
                        Accessible.name: "Search applications"
                        Keys.onPressed: e => {
                            const d = { [Qt.Key_Right]: 1, [Qt.Key_Left]: -1, [Qt.Key_Down]: 4, [Qt.Key_Up]: -4 }[e.key];
                            if (d)
                                root.move(d);
                            else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && root.found[root.sel])
                                Apps.launch(root.found[root.sel].id, win.screen);
                            else if (e.key === Qt.Key_Menu || (e.key === Qt.Key_F10 && e.modifiers & Qt.ShiftModifier)) {
                                const c = grid.itemAtIndex(root.sel)?.mapToItem(root, 57, 54);
                                if (c)
                                    root.menuFor(root.sel, c.x, c.y);
                            } else
                                return;
                            e.accepted = true;
                        }
                    }
                }

                GridView {
                    id: grid
                    x: 20
                    y: 82
                    width: 464
                    height: 332
                    clip: true
                    cellWidth: 116
                    cellHeight: 112
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.found
                    delegate: Press {
                        id: cell
                        required property var modelData
                        required property int index
                        readonly property bool on: index === root.sel
                        width: 112
                        height: 108
                        radius: 26
                        activeFocusOnTab: false
                        label: modelData.name
                        onHoveredChanged: if (hovered) root.sel = index
                        onClicked: Apps.launch(modelData.id, win.screen)
                        onMenu: {
                            const p = mapToItem(root, width / 2, height / 2);
                            root.menuFor(index, p.x, p.y);
                        }
                        Rectangle { anchors.fill: parent; radius: 26; color: Theme.inset; opacity: cell.on ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 200 } } }
                        AppIcon {
                            x: 23
                            y: 7
                            size: 66
                            icon: cell.modelData.icon
                            name: cell.modelData.name
                            scale: cell.on ? 1.12 : 1
                            Behavior on scale { NumberAnimation { duration: 500; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
                        }
                        Label { x: 4; y: 78; width: 104; height: 20; horizontalAlignment: Text.AlignHCenter; text: cell.modelData.name; font.pixelSize: 14 }
                    }
                }
                Label { visible: root.found.length === 0; x: 20; y: 142; width: 460; horizontalAlignment: Text.AlignHCenter; text: "No application matches"; color: Theme.muted; font.pixelSize: 13 }
                Label { x: 20; y: 427; width: 460; horizontalAlignment: Text.AlignHCenter; text: "Arrows to move · Enter to open · Esc to close"; color: Theme.muted; font.pixelSize: 13 }
            }
            Menu { id: menu; onClosed: query.forceActiveFocus() }
        }
    }
}
