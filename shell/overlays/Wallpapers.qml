import QtQuick
import QtQuick.Controls.Fusion
import QtQuick.Dialogs
import Quickshell
import qs.components
import qs.services

// Carousel; the centre tile is the one Enter applies.
Scope {
    id: scope

    function add() {
        Ui.close(); // the file window would open under the overlay
        host.visible = true;
        opening.start();
    }
    Timer { id: opening; interval: 200; onTriggered: dialog.open() } // centred on the host window, so that must be placed first
    property var before: null // the list when a picture was added: the new one is applied
    Connections {
        target: Daemon
        function onWallpapersChanged() {
            const added = scope.before && Daemon.wallpapers.find(w => !scope.before.includes(w));
            scope.before = null;
            if (added)
                Daemon.set("wallpaper", added);
        }
    }

    // Without a desktop portal, Qt can only draw its file dialog inside an existing window.
    FloatingWindow {
        id: host
        title: "Add a wallpaper"
        visible: false
        color: Theme.card
        implicitWidth: 600
        implicitHeight: 444
        onClosed: if (dialog.visible) dialog.reject()
        Shortcut { sequence: "Escape"; onActivated: dialog.reject() }
        Item {
            FileDialog {
                id: dialog
                // Since Qt 6.10 it would open in a second window.
                Component.onCompleted: if ("popupType" in dialog) dialog.popupType = Popup.Item
                options: FileDialog.DontUseNativeDialog
                currentFolder: Daemon.fileUrl(Quickshell.env("HOME"))
                nameFilters: ["Images (*.jpg *.jpeg *.png *.webp)"]
                onAccepted: {
                    scope.before = Daemon.wallpapers;
                    Daemon.send({ cmd: "add_wallpaper", path: decodeURIComponent(String(selectedFile).replace(/^file:\/\//, "")) });
                }
                onVisibleChanged: if (!visible) Qt.callLater(() => host.visible = false)
            }
        }
    }

    Overlay {
        id: win
        name: "wallpapers"
        content: Component {
            FocusScope {
                id: root
                focus: true
                readonly property var items: Daemon.wallpapers
                readonly property int n: items.length
                property int pick: Math.max(0, items.indexOf(Daemon.config.wallpaper))
                readonly property real k: Math.min(1, width / 1500)

                function step(d) { if (n) pick = (pick + d + n) % n; }
                function apply(i) {
                    pick = i;
                    if (items[i] !== Daemon.config.wallpaper)
                        Daemon.set("wallpaper", items[i]);
                }
                Keys.onPressed: e => {
                    if (e.key === Qt.Key_Right || e.key === Qt.Key_Down) step(1);
                    else if (e.key === Qt.Key_Left || e.key === Qt.Key_Up) step(-1);
                    else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && n) apply(pick);
                    else if (e.key === Qt.Key_A) scope.add();
                    else return;
                    e.accepted = true;
                }

                Rectangle { anchors.fill: parent; color: Theme.dark ? Theme.inset : "#100d20"; opacity: .64 * win.fade }
                MouseArea {
                    id: swipe
                    anchors.fill: parent
                    property real sx
                    property bool moved
                    property real wheel: 0
                    onPressed: e => { sx = e.x; moved = false; }
                    onPositionChanged: e => {
                        if (Math.abs(e.x - sx) > 50) {
                            root.step(e.x < sx ? 1 : -1);
                            sx = e.x;
                            moved = true;
                        }
                    }
                    onReleased: if (!moved) Ui.close()
                    onWheel: e => {
                        wheel += e.angleDelta.y || e.angleDelta.x;
                        if (Math.abs(wheel) >= 120) {
                            root.step(wheel < 0 ? 1 : -1);
                            wheel = 0;
                        }
                    }
                }

                Item {
                    id: stage
                    x: root.width / 2
                    y: root.height * 395 / 1080
                    scale: root.k
                    opacity: win.fade
                    Repeater {
                        model: root.items
                        Item {
                            id: tile
                            required property string modelData
                            required property int index
                            readonly property int d: {
                                const x = ((index - root.pick) % root.n + root.n) % root.n;
                                return x >= root.n / 2 ? x - root.n : x;
                            }
                            readonly property int a: Math.abs(d)
                            readonly property real tall: a ? [0, 276, 252, 228, 204][a] ?? Math.max(120, 204 - (a - 4) * 12) : 340
                            visible: a < 8
                            z: 50 - a
                            height: tall
                            width: a ? tall * 16 / 9 : 560
                            x: a === 0 ? -280 : d < 0 ? -576 - 104 * (a - 1) : 576 + 104 * (a - 1) - tall * 16 / 9
                            y: -tall / 2
                            Behavior on height { NumberAnimation { duration: 500; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.ease } }
                            Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.ease } }
                            Behavior on x { NumberAnimation { duration: 500; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.ease } }
                            Behavior on y { NumberAnimation { duration: 500; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.ease } }

                            Shadow { visible: tile.a === 0; target: ringBox; offset.y: 20; blur: 50; color: "#50000000" }
                            Rectangle { id: ringBox; visible: tile.a === 0; anchors { fill: parent; margins: -3 } radius: 25; color: Theme.acc }
                            Thumb {
                                anchors.fill: parent
                                source: tile.visible ? Daemon.fileUrl(tile.modelData) : ""
                                radius: tile.a === 0 ? 22 : 4
                            }
                            Press {
                                anchors.fill: parent
                                ring: false
                                activeFocusOnTab: false
                                label: "Apply " + tile.modelData.split("/").pop()
                                onClicked: root.apply(tile.index)
                                Rectangle { anchors.fill: parent; color: "white"; radius: 4; opacity: parent.hovered && tile.a ? .1 : 0 }
                            }
                        }
                    }
                }
                Label { visible: root.n === 0; anchors.horizontalCenter: parent.horizontalCenter; y: stage.y; text: "No wallpapers found"; color: "#f4f2ec"; font.pixelSize: 18 }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: stage.y + 215 * root.k + 10
                    opacity: win.fade
                    component Hint: Label { color: "#f4f2ec"; font.pixelSize: 16; style: Text.Raised; styleColor: "#80000000" }
                    component HintBt: Press { id: hb; width: ht.implicitWidth; height: ht.implicitHeight; radius: 6; Hint { id: ht; text: hb.label; font.underline: hb.hovered } }
                    Hint { text: "Click to apply · scroll or arrows to browse · " }
                    HintBt { label: "A add your own"; onClicked: scope.add() }
                    Hint { text: " · " }
                    HintBt { label: "Esc to close"; onClicked: Ui.close() }
                }
            }
        }
    }
}
