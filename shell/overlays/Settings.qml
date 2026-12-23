import QtQuick
import qs.components
import qs.overlays.settings
import qs.services

Overlay {
    id: win
    name: "settings"
    overBar: false
    content: Component {
        FocusScope {
            id: root
            focus: true
            property real phase: 0
            FrameAnimation { running: win.open && Ui.page === "Sound & brightness"; onTriggered: root.phase += frameTime * 1000 / 420 }

            readonly property var pages: [
                { name: "Screens", icon: "monitor", page: screens }, { name: "Themes", icon: "palette", page: themes },
                { name: "Sound & brightness", icon: "vol", page: sound }, { name: "Wi-Fi & Bluetooth", icon: "wifi", page: network },
                { name: "Keybinds", icon: "keys", page: keys }, { name: "Widgets & bar", icon: "widgets", page: widgets }]
            readonly property var current: pages.find(p => p.name === Ui.page) ?? pages[0]
            Component { id: screens; ScreensPage {} }
            Component { id: themes; ThemesPage {} }
            Component { id: sound; SoundPage { phase: root.phase } }
            Component { id: network; NetworkPage {} }
            Component { id: keys; KeysPage {} }
            Component { id: widgets; WidgetsPage {} }

            Shadow { target: card; offset.y: 24; blur: 70; color: "#77000000" }
            Rectangle {
                id: card
                readonly property real room: root.height - Ui.areaTop - Ui.areaBottom - 16
                width: Math.min(1060, root.width - 24)
                height: Math.min(740, room)
                x: Math.round((root.width - width) / 2)
                y: Math.round(Math.max(Ui.areaTop + 8, Math.min((root.height - height) / 2, Ui.areaTop + 8 + room - height)))
                radius: 40
                color: Theme.card
                opacity: win.fade
                scale: .92 + .08 * win.grow
                Accessible.role: Accessible.Dialog
                Accessible.name: "Settings"
                MouseArea { anchors.fill: parent; onPressed: root.forceActiveFocus() }

                Rectangle { // side column, square on its right side
                    width: 260
                    height: parent.height
                    radius: 40
                    topRightRadius: 0
                    bottomRightRadius: 0
                    color: Theme.inset
                    Column {
                        x: 16
                        y: 28
                        width: 228
                        spacing: 4
                        Label { x: 14; height: 46; verticalAlignment: Text.AlignTop; text: "Settings"; font { pixelSize: 24; weight: Font.DemiBold } }
                        Repeater {
                            model: root.pages
                            Press {
                                id: tab
                                required property var modelData
                                readonly property bool on: modelData.name === root.current.name
                                role: Accessible.PageTab
                                Accessible.checked: on
                                label: modelData.name
                                width: 228
                                height: 48
                                onClicked: Ui.page = modelData.name
                                Rectangle { anchors.fill: parent; radius: 24; color: tab.on ? Theme.acc : tab.hovered ? Theme.card : Theme.inset; Behavior on color { ColorAnimation { duration: 200 } } }
                                Icon { x: 16; anchors.verticalCenter: parent.verticalCenter; name: tab.modelData.icon; size: 19; color: tab.on ? Theme.accText : Theme.acc }
                                Label { x: 49; width: 170; height: parent.height; text: tab.label; color: tab.on ? Theme.accText : Theme.text; font.weight: tab.on ? Font.Medium : Font.Normal }
                            }
                        }
                    }
                }

                Flickable {
                    id: view
                    x: 260
                    width: parent.width - 260
                    height: parent.height
                    clip: true
                    contentHeight: Math.max(height, page.y + (page.item?.implicitHeight ?? 0) + 32)
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentHeight > height
                    // Keep the focused control in sight.
                    readonly property Item focused: root.Window.activeFocusItem
                    onFocusedChanged: {
                        if (!focused || !page.item)
                            return;
                        for (let p = focused; p; p = p.parent)
                            if (p === page.item) {
                                const y = focused.mapToItem(contentItem, 0, 0).y;
                                if (y < contentY + 20)
                                    contentY = Math.max(0, y - 20);
                                else if (y + focused.height > contentY + height - 20)
                                    contentY = Math.min(contentHeight - height, y + focused.height - height + 20);
                                return;
                            }
                    }
                    Label { x: 36; y: 32; text: root.current.name; font { pixelSize: 22; weight: Font.DemiBold } }
                    Loader {
                        id: page
                        x: 36
                        y: 80
                        width: view.width - 72
                        sourceComponent: root.current.page
                        onLoaded: view.contentY = 0
                    }
                }
                Rectangle { // scroll position
                    visible: view.interactive
                    x: parent.width - 9
                    y: 40 + (view.height - 80) * view.visibleArea.yPosition
                    width: 5
                    height: (view.height - 80) * view.visibleArea.heightRatio
                    radius: 2.5
                    color: Theme.track
                }
                RoundBt { anchors { right: parent.right; rightMargin: 26 } y: 26; width: 38; height: 38; iconSize: 18; icon: "x"; label: "Close settings"; onClicked: Ui.close() }
            }
        }
    }
}
