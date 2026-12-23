pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower

// Sound, network, Bluetooth and battery. `has…` is false when the hardware or service is missing.
Singleton {
    id: root

    // ---- sound
    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource
    readonly property bool hasSink: sink?.audio != null
    readonly property bool hasSource: source?.audio != null
    readonly property real volume: hasSink ? Math.min(1, sink.audio.volume) : 0
    readonly property bool muted: hasSink && sink.audio.muted
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio)
    function sinkName(n) { return n.description || n.nickname || n.name; }
    function setVolume(v) {
        if (!hasSink)
            return;
        sink.audio.volume = v;
        sink.audio.muted = false;
    }
    function choose(id) { Pipewire.preferredDefaultAudioSink = sinks.find(n => n.id === id); }
    PwObjectTracker { objects: [root.sink, root.source].filter(n => n) }

    // ---- network
    readonly property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property bool hasWifi: wifi !== null
    readonly property bool wifiOn: hasWifi && Networking.wifiEnabled
    readonly property var network: wifi?.networks.values.find(n => n.connected) ?? null
    function setWifi(on) { Networking.wifiEnabled = on; }

    // ---- Bluetooth
    readonly property BluetoothAdapter bt: Bluetooth.defaultAdapter
    readonly property bool hasBt: bt !== null
    readonly property bool btOn: hasBt && bt.enabled
    readonly property var btDevice: bt?.devices.values.find(d => d.connected) ?? null

    // ---- battery
    readonly property UPowerDevice battery: UPower.displayDevice
    readonly property bool hasBattery: battery !== null && battery.ready && battery.isPresent && battery.isLaptopBattery
    readonly property int batteryLevel: hasBattery ? Math.round(battery.percentage * 100) : 0
    readonly property string batteryTime: {
        if (!hasBattery)
            return "";
        const charging = !UPower.onBattery, s = charging ? battery.timeToFull : battery.timeToEmpty;
        if (s <= 0)
            return charging ? "Plugged in" : "On battery";
        const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60);
        return `${h ? h + " h " : ""}${m} min ${charging ? "until full" : "left"}`;
    }
}
