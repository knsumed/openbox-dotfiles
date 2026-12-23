import QtQuick
import qs.services

// Previous / next through a list too long for buttons. options: [{value, text}]
Row {
    id: root
    property var options: []
    property var value
    property string label
    signal picked(var value)
    readonly property int at: options.findIndex(o => o.value === value)
    function step(d) {
        const o = options[at + d];
        if (o)
            picked(o.value);
    }
    spacing: 6
    RoundBt { width: 36; height: 36; rotation: 90; fill: Theme.card; icon: "chev"; label: "Previous " + root.label; enabled: root.at > 0; opacity: enabled ? 1 : .4; onClicked: root.step(-1) }
    Label { width: 130; height: 36; horizontalAlignment: Text.AlignHCenter; text: root.options[root.at]?.text ?? ""; font.pixelSize: 14 }
    RoundBt { width: 36; height: 36; rotation: -90; fill: Theme.card; icon: "chev"; label: "Next " + root.label; enabled: root.at < root.options.length - 1; opacity: enabled ? 1 : .4; onClicked: root.step(1) }
}
