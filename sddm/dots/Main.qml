import QtQuick
import QtQuick.Shapes

Rectangle {
    id: root
    color: "black"
    width: 1920
    height: 1080

    property int user: Math.max(0, userModel.lastIndex)
    property int session: Math.max(0, sessionModel.lastIndex)
    property string message: ""
    // Everything is laid out for 1920x1080 and scaled to the screen.
    readonly property real unit: Math.min(width / 1920, height / 1080)

    function login() {
        message = "";
        sddm.login(name.text, password.text, session);
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.message = "Wrong password";
            password.text = "";
            password.forceActiveFocus();
            shake.restart();
        }
        function onInformationMessage(message) { root.message = message; }
    }

    Image {
        anchors.fill: parent
        source: config.background ? Qt.resolvedUrl(config.background) : ""
        fillMode: Image.PreserveAspectFit
        asynchronous: true
    }

    // A click anywhere closes the menus
    MouseArea { anchors.fill: parent; onClicked: { users.shown = false; power.shown = false; sessions.shown = false; password.forceActiveFocus(); } }

    component Txt: Text {
        color: config.text
        font.family: config.font
        font.pixelSize: 18
    }
    component Menu: Rectangle {
        property bool shown: false
        color: config.card
        radius: 26
        opacity: shown ? 1 : 0
        visible: opacity > 0
        scale: shown ? 1 : 0.9
        transformOrigin: Item.Bottom
        Behavior on opacity { NumberAnimation { duration: 160 } }
        Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutBack } }
    }
    component Entry: Rectangle {
        id: entry
        property string label
        property bool current: false
        signal picked
        width: parent ? parent.width : 0
        height: 46
        radius: 19
        color: area.containsMouse || activeFocus ? Qt.lighter(config.card, 1.5) : "transparent"
        activeFocusOnTab: true
        Keys.onReturnPressed: picked()
        Keys.onSpacePressed: picked()
        Accessible.role: Accessible.Button
        Accessible.name: label
        Txt { text: entry.label; font.pixelSize: 16; color: entry.current ? config.primary : config.text; font.weight: entry.current ? Font.DemiBold : Font.Normal; elide: Text.ElideRight; anchors { left: parent.left; right: parent.right; margins: 16; verticalCenter: parent.verticalCenter } }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: entry.picked() }
    }

    Item {
        width: 1920
        height: 1080
        anchors.centerIn: parent
        scale: root.unit

        // ---- clock
        Cookie {
            x: 570; y: 30; width: 330; height: 330
            color: config.card
            Item {
                id: hands
                anchors.fill: parent
                property date now: new Date()
                Timer { interval: 1000; running: true; repeat: true; onTriggered: hands.now = new Date() }
                Item {
                    anchors.fill: parent
                    rotation: hands.now.getSeconds() * 6
                    Rectangle { width: 24; height: 24; radius: 12; color: config.accent; x: 153; y: 44 }
                }
                // Hour hand
                Item {
                    z: 1
                    anchors.fill: parent
                    rotation: (hands.now.getHours() % 12 + hands.now.getMinutes() / 60) * 30
                    Rectangle { width: 14; height: 96; radius: 7; color: config.primary; opacity: 0.45; x: 158; y: 76 }
                }
                Column {
                    anchors.centerIn: parent
                    Txt { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatTime(hands.now, "HH"); font.pixelSize: 88; font.weight: Font.Bold; color: config.primary; height: 80; verticalAlignment: Text.AlignVCenter }
                    Txt { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatTime(hands.now, "mm"); font.pixelSize: 88; font.weight: Font.Bold; height: 80; verticalAlignment: Text.AlignVCenter }
                }
            }
        }

        // ---- user
        Rectangle {
            id: pill
            y: 872
            height: 64
            width: inner.width + 32
            radius: 32
            color: config.card
            anchors.horizontalCenter: parent.horizontalCenter
            activeFocusOnTab: userModel.count > 1
            border { width: activeFocus ? 2 : 0; color: config.primary }
            Keys.onSpacePressed: users.shown = !users.shown
            Row {
                id: inner
                x: 10
                height: parent.height
                spacing: 14
                Cookie {
                    width: 46; height: 46
                    anchors.verticalCenter: parent.verticalCenter
                    color: config.primary
                    Txt { anchors.centerIn: parent; text: name.text.charAt(0).toUpperCase(); font.weight: Font.DemiBold; color: config.onPrimary }
                }
                // Without a known user, the name can be typed.
                TextInput {
                    id: name
                    anchors.verticalCenter: parent.verticalCenter
                    readOnly: userModel.count > 0
                    activeFocusOnTab: !readOnly
                    width: readOnly ? implicitWidth : 200
                    color: config.text
                    font { family: config.font; pixelSize: 19; weight: Font.Medium }
                    KeyNavigation.tab: password
                    onAccepted: password.forceActiveFocus()
                }
                Txt { visible: userModel.count > 1; text: "\u2304"; anchors.verticalCenter: parent.verticalCenter }
            }
            MouseArea { anchors.fill: parent; enabled: userModel.count > 1; onClicked: users.shown = !users.shown }
        }
        Menu {
            id: users
            width: 240
            height: list.height + 16
            anchors { bottom: pill.top; bottomMargin: 12; horizontalCenter: parent.horizontalCenter }
            Column {
                id: list
                x: 8; y: 8
                width: parent.width - 16
                Repeater {
                    model: userModel
                    Entry {
                        required property int index
                        required property var model
                        label: model.realName || model.name
                        onPicked: { root.user = index; name.text = model.name; users.shown = false; password.forceActiveFocus(); }
                        Component.onCompleted: if (index === root.user) name.text = model.name
                    }
                }
            }
        }

        // ---- password
        Row {
            id: form
            y: 950
            spacing: 12
            anchors.horizontalCenter: parent.horizontalCenter
            transform: Translate { id: shift }
            SequentialAnimation {
                id: shake
                NumberAnimation { target: shift; property: "x"; to: -14; duration: 60 }
                NumberAnimation { target: shift; property: "x"; to: 12; duration: 80 }
                NumberAnimation { target: shift; property: "x"; to: -6; duration: 80 }
                NumberAnimation { target: shift; property: "x"; to: 0; duration: 80 }
            }
            Rectangle {
                width: 370; height: 64; radius: 32
                color: config.card
                border { width: password.activeFocus ? 2 : 0; color: config.primary }
                TextInput {
                    id: password
                    anchors { fill: parent; leftMargin: 28; rightMargin: 28 }
                    verticalAlignment: TextInput.AlignVCenter
                    echoMode: TextInput.Password
                    passwordCharacter: "\u25cf"
                    clip: true
                    focus: true
                    color: config.text
                    font { family: config.font; pixelSize: 18 }
                    onAccepted: root.login()
                    onTextEdited: root.message = ""
                    Accessible.name: "Password"
                    Txt { visible: !password.text; text: "Password"; color: config.muted; anchors.verticalCenter: parent.verticalCenter }
                }
            }
            Rectangle {
                width: 64; height: 64; radius: 32
                color: config.primary
                scale: go.pressed ? 0.92 : go.containsMouse ? 1.06 : 1
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                activeFocusOnTab: true
                border { width: activeFocus ? 3 : 0; color: config.text }
                Keys.onReturnPressed: root.login()
                Keys.onSpacePressed: root.login()
                Accessible.role: Accessible.Button
                Accessible.name: "Log in"
                Glyph { anchors.centerIn: parent; color: config.onPrimary; path: "M5 12H19M13 6L19 12L13 18" }
                MouseArea { id: go; anchors.fill: parent; hoverEnabled: true; onClicked: root.login() }
            }
        }
        Txt {
            y: 1026
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.message || (keyboard.capsLock ? "Caps Lock is on" : "")
            font.pixelSize: 16
            color: root.message ? config.error : config.muted
        }

        // ---- power
        Rectangle {
            id: button
            visible: sddm.canPowerOff || sddm.canReboot || sddm.canSuspend
            x: 1800; y: 976; width: 62; height: 62; radius: 31
            color: config.card
            activeFocusOnTab: true
            border { width: activeFocus ? 2 : 0; color: config.primary }
            Keys.onReturnPressed: power.shown = !power.shown
            Keys.onSpacePressed: power.shown = !power.shown
            Accessible.role: Accessible.Button
            Accessible.name: "Power"
            Glyph { anchors.centerIn: parent; color: config.text; path: "M12 3V11M7.5 6.2A7.5 7.5 0 1 0 16.5 6.2" }
            MouseArea { anchors.fill: parent; onClicked: { sessions.shown = false; users.shown = false; power.shown = !power.shown } }
        }
        Menu {
            id: power
            width: 260
            height: actions.height + 16
            anchors { bottom: button.top; bottomMargin: 12; right: button.right }
            Column {
                id: actions
                x: 8; y: 8
                width: parent.width - 16
                Entry { visible: sddm.canSuspend; label: "Sleep"; onPicked: { power.shown = false; sddm.suspend(); } }
                Entry { visible: sddm.canReboot; label: "Restart"; onPicked: sddm.reboot() }
                Entry { visible: sddm.canPowerOff; label: "Power off"; onPicked: sddm.powerOff() }
            }
        }

        // ---- session
        Rectangle {
            id: sessionPill
            readonly property string current: names.count > root.session ? names.itemAt(root.session)?.label ?? "" : ""
            visible: names.count > 0
            x: 58; y: 976; height: 62; radius: 31
            width: sessionRow.width + 52
            color: config.card
            activeFocusOnTab: true
            border { width: activeFocus ? 2 : 0; color: config.primary }
            function toggle() { users.shown = false; power.shown = false; sessions.shown = !sessions.shown; }
            Keys.onReturnPressed: toggle()
            Keys.onSpacePressed: toggle()
            Accessible.role: Accessible.Button
            Accessible.name: "Session: " + current
            Row {
                id: sessionRow
                x: 26
                height: parent.height
                spacing: 12
                Glyph { anchors.verticalCenter: parent.verticalCenter; color: config.primary; path: "M4 5H20V16H4ZM9 20H15M12 16V20" }
                Txt { anchors.verticalCenter: parent.verticalCenter; text: sessionPill.current }
                Txt { anchors.verticalCenter: parent.verticalCenter; text: "\u2304" }
            }
            MouseArea { anchors.fill: parent; onClicked: sessionPill.toggle() }
        }
        Menu {
            id: sessions
            width: 320
            height: sessionList.height + 16
            anchors { bottom: sessionPill.top; bottomMargin: 12; left: sessionPill.left }
            Column {
                id: sessionList
                x: 8; y: 8
                width: parent.width - 16
                Repeater {
                    id: names
                    model: sessionModel
                    Entry {
                        required property int index
                        required property var model
                        label: model.name
                        current: index === root.session
                        onPicked: { root.session = index; sessions.shown = false; password.forceActiveFocus(); }
                    }
                }
            }
        }
    }

    Component.onCompleted: (userModel.count > 0 ? password : name).forceActiveFocus()
}
