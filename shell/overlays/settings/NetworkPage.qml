import QtQuick
import Quickshell.Bluetooth
import Quickshell.Networking
import qs.components
import qs.services

Column {
    id: root
    property var asking: null // network whose password is being typed
    property var failed: ({}) // name: message
    spacing: 6

    // Search only while the page is open.
    Component.onCompleted: search(true)
    Component.onDestruction: search(false)
    function search(on) {
        if (Sys.wifi)
            Sys.wifi.scannerEnabled = on;
        if (Sys.btOn && Sys.bt.discovering !== on)
            Sys.bt.discovering = on;
    }
    Connections { target: Sys; function onWifiOnChanged() { root.search(true); } function onBtOnChanged() { root.search(true); } }

    function fail(name, message) { failed = Object.assign({}, failed, { [name]: message }); }
    function join(net) {
        const s = net.security;
        fail(net.name, "");
        if (net.known || s === WifiSecurityType.Open || s === WifiSecurityType.Owe)
            net.connect();
        else if (s === WifiSecurityType.WpaPsk || s === WifiSecurityType.Wpa2Psk || s === WifiSecurityType.Sae)
            asking = net;
        else
            fail(net.name, "This network needs a profile. Create it with nmtui or nm-connection-editor.");
    }

    SettingRow { visible: !Sys.hasWifi && !Sys.hasBt; icon: "wifi"; title: "No Wi-Fi or Bluetooth adapter found" }

    SettingRow {
        visible: Sys.hasWifi
        icon: "wifi"
        title: "Wi-Fi"
        sub: !Sys.wifiOn ? "Off" : Sys.network ? "Connected to " + Sys.network.name : "Not connected"
        Switch { label: "Wi-Fi"; on: Sys.wifiOn; onClicked: Sys.setWifi(!on) }
    }
    Repeater {
        model: Sys.wifiOn ? Sys.wifi.networks.values.filter(n => n.name).sort((a, b) => b.connected - a.connected || b.known - a.known || a.name.localeCompare(b.name)) : []
        SettingRow {
            id: net
            required property var modelData
            readonly property bool busy: modelData.stateChanging
            indent: 36
            title: modelData.name
            sub: root.failed[modelData.name] || (modelData.connected ? "Connected" : busy ? "Connecting" : modelData.known ? "Saved" : `Signal ${Math.round(modelData.signalStrength * 100)}%`)
            subColor: root.failed[modelData.name] ? Theme.hot : Theme.muted
            Connections {
                target: net.modelData
                ignoreUnknownSignals: true
                function onConnectionFailed(reason) {
                    root.fail(net.modelData.name, reason === ConnectionFailReason.NoSecrets ? "Wrong password" : "Could not connect");
                    if (reason === ConnectionFailReason.NoSecrets)
                        root.asking = net.modelData;
                }
            }
            Field {
                id: pass
                visible: root.asking === net.modelData
                width: 210
                secret: true
                hint: "Password"
                label: "Password for " + net.title
                onVisibleChanged: if (visible) take()
                onAccepted: go.clicked()
                onCancelled: root.asking = null
            }
            Bt {
                id: go
                visible: pass.visible
                text: "Join"
                enabled: pass.text.length >= 8
                onClicked: {
                    if (!enabled)
                        return;
                    root.asking = null;
                    net.modelData.connectWithPsk(pass.text);
                    pass.text = "";
                }
            }
            Bt { visible: !pass.visible; quiet: true; enabled: !net.busy; text: net.modelData.connected ? "Disconnect" : "Connect"; onClicked: net.modelData.connected ? net.modelData.disconnect() : root.join(net.modelData) }
        }
    }

    Item { visible: Sys.hasWifi && Sys.hasBt; width: 1; height: 14 }
    SettingRow {
        visible: Sys.hasBt
        icon: "bt"
        title: "Bluetooth"
        sub: Sys.btOn ? "On" : "Off"
        Switch { label: "Bluetooth"; on: Sys.btOn; onClicked: Sys.bt.enabled = !on }
    }
    Repeater {
        model: Sys.btOn ? Sys.bt.devices.values.filter(d => d.paired || d.deviceName).sort((a, b) => b.connected - a.connected || b.paired - a.paired || a.name.localeCompare(b.name)) : []
        SettingRow {
            id: dev
            required property var modelData
            readonly property bool busy: modelData.pairing || modelData.state === BluetoothDeviceState.Connecting || modelData.state === BluetoothDeviceState.Disconnecting
            indent: 36
            title: modelData.name
            sub: busy ? "Please wait" : modelData.connected ? "Connected" + (modelData.batteryAvailable ? `, battery ${Math.round(modelData.battery * 100)}%` : "") : modelData.paired ? "Paired" : "Available"
            Bt {
                quiet: true
                enabled: !dev.busy
                text: dev.modelData.connected ? "Disconnect" : dev.modelData.paired ? "Connect" : "Pair"
                onClicked: {
                    const d = dev.modelData;
                    if (d.connected)
                        d.disconnect();
                    else if (d.paired)
                        d.connect();
                    else {
                        d.trusted = true; // lets it reconnect by itself later
                        d.pair();
                    }
                }
            }
        }
    }
}
