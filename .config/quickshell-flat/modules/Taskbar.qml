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
// Hovering magnifies icons around the cursor (dock-style) without changing
// the taskbar's layout: the scale is a transform growing up out of the panel.
Row {
    id: root
    // Only windows on this output's current workspace are shown/counted.
    required property string screenName
    // Gap between slots. Each slot carries its own share (the Row itself has
    // no spacing), so a collapsing slot takes its gap with it smoothly.
    readonly property int gap: 2

    // Cursor x over the taskbar (root coordinates), or -1 when outside.
    // A HoverHandler sees it without taking hover from the slots' MouseAreas.
    HoverHandler { id: hover }
    readonly property real trackX: hover.hovered ? hover.point.position.x : -1

    // Launch bounces by appIdKey: { at: Date.now(), mag: magnify when
    // clicked }. Kept out here because a window opening rebuilds
    // Apps.entries, which recreates every delegate mid-bounce; the new one
    // resumes from the elapsed time with the same held magnification.
    property var bounceStarts: ({})
    readonly property int bounceDuration: 700
    // Bounce offset for progress t (0..1), a soft gravity arc: rise
    // (decelerating) for the first 35%, fall back (accelerating), then one
    // small hop at 18% of the height. Kept to a single hop: OutBounce's
    // tiny extra rebounds are sub-pixel at this size and read as jitter.
    function bounceY(t) {
        if (t <= 0 || t >= 1) return 0;
        var h;
        if (t < 0.35) { var r = 1 - t / 0.35; h = 1 - r * r; }
        else if (t < 0.75) { var f = (t - 0.35) / 0.4; h = 1 - f * f; }
        else { var u = (t - 0.75) / 0.25; h = 0.18 * 4 * u * (1 - u); }
        return -Theme.taskBounceHeight * h;
    }
    // Last opacity of each app's launch pulse (by appIdKey), so a delegate
    // recreated as the window opens fades up from it instead of snapping.
    property var launchOpacity: ({})

    // Squared falloff, like the Hyprland dock's influenceWeight().
    function magnifyAt(center) {
        if (root.trackX < 0) return 1.0;
        var d = Math.abs(root.trackX - center);
        if (d >= Theme.taskMagnifyRadius) return 1.0;
        var t = 1 - d / Theme.taskMagnifyRadius;
        return 1 + (Theme.taskMagnifyMax - 1) * t * t;
    }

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
            // The icon whose menu is open stays fully magnified (as in the dock).
            // While the launch bounce plays it also holds at least the
            // magnification it was clicked at (heldMag).
            readonly property real magnify: !shown ? 1.0
                : menuOpen ? Theme.taskMagnifyMax
                : Math.max(root.magnifyAt(button.x + button.width / 2), bouncing ? heldMag : 1.0)
            readonly property bool bouncing: bounceT < 1
            property real heldMag: 1.0
            // When the bounce ends, ease out of the held magnification
            // slowly instead of the usual quick cursor-tracking step.
            property bool releasing: false
            onBouncingChanged: if (!bouncing) { releasing = true; releaseTimer.restart(); }
            Timer { id: releaseTimer; interval: 400; onTriggered: button.releasing = false }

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
            // Hover from the taskbar-wide HoverHandler, not the MouseArea:
            // a delegate recreated under a still cursor doesn't see
            // containsMouse until the mouse moves.
            readonly property bool hovered: root.trackX >= button.x && root.trackX < button.x + button.width
            property bool settled: false
            Timer { interval: 32; running: true; onTriggered: button.settled = true }

            // Launch bounce progress (0..1, 1 = at rest); see root.bounceY.
            property real bounceT: 1
            NumberAnimation { id: bounceAnim; target: button; property: "bounceT"; to: 1 }
            function playBounce(from) {
                bounceAnim.stop();
                button.bounceT = from;
                bounceAnim.duration = (1 - from) * root.bounceDuration;
                bounceAnim.start();
            }
            Component.onCompleted: {
                // Fresh only: the old delegate may already have seen its
                // window (launching = false) before being destroyed.
                var last = root.launchOpacity[button.entry.appIdKey];
                if (last !== undefined) {
                    delete root.launchOpacity[button.entry.appIdKey];
                    if (Date.now() - last.at < 500 && last.opacity < 1) {
                        fadeIn.from = last.opacity;
                        fadeIn.start();
                    }
                }
                var b = root.bounceStarts[button.entry.appIdKey];
                if (b === undefined) return;
                var done = (Date.now() - b.at) / root.bounceDuration;
                if (done < 1) {
                    button.heldMag = b.mag;
                    button.playBounce(done);
                } else {
                    delete root.bounceStarts[button.entry.appIdKey];
                }
            }
            function markLaunching() {
                button.heldMag = button.magnify;
                root.bounceStarts[button.entry.appIdKey] = { at: Date.now(), mag: button.heldMag };
                button.playBounce(0);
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
                // Resting position, not wherever hover magnification has lifted it.
                var p = button.mapToItem(null, iconBox.x, (button.height - iconBox.height) / 2);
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
            // Only clip while collapsing; at full width the magnified icon
            // has to overflow the slot.
            clip: width < Theme.taskSlotWidth + root.gap - 0.5
            opacity: shown ? 1 : 0
            Behavior on width { NumberAnimation { duration: Theme.animMed; easing.type: Theme.easeOutCubic } }
            Behavior on opacity { NumberAnimation { duration: Theme.animMed; easing.type: Theme.easeOutCubic } }

            Rectangle {
                anchors { fill: parent; leftMargin: root.gap / 2; rightMargin: root.gap / 2 }
                radius: Theme.pillRadius
                color: button.hovered || button.menuOpen ? Theme.surface0
                    : (button.focused ? Theme.alpha(Theme.surface0, 0.55) : "transparent")
                // Off until laid out (see iconBox's scale): a recreated
                // delegate sits at x = 0 first, under a cursor on the first
                // slot, and would fade a false hover highlight back out.
                Behavior on color { enabled: button.settled; ColorAnimation { duration: Theme.animFast } }
            }

            Item {
                id: iconBox
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                // Rises with the magnification (0 at rest, full lift at max).
                anchors.verticalCenterOffset: -Theme.taskMagnifyLift
                    * (scale - 1) / (Theme.taskMagnifyMax - 1)
                width: Theme.taskIconSize
                height: Theme.taskIconSize
                // Magnification: grows upwards from the bottom edge. Short,
                // no overshoot -- it tracks the cursor continuously.
                transformOrigin: Item.Bottom
                scale: button.magnify
                // Off until the slot is laid out: a delegate recreated under
                // the cursor (a window opening rebuilds Apps.entries) first
                // computes its magnify at x = 0 and would visibly animate
                // back up from that.
                Behavior on scale { enabled: button.settled; NumberAnimation { duration: button.releasing ? 350 : 90; easing.type: Easing.OutCubic } }

                Item {
                    id: iconInner
                    anchors.fill: parent
                    // Launch bounce (as in the Hyprland dock). A transform,
                    // not y: animating an anchored item's y breaks its anchor.
                    transform: Translate { y: root.bounceY(button.bounceT) }
                    // Press shrinks; release pops back with a little overshoot.
                    scale: mouse.pressed ? 0.8 : 1.0
                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 3 } }

                    onOpacityChanged: if (button.launching || opacity < 1) root.launchOpacity[button.entry.appIdKey] = { opacity: opacity, at: Date.now() }
                    NumberAnimation { id: fadeIn; target: iconInner; property: "opacity"; to: 1; duration: 300; easing.type: Easing.OutCubic }
                    SequentialAnimation on opacity {
                        running: button.launching
                        loops: Animation.Infinite
                        alwaysRunToEnd: true
                        NumberAnimation { to: 0.35; duration: 450; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1.0; duration: 450; easing.type: Easing.InOutSine }
                    }

                    // Drawn at the fully magnified size and scaled down, so
                    // icons stay sharp when magnified (IconImage rasterizes
                    // at its item size; a scale transform would just stretch
                    // the 24px raster).
                    Item {
                        id: hiRes
                        anchors.centerIn: parent
                        width: Theme.taskIconSize * Theme.taskMagnifyMax
                        height: width
                        scale: 1 / Theme.taskMagnifyMax

                        // Pins with a `glyph` (and anything without a theme icon)
                        // get a small accent tile instead of an off-palette icon.
                        Rectangle {
                            visible: button.displayIcon.length === 0
                            anchors.fill: parent
                            radius: Theme.pillRadius * Theme.taskMagnifyMax
                            color: Theme.alpha(Theme.accent, 0.14)
                            border.width: Theme.taskMagnifyMax
                            border.color: Theme.alpha(Theme.accent, 0.55)
                            Text {
                                anchors.centerIn: parent
                                text: button.entry.glyph || (button.entry.name || "?").charAt(0).toUpperCase()
                                color: Theme.accent
                                font.family: button.entry.glyph ? Theme.iconFontFamily : Theme.fontFamily
                                font.pixelSize: hiRes.width * 0.55
                                font.bold: !button.entry.glyph
                            }
                        }

                        IconImage {
                            visible: button.displayIcon.length > 0
                            anchors.fill: parent
                            source: button.displayIcon
                            opacity: button.running || button.hovered ? 1.0 : 0.7
                            mipmap: true
                            Behavior on opacity { enabled: button.settled; NumberAnimation { duration: Theme.animFast } }
                        }
                    }
                }
            }

            // Corner badges when any of its windows here is always on top
            // (pin, right) or sticky (∞, left).
            StateBadge {
                kind: "onTop"
                active: button.liveViews.some(v => v.onTop)
                anchors {
                    horizontalCenter: iconBox.right; horizontalCenterOffset: iconBox.width * (iconBox.scale - 1) / 2
                    verticalCenter: iconBox.top; verticalCenterOffset: 2 - iconBox.height * (iconBox.scale - 1)
                }
            }
            StateBadge {
                kind: "sticky"
                active: button.liveViews.some(v => v.sticky)
                anchors {
                    horizontalCenter: iconBox.left; horizontalCenterOffset: -iconBox.width * (iconBox.scale - 1) / 2
                    verticalCenter: iconBox.top; verticalCenterOffset: 2 - iconBox.height * (iconBox.scale - 1)
                }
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
