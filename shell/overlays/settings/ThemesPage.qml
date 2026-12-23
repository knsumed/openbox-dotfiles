import QtQuick
import qs.components
import qs.services

Column {
    id: root
    Item {
        width: parent.width
        height: 144
        Thumb { width: 256; height: 144; radius: 24; source: Daemon.fileUrl(Daemon.config.wallpaper) }
        Column {
            x: 276
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x
            Label { width: parent.width; elide: Text.ElideMiddle; text: Daemon.config.wallpaper.split("/").pop().replace(/\.[^.]+$/, "") || "Wallpaper"; font { pixelSize: 17; weight: Font.Medium } }
            Label { height: 36; verticalAlignment: Text.AlignTop; topPadding: 2; text: "Current wallpaper"; color: Theme.muted; font.pixelSize: 13 }
            Bt { text: "Change wallpaper"; onClicked: Ui.open("wallpapers", Ui.screen) }
        }
    }
    Heading { text: "Appearance" }
    Segmented { label: "Appearance"; color: Theme.inset; value: Daemon.config.dark; options: [{ value: true, text: "Dark" }, { value: false, text: "Light" }]; onPicked: v => Daemon.set("dark", v) }
    Heading { text: "Colours" }
    Grid {
        columns: 3
        spacing: 12
        Repeater {
            model: Daemon.theme.palettes
            Press {
                id: pal
                required property var modelData
                readonly property bool on: modelData.id === Daemon.config.palette
                role: Accessible.RadioButton
                Accessible.checkable: true
                Accessible.checked: on
                label: modelData.name
                width: (root.width - 24) / 3
                height: 83
                radius: 22
                scale: pressed ? .96 : 1
                Behavior on scale { NumberAnimation { duration: 400; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
                onClicked: Daemon.set("palette", modelData.id)
                Rectangle { visible: pal.on; anchors { fill: parent; margins: -6 } radius: 28; color: "transparent"; border { width: 3; color: Theme.acc } }
                Rectangle { anchors.fill: parent; radius: 22; color: pal.hovered ? Theme.track : Theme.inset }
                Label { x: 16; y: 14; width: parent.width - 32; text: pal.label; font.pixelSize: 14 }
                Swatches { x: 16; y: 46; colors: pal.modelData.swatches }
            }
        }
    }
    component Swatches: Flow {
        id: dots
        property var colors
        spacing: 6
        Repeater { model: dots.colors; Rectangle { required property var modelData; width: 22; height: 22; radius: 11; color: modelData; border { width: 1; color: "#33808080" } } }
    }
}
