pragma Singleton
import QtQuick
import Quickshell

// Colours of the current theme (they fade when it changes), fonts and motion.
Singleton {
    id: root

    readonly property var c: Daemon.theme.colors
    readonly property bool dark: Daemon.theme.dark

    property color inset: c.bg
    property color card: c.surface
    property color track: c.surface2
    property color text: c.text
    property color muted: c.muted
    property color acc: c.primary
    property color accText: c.on_primary
    property color hot: c.secondary
    property color hotText: c.on_secondary
    property color pop: c.accent
    property color copper: c.copper
    property color bar: c.bar
    property color barText: c.on_bar
    // On a bar with its own colour the theme accents may not be readable.
    readonly property bool barThemed: Daemon.config.bar_color === ""
    readonly property color barAcc: barThemed ? acc : barText
    readonly property color barPop: barThemed ? pop : barText

    Behavior on inset { ColorAnimation { duration: 500 } }
    Behavior on card { ColorAnimation { duration: 500 } }
    Behavior on track { ColorAnimation { duration: 500 } }
    Behavior on text { ColorAnimation { duration: 500 } }
    Behavior on muted { ColorAnimation { duration: 500 } }
    Behavior on acc { ColorAnimation { duration: 500 } }
    Behavior on accText { ColorAnimation { duration: 500 } }
    Behavior on hot { ColorAnimation { duration: 500 } }
    Behavior on bar { ColorAnimation { duration: 500 } }
    Behavior on barText { ColorAnimation { duration: 500 } }

    readonly property var fonts: Qt.fontFamilies()
    function pick(names, last) { return names.find(n => fonts.includes(n)) ?? last; }
    readonly property string font: pick(["Outfit", "Noto Sans", "Inter", "Cantarell"], "sans-serif")
    readonly property string mono: pick(["JetBrains Mono", "JetBrainsMono Nerd Font", "Noto Sans Mono"], "monospace")

    // The mockup's spring: overshoots to 1.16, then settles.
    readonly property var spring: [.12, .2, .09, 1.159, .32, 1.159, .43, 1.159, .52, .99, .66, .99, .75, .99, .85, 1, 1, 1]
    readonly property var ease: [.2, .8, .2, 1, 1, 1]

    function mix(a, b, part) {
        return Qt.rgba(a.r * part + b.r * (1 - part), a.g * part + b.g * (1 - part), a.b * part + b.b * (1 - part), 1);
    }
}
