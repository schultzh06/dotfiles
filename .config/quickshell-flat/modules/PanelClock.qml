import QtQuick
import Quickshell
import "../"

// Clock pill: weekday, day and time; full date in the tooltip.
Pill {
    id: root
    interactive: false
    horizontalPadding: 10
    // Portrait panel: time only (the date is in the tooltip).
    property bool compact: false

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    tooltipText: Qt.formatDateTime(clock.date, "dddd, MMMM d yyyy")

    Text {
        font.family: Theme.iconFontFamily
        font.pixelSize: 11
        color: Theme.accent
        text: ""
    }
    Text {
        font.family: Theme.fontFamily
        font.pixelSize: 11
        font.weight: Font.DemiBold
        font.features: ({ "tnum": 1 })
        color: Theme.text
        text: Qt.formatDateTime(clock.date, root.compact ? "hh:mm" : "ddd d  hh:mm")
    }
}
