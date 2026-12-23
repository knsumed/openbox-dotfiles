pragma Singleton
import QtQuick
import Quickshell

Singleton {
    readonly property string hh: String(clock.hours).padStart(2, "0")
    readonly property string mm: String(clock.minutes).padStart(2, "0")
    readonly property string hm: hh + ":" + mm
    readonly property int hours: clock.hours
    readonly property int minutes: clock.minutes
    readonly property string date: clock.date.toLocaleDateString(Qt.locale("en_GB"), "dddd d MMMM")
    readonly property string shortDate: clock.date.toLocaleDateString(Qt.locale("en_GB"), "ddd d MMM")

    SystemClock { id: clock; precision: SystemClock.Minutes }
}
