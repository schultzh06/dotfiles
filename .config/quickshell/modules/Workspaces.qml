import QtQuick
import Quickshell.Hyprland
import "../"

// 10-slot workspace switcher for one monitor, showing only 1-6 unless a
// higher workspace is in use. Visible slots don't come and go per-workspace
// (unlike the old waybar buttons) -- they just dim/brighten, which
// keeps the bar from jumping around, while a single pill slides between
// slots (via ListView's native highlight-follows-current-item) with a
// spring animation to show the active one. Urgent workspaces pulse red.
// Clicking any slot (even an empty one) focuses/creates it via Hyprland's
// dispatch IPC -- this build's Hyprland runs a native Lua config, so every
// dispatch call must use `hl.dsp.*` call syntax instead of the plain-text
// `workspace N` form (see ~/.config/waybar/modules.jsonc for the same
// constraint hit there).
Item {
    id: root
    required property string screenName

    readonly property var hyprMonitor: {
        for (var i = 0; i < Hyprland.monitors.values.length; i++) {
            if (Hyprland.monitors.values[i].name === root.screenName) return Hyprland.monitors.values[i];
        }
        return null;
    }
    readonly property int activeId: (hyprMonitor && hyprMonitor.activeWorkspace) ? hyprMonitor.activeWorkspace.id : -1

    readonly property int slotSize: Theme.barHeight - 6
    readonly property int slotSpacing: 3
    readonly property var slotIds: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]

    // Only slots 1-6 show by default; 7-10 appear when needed. The count
    // extends up to the highest workspace that exists on *any* monitor (so
    // an "active elsewhere" slot is never hidden) or the one focused here.
    // All 10 delegates always exist -- the root just clips to the visible
    // count, so extra slots slide into view as the width animates.
    readonly property int minSlots: 6
    readonly property int visibleCount: {
        var n = Math.max(root.minSlots, root.activeId);
        var ws = Hyprland.workspaces.values;
        for (var i = 0; i < ws.length; i++) {
            if (ws[i].id > n) n = ws[i].id;
        }
        return Math.min(n, root.slotIds.length);
    }

    clip: true
    implicitWidth: slotSize * visibleCount + slotSpacing * (visibleCount - 1)
    implicitHeight: Theme.barHeight - 6
    Behavior on implicitWidth {
        NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic }
    }

    ListView {
        id: list
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        width: root.slotSize * root.slotIds.length + root.slotSpacing * (root.slotIds.length - 1)
        orientation: ListView.Horizontal
        interactive: false
        spacing: root.slotSpacing
        model: root.slotIds
        currentIndex: root.activeId - 1

        highlightFollowsCurrentItem: true
        highlightMoveDuration: -1
        highlight: Rectangle {
            width: root.slotSize
            height: root.slotSize
            radius: Theme.radius - 2
            color: Theme.accent
            opacity: root.activeId >= 1 && root.activeId <= 10 ? 1 : 0
            Behavior on x { SpringAnimation { spring: 3.2; damping: 0.42 } }
            Behavior on opacity { NumberAnimation { duration: Theme.animMed } }
        }

        delegate: Item {
            id: slotItem
            required property int modelData
            readonly property int wsId: modelData

            readonly property var wsObj: {
                var list_ = Hyprland.workspaces.values;
                for (var i = 0; i < list_.length; i++) {
                    var w = list_[i];
                    if (w.id === wsId && w.monitor && w.monitor.name === root.screenName) return w;
                }
                return null;
            }
            readonly property bool exists: wsObj !== null
            readonly property bool isActive: root.activeId === wsId
            readonly property bool isUrgent: wsObj !== null && wsObj.urgent
            // True when this workspace is assigned to some *other* monitor
            // (whether or not it's that monitor's currently-focused one) --
            // Hyprland pins each workspace to one monitor at a time, so this
            // is "does it live over there", not "is it focused over there".
            // Lets a slot be visually distinct from both "active here" (the
            // sliding highlight pill) and "doesn't exist anywhere".
            readonly property bool isActiveElsewhere: {
                var list_ = Hyprland.workspaces.values;
                for (var i = 0; i < list_.length; i++) {
                    var w = list_[i];
                    if (w.id === wsId && w.monitor && w.monitor.name !== root.screenName) return true;
                }
                return false;
            }

            // Window count for this workspace id on whichever monitor holds
            // it, so "active elsewhere" slots get dots too. Capped at 4 dots.
            readonly property int windowCount: {
                var list_ = Hyprland.workspaces.values;
                for (var i = 0; i < list_.length; i++) {
                    var w = list_[i];
                    if (w.id === wsId) return w.toplevels.values.length;
                }
                return 0;
            }
            readonly property int dotCount: Math.min(windowCount, 4)

            width: root.slotSize
            height: root.slotSize

            scale: slotMouse.pressed ? 0.88 : (slotMouse.containsMouse ? 1.08 : 1.0)
            Behavior on scale {
                NumberAnimation { duration: Theme.animFast; easing.type: Theme.easeOutBack }
            }

            TextMetrics {
                id: numMetrics
                font: numText.font
                text: numText.text
            }

            Text {
                id: numText
                anchors.centerIn: parent
                // Nudged up so the digit + dot row reads as centered, and
                // horizontally by the glyph's ink offset -- narrow digits
                // like "1" sit off-center within their advance box.
                anchors.verticalCenterOffset: -2
                anchors.horizontalCenterOffset: -(numMetrics.tightBoundingRect.x
                    + numMetrics.tightBoundingRect.width / 2 - numMetrics.advanceWidth / 2)
                text: slotItem.wsId
                font.family: Theme.fontFamily
                font.pixelSize: 11
                font.bold: slotItem.isActive || slotItem.isActiveElsewhere
                color: slotItem.isActive
                    ? Theme.base
                    : (slotItem.isActiveElsewhere
                        ? Theme.accent
                        : (slotItem.exists ? Theme.subtext1 : Theme.overlay0))
                opacity: slotItem.exists || slotItem.isActive ? 1.0 : 0.45

                Behavior on color { ColorAnimation { duration: Theme.animMed } }
                Behavior on opacity { NumberAnimation { duration: Theme.animMed } }

                SequentialAnimation on color {
                    running: slotItem.isUrgent && !slotItem.isActive
                    loops: Animation.Infinite
                    ColorAnimation { to: Theme.red; duration: 420 }
                    ColorAnimation { to: Theme.subtext1; duration: 420 }
                }
            }

            Row {
                // Rounded (not anchored) so the 3px dots land on whole
                // pixels instead of blurring across two rows.
                x: Math.round((parent.width - width) / 2)
                y: Math.round(numText.y + numText.baselineOffset + 4)
                spacing: 2

                Repeater {
                    model: slotItem.dotCount
                    delegate: Rectangle {
                        width: 3
                        height: 3
                        radius: 1.5
                        color: Qt.alpha(slotItem.isActive
                            ? Theme.base
                            : (slotItem.isActiveElsewhere ? Theme.accent : Theme.subtext1),
                            0.6)
                        Behavior on color { ColorAnimation { duration: Theme.animMed } }
                    }
                }
            }

            MouseArea {
                id: slotMouse
                anchors.fill: parent
                enabled: slotItem.wsId <= root.visibleCount
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Hyprland.dispatch("hl.dsp.focus({ workspace = " + slotItem.wsId + " })")
            }
        }
    }
}
