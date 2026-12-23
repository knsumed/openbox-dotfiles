import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.components
import qs.services

// Every number is measured on the approved reference (462 x 224 card).
Widget {
    id: win
    name: "player"
    w: 462
    h: 224
    home: Qt.point(200 * sw / 1920, sh - Ui.areaBottom - h)

    readonly property real phase: Media.beat / 420

    Shadow { target: card; color: "#33000000" }
    Rectangle { id: card; anchors.fill: parent; radius: 27; color: Theme.card; Accessible.role: Accessible.Grouping; Accessible.name: "Music player" }

    // ---- cover
    Item {
        id: disc
        x: 113.6 - width / 2
        y: 112.4 - height / 2
        width: 144
        height: 144
        rotation: Media.beat / 40000 * 360 % 360

        Image {
            id: art
            anchors.fill: parent
            visible: false
            source: Media.art !== "" && status !== Image.Error ? Media.art : Qt.resolvedUrl("../assets/cover.svg")
            sourceSize: Qt.size(288, 288)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        Item {
            id: shape
            anchors.fill: parent
            visible: false
            layer.enabled: true
            layer.textureSize: Qt.size(288, 288)
            Cookie { anchors.fill: parent; radius: 67.3; amplitude: 4.2 * Media.flow; color: "black" }
        }
        MultiEffect {
            anchors.fill: parent
            source: art
            maskEnabled: true
            maskSource: shape
            maskThresholdMin: .5
            maskSpreadAtMin: 1
        }
    }

    // ---- progress ring
    function arc(from, to, r, amp, ph) {
        const p = [];
        for (let a = from; a < to + .04; a += .04) {
            const b = Math.min(a, to), q = r + amp * Math.sin(b * 12 - ph);
            p.push(Qt.point(113.6 + q * Math.sin(b), 112.4 - q * Math.cos(b)));
        }
        return p;
    }
    readonly property real sweep: Math.max(.004, Media.progress) * 2 * Math.PI
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: Theme.mix(Theme.text, Theme.card, .21)
            strokeWidth: 5.4
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap
            PathPolyline { path: !Media.timed ? win.arc(0, 2 * Math.PI, 82.6, 0, 0) : win.sweep + .1 < 6.17 ? win.arc(win.sweep + .1, 6.17, 82.6, 0, 0) : [] }
        }
        ShapePath {
            strokeColor: Theme.acc
            strokeWidth: 6
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathPolyline { path: !Media.timed ? [] : win.arc(0, win.sweep, 82.6 + 5.8 * Media.flow, 3.6 * Media.flow, win.phase - 1) }
        }
    }

    Label { x: 222; y: 26; width: 222; height: 20; text: Media.title; font.pixelSize: 15 }

    Wave {
        x: 221
        y: 75.4
        width: 227
        label: "Position"
        enabled: Media.seekable
        value: Media.progress
        amplitude: 2.7 * Media.flow
        phase: win.phase
        onMoved: v => Media.seekTo(v)
    }

    component Key: Press {
        id: key
        property string icon
        property bool main: false
        implicitWidth: main ? 65 : 32
        implicitHeight: main ? 43.5 : 33
        anchors.verticalCenter: parent.verticalCenter
        opacity: enabled ? 1 : .45
        scale: pressed ? .86 : 1
        Behavior on scale { NumberAnimation { duration: 400; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
        Rectangle {
            anchors.fill: parent
            radius: !key.main ? 17 : Media.playing ? 11.5 : 21
            color: key.main ? Theme.acc : Theme.inset
            Behavior on radius { NumberAnimation { duration: 400; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.ease } }
        }
        Icon { anchors.centerIn: parent; name: key.icon; size: key.main ? 21 : 16; weight: key.main ? 2.5 : 2; color: key.main ? Theme.accText : key.hovered ? Theme.acc : Theme.text }
    }
    Row {
        x: 230.7
        y: 142.8
        height: 43.5
        spacing: 6.5
        Key { icon: "prev"; implicitWidth: 26; label: "Previous"; enabled: Media.player?.canGoPrevious ?? false; onClicked: Media.player.previous() }
        Key { icon: "rew"; label: "Back 10 seconds"; enabled: Media.seekable; onClicked: Media.skip(-10) }
        Key { icon: Media.playing ? "pause" : "play"; main: true; label: Media.playing ? "Pause" : "Play"; enabled: Media.player?.canTogglePlaying ?? false; onClicked: Media.player.togglePlaying() }
        Key { icon: "ff"; label: "Forward 10 seconds"; enabled: Media.seekable; onClicked: Media.skip(10) }
        Key { icon: "next"; implicitWidth: 26; label: "Next"; enabled: Media.player?.canGoNext ?? false; onClicked: Media.player.next() }
    }
}
