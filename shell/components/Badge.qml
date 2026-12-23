import QtQuick
import qs.services

// An icon on a scalloped disc.
Cookie {
    property alias icon: glyph.name
    color: Theme.acc
    Icon { id: glyph; anchors.centerIn: parent; size: parent.width * .46; color: Theme.accText }
}
