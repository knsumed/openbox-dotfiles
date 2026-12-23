import QtQuick
import Quickshell
import qs.bar
import qs.overlays
import qs.widgets

ShellRoot {
    Variants {
        model: Quickshell.screens
        Scope {
            id: perScreen
            required property ShellScreen modelData
            // Order matters: the dock is placed over a bottom bar created before it.
            Bar { screen: perScreen.modelData }
            Dock { screen: perScreen.modelData }
        }
    }

    Player {}
    Lyrics {}
    Clock {}

    Toasts {}
    Launcher {}
    QuickPanel {}
    Power {}
    Settings {}
    Wallpapers {}
    ConfirmScreens {}
}
