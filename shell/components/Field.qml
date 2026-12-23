import QtQuick
import qs.services

Rectangle {
    id: root
    property alias text: input.text
    property string hint
    property string label
    property bool secret: false
    signal accepted()
    signal cancelled()
    function take() { input.forceActiveFocus(); }

    implicitWidth: 210
    implicitHeight: 40
    radius: 20
    color: Theme.card
    border { width: input.activeFocus ? 2 : 0; color: Theme.acc }
    Label { visible: input.text === ""; x: 18; height: parent.height; text: root.hint; color: Theme.muted }
    TextInput {
        id: input
        anchors { fill: parent; leftMargin: 18; rightMargin: 18 }
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        color: Theme.text
        selectionColor: Theme.acc
        selectedTextColor: Theme.accText
        echoMode: root.secret ? TextInput.Password : TextInput.Normal
        font { family: Theme.font; pixelSize: 15 }
        activeFocusOnTab: true
        Accessible.role: Accessible.EditableText
        Accessible.name: root.label
        Accessible.passwordEdit: root.secret
        onAccepted: root.accepted()
        Keys.onEscapePressed: root.cancelled()
    }
}
