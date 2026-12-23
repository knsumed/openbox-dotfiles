import QtQuick
import qs.components
import qs.services

Column {
    id: root
    property real phase: 0
    spacing: 6

    component Level: Rectangle {
        id: level
        property string icon
        property string title
        property alias wave: w
        width: parent?.width ?? 0
        height: 54
        radius: 18
        color: Theme.inset
        Icon { x: 20; anchors.verticalCenter: parent.verticalCenter; name: level.icon; size: 20; color: Theme.acc }
        Label { x: 56; width: 124; height: parent.height; text: level.title }
        Wave { id: w; x: 192; width: parent.width - x - 80; anchors.verticalCenter: parent.verticalCenter; label: level.title; phase: root.phase }
        Label { x: parent.width - 64; width: 44; height: parent.height; horizontalAlignment: Text.AlignRight; text: Math.round(w.value * 100) + "%" }
    }

    Heading { first: true; text: "Sound" }
    SettingRow { visible: !Sys.hasSink && !Sys.hasSource; icon: "mute"; title: "No sound device"; sub: "PipeWire is not running or has no output" }
    Level { visible: Sys.hasSink; icon: Sys.muted ? "mute" : "vol"; title: "Output volume"; wave { value: Sys.volume; onMoved: v => Sys.setVolume(v) } }
    Level { visible: Sys.hasSource; icon: "mic"; title: "Microphone"; wave { value: Sys.hasSource ? Math.min(1, Sys.source.audio.volume) : 0; onMoved: v => Sys.source.audio.volume = v } }
    SettingRow { visible: Sys.hasSink; title: "Mute output"; Switch { label: "Mute output"; on: Sys.muted; onClicked: Sys.sink.audio.muted = !on } }
    SettingRow {
        visible: Sys.sinks.length > 1
        title: "Output device"
        Segmented {
            label: "Output device"
            maxWidth: 480
            value: Sys.sink?.id ?? -1
            options: Sys.sinks.map(n => ({ value: n.id, text: Sys.sinkName(n) }))
            onPicked: v => Sys.choose(v)
        }
    }
    Heading { visible: Daemon.brightness.length > 0; text: "Brightness" }
    Repeater {
        model: Daemon.brightness.length // stable while a slider is dragged
        Level {
            required property int index
            readonly property var item: Daemon.brightness[index]
            icon: "sun"
            title: item?.name ?? ""
            wave { from: .05; value: (item?.value ?? 0) / 100; onMoved: v => Daemon.setBrightness(item.id, Math.round(v * 100)) }
        }
    }
}
