import QtQuick
import Quickshell
import qs.components
import qs.services

PanelWindow {
    id: win

    readonly property int pad: 24
    // Never over the quick panel, nor over a dock wide enough to reach the corner.
    readonly property bool besideQuick: Ui.current === "quick" && Ui.screen === screen && (Ui.bottom || (screen?.height ?? 0) < 900)
    readonly property var dockHole: Ui.holes[screen?.name ?? ""]?.dock
    readonly property bool overDock: besideQuick || (dockHole ? dockHole.x + dockHole.width > (screen?.width ?? 0) - 384 : false)

    screen: Ui.primary
    visible: Notifs.popups.length > 0
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    anchors { right: true; bottom: true }
    margins { right: besideQuick ? 508 - pad : 0; bottom: (overDock ? Ui.areaBottom : Ui.barInset) - pad }
    implicitWidth: 360 + 12 + pad
    implicitHeight: 420
    mask: Region { x: 0; y: Math.max(0, win.height - list.height - win.pad * 2); width: win.width; height: list.height + win.pad * 2 }

    Column {
        id: list
        x: win.pad
        anchors { bottom: parent.bottom; bottomMargin: win.pad }
        spacing: 10
        Repeater {
            model: ScriptModel { values: Notifs.popups; objectProp: "key" }
            Item {
                id: toast
                required property var modelData
                readonly property var acts: modelData.notif ? modelData.notif.actions.filter(a => a.identifier !== "default" && a.text) : []
                width: 360
                height: Math.max(88, col.height + 32)
                Accessible.role: Accessible.AlertMessage
                Accessible.name: modelData.title + ". " + modelData.body

                property real enter: 0
                NumberAnimation on enter { from: 0; to: 1; duration: 650; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring }
                opacity: Math.min(1, enter * 2)
                transform: Translate { x: 120 * (1 - toast.enter) }

                Timer { running: toast.modelData.timeout > 0 && !area.containsMouse; interval: Math.max(1, toast.modelData.timeout); onTriggered: Notifs.drop(toast.modelData.key, false) }

                Shadow { target: card; offset.y: 8; blur: 24; color: "#50000000" }
                Rectangle { id: card; anchors.fill: parent; radius: 28; color: Theme.card }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        const d = toast.modelData.notif?.actions.find(a => a.identifier === "default");
                        if (d)
                            d.invoke();
                        Notifs.drop(toast.modelData.key, true);
                    }
                }

                Item {
                    id: pic
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: 56
                    height: 56
                    readonly property bool photo: !!toast.modelData.image
                    readonly property bool themed: !photo && Apps.icon(toast.modelData.icon ?? "") !== ""
                    Thumb { visible: pic.photo; anchors { fill: parent; margins: 3 } radius: 14; source: pic.photo ? toast.modelData.image : "" }
                    AppIcon { visible: pic.themed; size: 56; icon: pic.themed ? toast.modelData.icon : ""; name: toast.modelData.title }
                    Badge { visible: !pic.photo && !pic.themed; anchors.centerIn: parent; width: 46; height: 46; icon: toast.modelData.glyph }
                }
                Column {
                    id: col
                    x: 80
                    anchors.verticalCenter: parent.verticalCenter
                    width: 360 - 80 - 62
                    Label { width: parent.width; text: toast.modelData.title; font.weight: Font.DemiBold }
                    Label { width: parent.width; visible: text !== ""; text: toast.modelData.body; color: Theme.muted; font.pixelSize: 14; wrapMode: Text.Wrap; maximumLineCount: 3 }
                    Row {
                        visible: toast.acts.length > 0
                        topPadding: 8
                        spacing: 6
                        Repeater {
                            model: toast.acts.slice(0, 2)
                            Bt { required property var modelData; quiet: true; implicitHeight: 32; width: Math.min(implicitWidth, 106); text: modelData.text; onClicked: { modelData.invoke(); Notifs.drop(toast.modelData.key, true); } }
                        }
                    }
                }
                RoundBt { anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter } icon: "x"; label: "Dismiss"; onClicked: Notifs.drop(toast.modelData.key, true) }
            }
        }
    }
}
