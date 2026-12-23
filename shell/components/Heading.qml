import QtQuick
import qs.services

// Section title of a settings page.
Label {
    property bool first: false
    height: first ? 28 : 52
    verticalAlignment: Text.AlignBottom
    bottomPadding: 10
    color: Theme.muted
    font { pixelSize: 14; weight: Font.Medium }
}
