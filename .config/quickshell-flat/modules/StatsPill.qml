import QtQuick
import Quickshell
import "../"

// Compact system overview: CPU %, RAM % and CPU temperature as plain
// numbers (the sidebar has the graphs). Click opens btop in a floating kitty.
Pill {
    id: root
    horizontalPadding: 10
    tooltipText: "CPU " + Math.round(SysStats.cpuPercent) + "%  ·  RAM "
        + SysStats.memUsedGB.toFixed(1) + " / " + SysStats.memTotalGB.toFixed(1) + " GB  ·  "
        + Math.round(SysStats.cpuTempC) + "°C"
    onClicked: Quickshell.execDetached(["kitty", "--class", "btop-float",
        "-o", "remember_window_size=no", "-o", "initial_window_width=120c",
        "-o", "initial_window_height=36c", "-e", "btop"])

    component Stat: Row {
        property string glyph
        property string value
        property color glyphColor: Theme.subtext0
        spacing: 4
        Text {
            anchors.verticalCenter: parent.verticalCenter
            font.family: Theme.iconFontFamily
            font.pixelSize: 11
            color: parent.glyphColor
            text: parent.glyph
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.features: ({ "tnum": 1 })
            color: Theme.subtext1
            text: parent.value
        }
    }

    Stat { glyph: ""; value: Math.round(SysStats.cpuPercent) + "%" }   // cpu
    Stat { glyph: ""; value: Math.round(SysStats.memPercent) + "%" }   // memory
    Stat {
        glyph: "" // thermometer
        value: Math.round(SysStats.cpuTempC) + "°"
        glyphColor: SysStats.cpuTempC >= 85 ? Theme.red : (SysStats.cpuTempC >= 70 ? Theme.peach : Theme.subtext0)
    }
}
