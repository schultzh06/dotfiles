import QtQuick
import Quickshell
import Quickshell.Widgets
import "../"

// Centre of the panel: one button per taskbar favorite or running app (see
// Apps; the full pin list lives in the sidebar).
//
// Only windows on this screen's current workspace count.
// Underline: one segment per open window (up to 3) -- accent when the app
// has the focused window, dim otherwise; nothing for idle favorites.
// Left click launches / focuses / minimizes (Apps.activate), or opens the
// window menu (TaskMenu via MenuState) when the app has several windows.
// Middle click opens a new window, right click always opens the menu.
// Hovering an app with windows here can show their title cards
// (TaskPreview; off unless Theme.taskPreviewsEnabled).
// Icons pop on click and pulse while a launched app has no window yet.
Row {
    id: root
    // Only windows on this output's current workspace are shown/counted.
    required property string screenName
    // Gap between slots. Each slot carries its own share (the Row itself has
    // no spacing), so a collapsing slot takes its gap with it smoothly.
    readonly property int gap: 2

    Repeater {
        // Only favorites and anything running; every pin is in the sidebar.
        model: Apps.entries.filter(e => e.favorite || e.toplevels.length > 0)
        delegate: Item {
            id: button
            required property var modelData
            readonly property var entry: modelData
            readonly property string displayIcon: Apps.iconPath(entry)
            // Live lookups: entry.toplevels only changes when windows come
            // and go, not when focus moves or the workspace switches.
            readonly property var liveViews: Apps.viewsOnWorkspace(entry, root.screenName)
            readonly property int windowCount: liveViews.length
            readonly property bool running: windowCount > 0
            readonly property bool focused: liveViews.some(v => v.activated && !v.minimized)
            readonly property bool menuOpen: MenuState.entry !== null && MenuState.entry.appIdKey === entry.appIdKey

            // Set on a launching click; cleared once a window shows up (or
            // after a timeout, for apps that never map one).
            property bool launching: false
            onRunningChanged: if (running) launching = false
            Timer {
                id: launchTimeout
                interval: 8000
                onTriggered: button.launching = false
            }

            function openMenu() {
                var p = button.mapToItem(null, button.width / 2, 0);
                var win = button.QsWindow.window;
                MenuState.open(button.entry, win ? win.screen.name : "", p.x);
            }
            function markLaunching() {
                button.launching = true;
                launchTimeout.restart();
            }

            // Point the genie minimize effect at this icon for each of the
            // app's windows here. The panel window spans the bottom of the
            // output, so output-local y is offset by what's above it. Only
            // changed rects are sent (snapshots arrive up to 20/s).
            property var sentHints: ({})
            function pushMinimizeHints() {
                var win = button.QsWindow.window;
                var o = Wayfire.output(root.screenName);
                if (!win || !o || !button.shown) return;
                var p = button.mapToItem(null, iconBox.x, iconBox.y);
                var x = p.x, y = o.height - win.height + p.y;
                var key = [x, y, iconBox.width, iconBox.height].map(Math.round).join(",");
                var sent = {};
                for (var i = 0; i < liveViews.length; i++) {
                    var v = liveViews[i];
                    if (button.sentHints[v.id] !== key)
                        Wayfire.setMinimizeHint(v, x, y, iconBox.width, iconBox.height);
                    sent[v.id] = key;
                }
                button.sentHints = sent;
            }
            // Moves are debounced (slots slide while neighbours appear or
            // vanish); window changes only throttled, since titles can
            // change faster than the debounce.
            Timer {
                id: hintTimer
                interval: Theme.animMed + 50
                onTriggered: button.pushMinimizeHints()
            }
            onLiveViewsChanged: if (!hintTimer.running) hintTimer.start()
            onXChanged: hintTimer.restart()
            onShownChanged: hintTimer.restart()
            Connections {
                target: root
                function onXChanged() { hintTimer.restart(); }
            }

            // Running apps with nothing on this workspace collapse to zero
            // width and fade out rather than being filtered out of the
            // model, so switching workspace doesn't recreate delegates and
            // the neighbours slide over instead of jumping.
            readonly property bool shown: entry.favorite || running
            visible: width > 0
            width: shown ? Theme.taskSlotWidth + root.gap : 0
            height: Theme.taskSlotHeight
            clip: true
            opacity: shown ? 1 : 0
            Behavior on width { NumberAnimation { duration: Theme.animMed; easing.type: Theme.easeOutCubic } }
            Behavior on opacity { NumberAnimation { duration: Theme.animMed; easing.type: Theme.easeOutCubic } }

            Rectangle {
                anchors { fill: parent; leftMargin: root.gap / 2; rightMargin: root.gap / 2 }
                radius: Theme.pillRadius
                color: mouse.containsMouse || button.menuOpen ? Theme.surface0
                    : (button.focused ? Theme.alpha(Theme.surface0, 0.55) : "transparent")
                Behavior on color { ColorAnimation { duration: Theme.animFast } }
            }

            Item {
                id: iconBox
                anchors.centerIn: parent
                width: Theme.taskIconSize
                height: Theme.taskIconSize
                // Press shrinks; release pops back with a little overshoot.
                scale: mouse.pressed ? 0.8 : 1.0
                Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 3 } }

                SequentialAnimation on opacity {
                    running: button.launching
                    loops: Animation.Infinite
                    alwaysRunToEnd: true
                    NumberAnimation { to: 0.35; duration: 450; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.0; duration: 450; easing.type: Easing.InOutSine }
                }

                // Pins with a `glyph` (and anything without a theme icon)
                // get a small accent tile instead of an off-palette icon.
                Rectangle {
                    visible: button.displayIcon.length === 0
                    anchors.fill: parent
                    radius: Theme.pillRadius
                    color: Theme.alpha(Theme.accent, 0.14)
                    border.width: 1
                    border.color: Theme.alpha(Theme.accent, 0.55)
                    Text {
                        anchors.centerIn: parent
                        text: button.entry.glyph || (button.entry.name || "?").charAt(0).toUpperCase()
                        color: Theme.accent
                        font.family: button.entry.glyph ? Theme.iconFontFamily : Theme.fontFamily
                        font.pixelSize: Theme.taskIconSize * 0.55
                        font.bold: !button.entry.glyph
                    }
                }

                IconImage {
                    visible: button.displayIcon.length > 0
                    anchors.fill: parent
                    source: button.displayIcon
                    opacity: button.running || mouse.containsMouse ? 1.0 : 0.7
                    Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                }
            }

            // Corner badges when any of its windows here is always on top
            // (pin, right) or sticky (∞, left).
            StateBadge {
                kind: "onTop"
                active: button.liveViews.some(v => v.onTop)
                anchors { horizontalCenter: iconBox.right; verticalCenter: iconBox.top; verticalCenterOffset: 2 }
            }
            StateBadge {
                kind: "sticky"
                active: button.liveViews.some(v => v.sticky)
                anchors { horizontalCenter: iconBox.left; verticalCenter: iconBox.top; verticalCenterOffset: 2 }
            }

            // One segment per window, up to 3.
            Row {
                id: segments
                anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                readonly property int count: Math.min(button.windowCount, 3)
                spacing: 3
                Repeater {
                    model: segments.count
                    Rectangle {
                        width: button.focused
                            ? (Theme.taskSlotWidth - segments.spacing * (segments.count - 1)) / segments.count
                            : (segments.count === 1 ? Theme.taskSlotWidth * 0.35 : 6)
                        height: Theme.underlineHeight
                        radius: 1
                        color: button.focused ? Theme.accent : Theme.overlay0
                        Behavior on width { NumberAnimation { duration: Theme.animMed; easing.type: Theme.easeOutCubic } }
                        Behavior on color { ColorAnimation { duration: Theme.animMed } }
                    }
                }
            }

            MouseArea {
                id: mouse
                anchors { fill: parent; leftMargin: root.gap / 2; rightMargin: root.gap / 2 }
                hoverEnabled: true
                cursorShape: button.launching ? Qt.BusyCursor : Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                // Window cards above the icon (PreviewState, TaskPreview).
                onEntered: {
                    if (Theme.taskPreviewsEnabled && button.running)
                        PreviewState.hover(button.entry, root.screenName, button.mapToItem(null, button.width / 2, 0).x);
                    else
                        PreviewState.unhover();
                }
                onExited: PreviewState.unhover()
                onClicked: (m) => {
                    PreviewState.close();
                    if (m.button === Qt.RightButton) {
                        button.openMenu();
                    } else if (m.button === Qt.MiddleButton) {
                        button.markLaunching();
                        Apps.launch(button.entry);
                    } else if (button.windowCount > 1 && !button.entry.alwaysNew) {
                        button.openMenu();
                    } else {
                        if (!button.running || button.entry.alwaysNew) button.markLaunching();
                        Apps.activate(button.entry, root.screenName);
                    }
                }
            }
        }
    }
}
