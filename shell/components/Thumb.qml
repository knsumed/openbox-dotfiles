import QtQuick
import Quickshell.Widgets

// Picture cropped like the desktop: the top edge stays.
ClippingRectangle {
    property alias source: img.source
    color: "#22808080"
    Image {
        id: img
        anchors.fill: parent
        sourceSize.width: 720
        fillMode: Image.PreserveAspectCrop
        verticalAlignment: Image.AlignTop
        asynchronous: true
        mipmap: true
    }
}
