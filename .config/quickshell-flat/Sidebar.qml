import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Widgets
import "./modules" as Modules

// The Arch tile's slide-out: everything the panel only summarizes, expanded.
// Search, full player, quick toggles, volume/brightness/keyboard backlight,
// system graphs, every pinned app, recent notifications, power actions.
// Scrolls when taller than the screen. Opened via SidebarState.
Rectangle {
    id: root
    required property var screen
    signal closeRequested()

    // Same translucency as the panel (Theme.panelOpacityFor).
    color: Theme.alpha(Theme.mantle, Theme.panelOpacityFor(root.screen))
    border.width: 2
    border.color: Theme.accent

    readonly property int pad: 14
    implicitWidth: Theme.sidebarWidth
    implicitHeight: content.implicitHeight + pad * 2

    component SectionTitle: Text {
        Layout.fillWidth: true
        Layout.topMargin: 4
        font.family: Theme.fontFamily
        font.pixelSize: 11
        font.bold: true
        color: Theme.subtext0
    }
    component Divider: Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: Theme.surface0
    }
    // Quick-toggle tile: the whole tile clicks through to its pill (the
    // control), not just the pill's icon.
    component Tile: Rectangle {
        id: tile
        default property alias control: holder.data
        property string label
        Layout.fillWidth: true
        implicitHeight: 40
        color: tileHover.hovered ? Theme.surface0 : Theme.alpha(Theme.surface0, 0.55)
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
        HoverHandler {
            id: tileHover
            cursorShape: Qt.PointingHandCursor
        }
        MouseArea {
            anchors.fill: parent
            onClicked: (m) => { if (holder.children.length > 0) holder.children[0].clicked(m); }
        }
        RowLayout {
            anchors { fill: parent; leftMargin: 6; rightMargin: 10 }
            spacing: 6
            Item {
                id: holder
                implicitWidth: childrenRect.width
                implicitHeight: childrenRect.height
            }
            Text {
                Layout.fillWidth: true
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: Theme.subtext1
                text: tile.label
                elide: Text.ElideRight
            }
        }
    }

    component Fact: Text {
        Layout.fillWidth: true
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: Theme.subtext1
        elide: Text.ElideRight
    }

    FileView {
        id: hostnameFile
        path: "/proc/sys/kernel/hostname"
        preload: true
    }

    Flickable {
        anchors.fill: parent
        anchors.margins: 2
        contentHeight: content.implicitHeight + root.pad * 2
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: content
            x: root.pad
            y: root.pad
            width: root.width - root.pad * 2 - 4
            spacing: 10

            // ---- header ----
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text {
                    font.family: Theme.iconFontFamily
                    font.pixelSize: 26
                    color: Theme.accent
                    text: ""
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Theme.text
                        text: Quickshell.env("USER") + "@" + (hostnameFile.loaded ? hostnameFile.text().trim() : "")
                    }
                    Text {
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.overlay1
                        text: Qt.formatDateTime(clock.date, "dddd, MMMM d")
                        SystemClock { id: clock; precision: SystemClock.Minutes }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 34
                color: searchMouse.containsMouse ? Theme.surface0 : Theme.alpha(Theme.surface0, 0.55)
                Rectangle {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: Theme.underlineHeight
                    color: Theme.accent
                }
                RowLayout {
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    spacing: 8
                    Text {
                        font.family: Theme.iconFontFamily
                        font.pixelSize: 12
                        color: Theme.accent
                        text: ""
                    }
                    Text {
                        Layout.fillWidth: true
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: Theme.overlay1
                        text: "Search apps…"
                    }
                }
                MouseArea {
                    id: searchMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.closeRequested();
                        Quickshell.execDetached({ command: Theme.launcherCommand, workingDirectory: Quickshell.env("HOME") });
                    }
                }
            }

            // ---- now playing ----
            Divider {}
            SectionTitle { text: "NOW PLAYING" }
            Modules.MediaCard {}

            // ---- quick toggles ----
            Divider {}
            SectionTitle { text: "QUICK SETTINGS" }
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 6
                rowSpacing: 6

                Tile { label: "VPN"; Modules.Vpn { underline: false; idleColor: "transparent" } }
                Tile { label: "Power profile"; Modules.PowerProfile { underline: false; idleColor: "transparent" } }
                Tile { label: "Idle / sleep"; Modules.Idle { underline: false; idleColor: "transparent" } }
                Tile { label: "Bluetooth"; Modules.BluetoothPill { underline: false; idleColor: "transparent" } }
                Tile { visible: Theme.shaderWallpaper; label: "Live wallpaper"; Modules.WallpaperToggle { underline: false; idleColor: "transparent" } }
            }

            // ---- sliders ----
            Divider {}
            SectionTitle { text: "SOUND & DISPLAY" }
            Modules.SliderRow {
                id: volumeRow
                readonly property var sink: Pipewire.defaultAudioSink
                readonly property bool ready: sink !== null && sink.audio !== null
                PwObjectTracker { objects: [volumeRow.sink] }
                glyph: ready && sink.audio.muted ? "" : ""
                label: "Volume"
                enabled: ready
                value: ready ? sink.audio.volume : 0
                onMoved: (v) => { if (ready) sink.audio.volume = v; }
            }
            Modules.BacklightSlider {
                glyph: ""
                label: "Brightness"
            }
            Modules.BacklightSlider {
                device: "platform::kbd_backlight"
                glyph: ""
                label: "Keyboard"
            }

            // ---- system ----
            Divider {}
            SectionTitle { text: "SYSTEM" }
            Repeater {
                model: [
                    { label: "CPU", glyph: "", values: SysStats.cpuHistory, value: Math.round(SysStats.cpuPercent) + "%" },
                    { label: "Memory", glyph: "", values: SysStats.memHistory,
                      value: SysStats.memUsedGB.toFixed(1) + " / " + SysStats.memTotalGB.toFixed(1) + " GB" }
                ]
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 10
                    Text {
                        Layout.preferredWidth: 18
                        horizontalAlignment: Text.AlignHCenter
                        font.family: Theme.iconFontFamily
                        font.pixelSize: 13
                        color: Theme.accent
                        text: modelData.glyph
                    }
                    Text {
                        Layout.preferredWidth: 58
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.subtext1
                        text: modelData.label
                    }
                    Modules.Sparkline {
                        Layout.fillWidth: true
                        implicitHeight: 26
                        values: modelData.values
                    }
                    Text {
                        Layout.preferredWidth: 92
                        horizontalAlignment: Text.AlignRight
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.features: ({ "tnum": 1 })
                        color: Theme.text
                        text: modelData.value
                    }
                }
            }
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 12
                rowSpacing: 4
                readonly property var battery: UPower.displayDevice
                readonly property bool hasBattery: battery !== null && battery.ready && battery.isLaptopBattery
                Fact { text: "  CPU " + Math.round(SysStats.cpuTempC) + "°C"; font.family: Theme.iconFontFamily + ", " + Theme.fontFamily }
                Fact {
                    visible: parent.hasBattery
                    text: parent.hasBattery ? "Battery " + Math.round(parent.battery.percentage * 100) + "%" : ""
                }
                Fact { text: SysStats.netKind === "offline" ? "Offline" : (SysStats.netKind === "wifi" ? SysStats.netName : "Ethernet") + " · " + SysStats.netIface }
                Fact { text: SysStats.netAddr }
            }

            // ---- apps ----
            Divider {}
            SectionTitle { text: "APPS" }
            GridLayout {
                Layout.fillWidth: true
                columns: 5
                columnSpacing: 4
                rowSpacing: 4
                Repeater {
                    model: Apps.entries.filter(e => e.pinned)
                    delegate: Rectangle {
                        id: appTile
                        required property var modelData
                        readonly property string icon: Apps.iconPath(modelData)
                        Layout.fillWidth: true
                        implicitHeight: 62
                        color: appMouse.containsMouse ? Theme.surface0 : "transparent"
                        Rectangle {
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                            height: Theme.underlineHeight
                            visible: appTile.modelData.favorite
                            color: Theme.alpha(Theme.accent, 0.6)
                        }
                        Column {
                            anchors.centerIn: parent
                            spacing: 4
                            IconImage {
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: appTile.icon.length > 0
                                implicitSize: 28
                                source: appTile.icon
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: appTile.icon.length === 0
                                font.family: Theme.iconFontFamily
                                font.pixelSize: 22
                                color: Theme.accent
                                text: appTile.modelData.glyph || ""
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: appTile.width - 6
                                horizontalAlignment: Text.AlignHCenter
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                color: Theme.subtext1
                                text: appTile.modelData.name
                                elide: Text.ElideRight
                            }
                        }
                        MouseArea {
                            id: appMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.closeRequested();
                                Apps.activate(appTile.modelData);
                            }
                        }
                    }
                }
            }

            // ---- notifications ----
            Divider {}
            Modules.NotificationList {}

            // ---- power ----
            Divider {}
            Modules.PowerActions {
                onActed: root.closeRequested()
            }
        }
    }

    // Presses inside the sidebar never reach the outside-click catcher (it's
    // under the sidebar), so close any open dropdown here. Doesn't accept
    // the press, so whatever is underneath still gets it; ignores wheel and
    // hover, which pass through untouched.
    MouseArea {
        anchors.fill: parent
        z: 100
        acceptedButtons: Qt.AllButtons
        onPressed: (m) => {
            if (MenuState.dropdown) MenuState.close();
            m.accepted = false;
        }
    }
}
