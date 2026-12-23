import QtQuick
import Quickshell
import qs.components
import qs.services

// Drawn on a 300 x 300 grid shown at 250.
Widget {
    id: win
    name: "clock"
    w: 250
    h: 250
    home: Qt.point(sw - 590, Ui.areaTop + (Ui.bottom ? 0 : 2) + 26)
    readonly property real k: 250 / 300

    SystemClock { id: sec; precision: SystemClock.Seconds; enabled: win.shown }
    // One short move per second instead of a constant animation, so the desktop can rest.
    property real tick: sec.seconds
    Behavior on tick { enabled: sec.seconds !== 0; NumberAnimation { duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }

    Repeater { // soft shadow
        model: 4
        Cookie { required property int index; y: 5; width: 250; height: 250; radius: 138 * win.k; amplitude: 10 * win.k; color: "black"; opacity: .035; rotation: win.tick * 4; scale: 1 + index * .02 }
    }
    Cookie { anchors.fill: parent; radius: 138 * win.k; amplitude: 10 * win.k; color: Theme.card; rotation: win.tick * 4 }

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        rotation: win.tick * 6
        Rectangle { x: (parent.width - width) / 2; y: 41 * win.k; width: 22 * win.k; height: width; radius: width / 2; color: Theme.copper; opacity: .75 }
    }
    component Big: Text {
        x: 0
        width: 250
        horizontalAlignment: Text.AlignHCenter
        font { family: Theme.font; pixelSize: 80 * win.k; weight: Font.DemiBold; features: { "tnum": 1 } }
        property real base
        y: base * win.k - baselineOffset
    }
    Big { base: 143; text: Time.hh; color: Theme.acc; Accessible.name: "Clock, " + Time.hm }
    Big { base: 214; text: Time.mm; color: Theme.text; Accessible.ignored: true }

    component Hand: Item {
        property real length
        property real thick
        anchors.fill: parent
        Rectangle {
            x: (parent.width - width) / 2
            y: 125 - parent.length * win.k - width / 2
            width: parent.thick * win.k
            height: parent.length * win.k + width
            radius: width / 2
            color: Theme.acc
        }
    }
    Hand { length: 54; thick: 17; opacity: .4; rotation: Time.hours * 30 + Time.minutes / 2 }
    Hand { length: 82; thick: 13; opacity: .3; rotation: Time.minutes * 6 }
}
