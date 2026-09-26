import QtQuick
import QtQuick.Layouts
import "./modules" as Modules

// Vertical stack of system-info tiles, anchored top-left under the bar.
// Lives on the background wlr-layer-shell layer (see shell.qml) so normal
// windows draw over it automatically -- no overlap polling needed, unlike
// Dock's auto-hide.
Item {
    id: root
    required property var screen

    implicitWidth: column.implicitWidth
    implicitHeight: column.implicitHeight

    readonly property color cpuColor: SysStats.cpuPercent < 55
        ? Theme.mix(Theme.subtext1, Theme.yellow, Math.max(0, SysStats.cpuPercent - 25) / 30)
        : Theme.mix(Theme.yellow, Theme.red, Math.min(1, (SysStats.cpuPercent - 55) / 30))

    readonly property color ramColor: SysStats.memPercent < 55
        ? Theme.mix(Theme.subtext1, Theme.yellow, Math.max(0, SysStats.memPercent - 35) / 30)
        : Theme.mix(Theme.yellow, Theme.red, Math.min(1, (SysStats.memPercent - 55) / 35))

    readonly property color swapColor: Theme.mix(Theme.subtext1, Theme.yellow, Math.min(1, SysStats.swapPercent / 40))
    readonly property color diskColor: Theme.mix(Theme.subtext1, Theme.yellow, Math.min(1, Math.max(0, SysStats.diskPercent - 70) / 25))

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.top: parent.top
        spacing: Theme.deskletSpacing

        Modules.DeskletTile {
            icon: ""
            label: "CPU"
            valueText: Math.round(SysStats.cpuPercent) + "%"
            accentColor: root.cpuColor

            Modules.Sparkline {
                anchors.fill: parent
                values: SysStats.cpuHistory
                lineColor: root.cpuColor
                fillColor: Theme.alpha(root.cpuColor, 0.22)
            }
        }

        Modules.DeskletTile {
            icon: ""
            label: "GPU"
            valueText: Math.round(SysStats.gpuNvidiaPercent) + "% / " + Math.round(SysStats.gpuAmdPercent) + "%"
            accentColor: Theme.green

            Modules.DualSparkline {
                anchors.fill: parent
                valuesA: SysStats.gpuNvidiaHistory
                valuesB: SysStats.gpuAmdHistory
                colorA: Theme.green
                colorB: Theme.peach
            }
        }

        Modules.DeskletTile {
            icon: ""
            label: "RAM"
            valueText: Math.round(SysStats.memPercent) + "%"
            accentColor: root.ramColor

            Modules.Sparkline {
                anchors.fill: parent
                values: SysStats.memHistory
                lineColor: root.ramColor
                fillColor: Theme.alpha(root.ramColor, 0.22)
            }
        }

        Modules.DeskletTile {
            icon: ""
            label: "Swap"
            valueText: Math.round(SysStats.swapPercent) + "%"
            accentColor: root.swapColor

            Modules.Sparkline {
                anchors.fill: parent
                values: SysStats.swapHistory
                lineColor: root.swapColor
                fillColor: Theme.alpha(root.swapColor, 0.22)
            }
        }

        Modules.DeskletTile {
            icon: ""
            label: "SSD"
            valueText: Math.round(SysStats.diskPercent) + "%"
            accentColor: root.diskColor

            Item {
                anchors.fill: parent
                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 6
                    radius: 3
                    color: Theme.alpha(Theme.overlay0, 0.25)

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        radius: 3
                        width: parent.width * Math.min(1, SysStats.diskPercent / 100)
                        color: root.diskColor
                        Behavior on width { NumberAnimation { duration: Theme.animSlow } }
                    }
                }
            }
        }
    }
}
