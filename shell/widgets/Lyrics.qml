import QtQuick
import qs.components
import qs.services

Widget {
    id: win
    name: "lyrics"
    wanted: Media.player !== null
    w: 300
    h: 292
    home: Qt.point(sw - 312, Ui.areaTop + (Ui.bottom ? 0 : 2))

    readonly property var lines: Media.lyrics?.lines ?? []
    readonly property bool synced: Media.lyrics?.synced ?? false
    readonly property int current: {
        if (!synced)
            return -1;
        let n = -1;
        while (n + 1 < lines.length && lines[n + 1].t <= Media.position + .15)
            n++;
        return n;
    }

    Shadow { target: card; color: "#33000000" }
    Rectangle {
        id: card
        width: parent.width
        height: Ui.lyricsMini ? 86 : 292
        radius: 40
        color: Theme.card
        clip: true
        Accessible.role: Accessible.Grouping
        Accessible.name: "Lyrics"
        Behavior on height { NumberAnimation { duration: 550; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.ease } }

        Badge { x: 18; y: 18; width: 50; height: 50; icon: "music" }
        Label { x: 80; y: 30; width: 162; height: 25; text: Media.title; font { pixelSize: 18; weight: Font.DemiBold } }
        RoundBt { x: 252; y: 28; icon: "lines"; label: Ui.lyricsMini ? "Expand lyrics" : "Collapse lyrics"; onClicked: Ui.lyricsMini = !Ui.lyricsMini }

        Item {
            width: parent.width
            height: 292
            opacity: Ui.lyricsMini ? 0 : 1
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 300 } }

            Label {
                visible: win.lines.length === 0
                x: 22
                y: 80
                width: 256
                height: 164
                horizontalAlignment: Text.AlignHCenter
                color: Theme.muted
                text: Media.lyrics ? "No lyrics found" : Daemon.connected ? "Looking for lyrics" : "Lyrics are not available"
            }
            Flickable {
                id: view
                x: 22
                y: 80
                width: 260
                height: 164
                clip: true
                interactive: !win.synced && contentHeight > height
                contentHeight: win.synced ? height : win.lines.length * 28 + 40
                Connections { target: win; function onLinesChanged() { view.contentY = 0; } }
                Column {
                    y: win.synced ? 58 - Math.max(0, win.current) * 28 : 20
                    Behavior on y { NumberAnimation { duration: 600; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.ease } }
                    Repeater {
                        model: win.lines
                        Label {
                            required property var modelData
                            required property int index
                            readonly property bool on: index === win.current
                            height: 28
                            width: on ? 258 / 1.18 : 258
                            text: modelData.text
                            color: on ? Theme.acc : Theme.muted
                            opacity: on || !win.synced ? 1 : .7
                            font.weight: on ? Font.DemiBold : Font.Normal
                            transformOrigin: Item.Left
                            scale: on ? 1.18 : 1
                            Behavior on scale { NumberAnimation { duration: 500; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
                            Behavior on color { ColorAnimation { duration: 400 } }
                        }
                    }
                }
            }
            // Lines fade at both ends.
            component Fade: Rectangle {
                x: 20
                width: 264
                property bool up
                readonly property color none: Qt.alpha(Theme.card, 0)
                gradient: Gradient {
                    GradientStop { position: 0; color: up ? Theme.card : none }
                    GradientStop { position: 1; color: up ? none : Theme.card }
                }
            }
            Fade { visible: win.lines.length > 0; y: 80; height: 30; up: true }
            Fade { visible: win.lines.length > 0; y: 195; height: 49; up: false }

            Wave {
                x: 22
                y: 252
                width: 256
                label: "Position"
                enabled: Media.seekable
                value: Media.progress
                amplitude: 2.7 * Media.flow
                phase: Media.beat / 420
                onMoved: v => Media.seekTo(v)
            }
        }
    }
}
