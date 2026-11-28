import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Widgets
import "./modules" as Modules

// The Arch tile's start menu: everything the panel only summarizes, expanded,
// in a wide two-column card. Search, every pinned app, recent notifications,
// full player, quick toggles, volume/brightness/keyboard backlight, system
// graphs, and a footer with power actions. Scrolls when taller than the
// screen. Opened via SidebarState.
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

    FileView {
        id: hostnameFile
        path: "/proc/sys/kernel/hostname"
        preload: true
    }

    // Start-menu layout: search across the top; a left column of pinned
    // apps with the notifications filling the space below them; a right
    // column of now playing, quick settings, sliders and system stats; and a
    // footer with user@host + date and compact power buttons. The whole thing
    // still scrolls if a screen is too short for it.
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
            spacing: 12

            // ---- search ----
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 38
                color: searchMouse.containsMouse ? Theme.surface0 : Theme.alpha(Theme.surface0, 0.55)
                Rectangle {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: Theme.underlineHeight
                    color: Theme.accent
                }
                RowLayout {
                    anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                    spacing: 10
                    Text {
                        font.family: Theme.iconFontFamily
                        font.pixelSize: 13
                        color: Theme.accent
                        text: ""
                    }
                    Text {
                        Layout.fillWidth: true
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        color: Theme.overlay1
                        text: "Search apps…"
                    }
                }
                MouseArea {
                    id: searchMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    // Opening the launcher closes the sidebar (LauncherState.open).
                    onClicked: LauncherState.open(root.screen.name)
                }
            }

            RowLayout {
                id: columns
                Layout.fillWidth: true
                spacing: 18

                // ---- left: pinned apps + notifications ----
                ColumnLayout {
                    Layout.preferredWidth: Theme.sidebarLeftWidth
                    Layout.maximumWidth: Theme.sidebarLeftWidth
                    Layout.fillHeight: true
                    Layout.alignment: Qt.AlignTop
                    spacing: 10

                    SectionTitle { text: "PINNED" }
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 6
                        columnSpacing: 4
                        rowSpacing: 4
                        Repeater {
                            model: Apps.entries.filter(e => e.pinned)
                            delegate: Rectangle {
                                id: appTile
                                required property var modelData
                                readonly property string icon: Apps.iconPath(modelData)
                                Layout.fillWidth: true
                                implicitHeight: 76
                                color: appMouse.containsMouse ? Theme.surface0 : "transparent"
                                Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                Rectangle {
                                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                                    height: Theme.underlineHeight
                                    visible: appTile.modelData.favorite || appMouse.containsMouse
                                    color: appMouse.containsMouse ? Theme.accent : Theme.alpha(Theme.accent, 0.6)
                                }
                                Column {
                                    anchors.centerIn: parent
                                    spacing: 6
                                    IconImage {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        visible: appTile.icon.length > 0
                                        implicitSize: 34
                                        source: appTile.icon
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        visible: appTile.icon.length === 0
                                        font.family: Theme.iconFontFamily
                                        font.pixelSize: 26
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

                    Divider {}
                    // Fills whatever height the right column leaves; scrolls
                    // on its own.
                    Flickable {
                        id: notifFlick
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: 160
                        contentHeight: notifications.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        Modules.NotificationList {
                            id: notifications
                            width: notifFlick.width
                        }
                    }
                }

                Rectangle {
                    Layout.fillHeight: true
                    implicitWidth: 1
                    color: Theme.surface0
                }

                // ---- right: media, quick settings, sliders, system ----
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: 10

                    SectionTitle { text: "NOW PLAYING" }
                    Modules.MediaCard {}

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

                    Divider {}
                    SectionTitle { text: "SYSTEM" }
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: 6
                        rowSpacing: 6
                        readonly property var battery: UPower.displayDevice
                        readonly property bool hasBattery: battery !== null && battery.ready && battery.isLaptopBattery

                        Modules.StatCard {
                            glyph: ""
                            label: "CPU"
                            value: Math.round(SysStats.cpuPercent) + "%"
                            values: SysStats.cpuHistory
                        }
                        Modules.StatCard {
                            glyph: ""
                            label: "MEMORY"
                            value: SysStats.memUsedGB.toFixed(1) + " GB"
                            detail: "of " + SysStats.memTotalGB.toFixed(1) + " GB"
                            values: SysStats.memHistory
                        }
                        Modules.StatCard {
                            glyph: ""
                            label: "TEMPERATURE"
                            value: Math.round(SysStats.cpuTempC) + "°C"
                            detail: "CPU package"
                        }
                        Modules.StatCard {
                            glyph: SysStats.netKind === "wifi" ? "" : SysStats.netKind === "offline" ? "󰖪" : "󰈀"
                            label: "NETWORK"
                            value: SysStats.netKind === "offline" ? "Offline"
                                : SysStats.netKind === "wifi" ? SysStats.netName : "Ethernet"
                            detail: SysStats.netKind === "offline" ? "" : SysStats.netAddr + " · " + SysStats.netIface
                        }
                        Modules.StatCard {
                            visible: parent.hasBattery
                            glyph: ""
                            label: "BATTERY"
                            value: parent.hasBattery ? Math.round(parent.battery.percentage * 100) + "%" : ""
                        }
                    }
                }
            }

            // ---- footer: who/when + power ----
            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: -root.pad
                Layout.rightMargin: -root.pad
                Layout.bottomMargin: -root.pad
                implicitHeight: 56
                color: Theme.alpha(Theme.crust, 0.6)
                Rectangle {
                    anchors { left: parent.left; right: parent.right; top: parent.top }
                    height: 1
                    color: Theme.surface0
                }
                RowLayout {
                    anchors { fill: parent; leftMargin: root.pad; rightMargin: root.pad }
                    spacing: 10
                    Text {
                        font.family: Theme.iconFontFamily
                        font.pixelSize: 24
                        color: Theme.accent
                        text: ""
                    }
                    ColumnLayout {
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
                    Item { Layout.fillWidth: true }
                    Text {
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.subtext0
                        text: power.hoveredLabel
                    }
                    Modules.PowerActions {
                        id: power
                        compact: true
                        onActed: root.closeRequested()
                    }
                }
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
