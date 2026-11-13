import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import Quickshell.Hyprland
import "../"

// One window inside an Expo workspace card, positioned and sized by the
// caller (Expo.qml) to match the window's real scaled-down on-screen
// geometry. Hover (or keyboard selection) lifts it with a spring, an accent
// glow and its title; dragging it out emits drag* signals that Expo.qml
// turns into a floating ghost you can drop on another workspace.
//
// Preview:
// - On screen when the overview opened (`capturable`): a crop of Expo's
//   one-shot monitor snapshot (`shot`, `shotRect`).
// - Anything else (other workspaces, off-screen columns, special): one
//   per-window still capture, copied straight into an image
//   (grabToImage) and then released (`released`), so nothing holds a
//   capture of the window afterwards.
// Why the care (hyprland-toplevel-export, confirmed with WAYLAND_DEBUG on
// 2026-11-11): if a capture is *requested* while its window is closing,
// Hyprland drops the frame when the window goes, Quickshell then destroys
// it again -> "invalid object" protocol error -> the whole shell is
// disconnected. The trigger is Expo rebuilding its cards on the very
// window-list change a close causes, while the closing window is still
// listed. So: each window is captured once per overview session and cached
// (Expo.thumbCache, by address), rebuilt tiles reuse the cache, and windows
// that appear mid-session are captured only after `captureDelay`, if still
// listed. Never use `live: true` (a frame is always pending).
Item {
    id: tile
    required property var toplevel
    // Expo.alive: the overview is mapped (open, or still animating closed).
    // Nothing here holds a capture source outside that.
    property bool alive: false
    // Was on screen when the snapshot was taken (Expo.qml).
    property bool capturable: false
    property Item shot: null
    property rect shotRect
    // Hidden windows: the grabbed still (ItemGrabResult, kept alive here).
    property var thumb: null
    property bool released: false
    // Shared per-session cache (Expo.thumbCache) and the delay before
    // capturing a window that showed up while the overview was open.
    property var thumbCache: null
    property int captureDelay: 0
    property bool captureArmed: false
    readonly property string address: (toplevel && toplevel.address) ? String(toplevel.address) : ""

    Component.onCompleted: {
        if (capturable) return;
        if (thumbCache && address && thumbCache[address]) {
            thumb = thumbCache[address];
            released = true;
        } else if (captureDelay > 0) {
            armTimer.start();
        } else {
            captureArmed = true;
        }
    }
    Timer {
        id: armTimer
        interval: tile.captureDelay
        onTriggered: {
            // Only if the window still exists (not closing).
            if (tile.toplevel && Hyprland.toplevels.values.indexOf(tile.toplevel) >= 0) tile.captureArmed = true;
        }
    }
    // The card's current on-screen scale (6x or so while zoomed to the full
    // desktop, 1 in the overview): radii/borders divide by it so they look
    // the same on screen at every zoom.
    property real zoom: 1
    // 0..1 -- borders, glow and titles fade in with the overview.
    property real chrome: 1
    property bool selected: false
    property bool dragging: false
    // Item whose coordinate space drag positions are reported in.
    property Item dragSpace: null

    signal picked()
    signal hoverChanged(bool on)
    signal dragStarted(real x, real y)
    signal dragMoved(real x, real y)
    signal dragEnded(real x, real y)

    readonly property alias frameItem: frame
    readonly property bool hot: (mouse.containsMouse || selected) && chrome > 0.5 && !dragging
    // `toplevel` can go null out from under a live delegate while it's being
    // removed after a rebuild.
    readonly property string title: (tile.toplevel && tile.toplevel.title) || ""
    readonly property string appId: {
        var t = tile.toplevel;
        if (!t) return "";
        var c = (t.wayland && t.wayland.appId) ? t.wayland.appId : ((t.lastIpcObject && t.lastIpcObject.class) || "");
        return /^(kitty|fastfetch|yazi|clipse|btop)-float$/i.test(c) ? "kitty" : c;
    }
    readonly property string iconSource: {
        if (!appId) return "";
        var entry = DesktopEntries.byId(appId + ".desktop") || DesktopEntries.heuristicLookup(appId);
        return Quickshell.iconPath((entry && entry.icon) ? entry.icon : appId, "application-x-executable");
    }

    z: hot ? 2 : 0
    opacity: dragging ? 0.25 : 1
    Behavior on opacity { NumberAnimation { duration: Theme.animFast } }

    // Lift: scale about the centre, springy.
    property real lift: hot ? Theme.expoTileHoverScale : 1
    Behavior on lift { SpringAnimation { spring: Theme.expoHoverSpring; damping: Theme.expoHoverDamping; epsilon: 0.001 } }
    transform: Scale {
        origin.x: tile.width / 2
        origin.y: tile.height / 2
        xScale: tile.lift
        yScale: tile.lift
    }

    property bool _grabbing: false
    // Needs the overview's window mapped (grabToImage renders through it).
    function tryGrab() {
        var v = capLoader.item;
        if (!v || !v.hasContent || !tile.alive || _grabbing || released) return;
        _grabbing = true;
        var ok = v.grabToImage(function (r) {
            tile.thumb = r;
            if (tile.thumbCache && tile.address) tile.thumbCache[tile.address] = r;
            tile.released = true;   // drops the ScreencopyView -> capture gone
        }, Qt.size(v.sourceSize.width, v.sourceSize.height));
        if (!ok) { _grabbing = false; tile.released = true; }
    }
    onAliveChanged: tryGrab()

    RectangularShadow {
        anchors.fill: frame
        radius: frame.radius
        blur: Theme.expoGlowBlur / tile.zoom
        spread: 0
        color: Theme.alpha(Theme.accent, Theme.expoGlowAlpha)
        opacity: tile.hot ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }
    }

    Rectangle {
        id: frame
        anchors.fill: parent
        radius: Theme.expoTileRadius / tile.zoom
        clip: true
        color: Theme.alpha(Theme.surface0, tile.chrome)

        ShaderEffectSource {
            id: shot
            readonly property bool hasContent: tile.capturable && tile.alive && tile.shot !== null
            visible: hasContent
            anchors.fill: parent
            sourceItem: hasContent ? tile.shot : null
            sourceRect: tile.shotRect
            hideSource: true
            smooth: true
        }

        // Hidden windows: one capture, grabbed into an image, then released.
        Loader {
            id: capLoader
            active: tile.captureArmed && !tile.capturable && !tile.released && !!(tile.toplevel && tile.toplevel.wayland)
            sourceComponent: ScreencopyView {
                captureSource: tile.toplevel ? tile.toplevel.wayland : null
                paintCursor: false
                // Shown (scaled into the tile) until the grab replaces it.
                width: hasContent ? sourceSize.width : tile.width
                height: hasContent ? sourceSize.height : tile.height
                scale: hasContent ? Math.min(tile.width / sourceSize.width, tile.height / sourceSize.height) : 1
                transformOrigin: Item.TopLeft
                visible: hasContent
                onHasContentChanged: tile.tryGrab()
            }
        }
        Image {
            id: thumbImage
            visible: !shot.hasContent && tile.thumb !== null
            anchors.fill: parent
            source: tile.thumb ? tile.thumb.url : ""
            fillMode: Image.Stretch
            smooth: true
            mipmap: true
        }

        IconImage {
            visible: !shot.hasContent && !thumbImage.visible && tile.height > 16
            opacity: tile.chrome
            anchors.centerIn: parent
            implicitSize: Math.max(12, Math.min(48, Math.min(tile.width, tile.height) * 0.45))
            source: tile.iconSource
        }
    }

    // Border: faint at rest, accent when hot; gone while zoomed to the desktop.
    Rectangle {
        anchors.fill: parent
        radius: frame.radius
        color: "transparent"
        opacity: tile.chrome
        border.width: (tile.hot ? 2 : 1) / tile.zoom
        border.color: tile.hot ? Theme.accent : Theme.alpha(Theme.crust, 0.6)
        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
    }

    // Title pill, only while hot -- floats over the bottom of the window.
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 6
        width: Math.min(titleText.implicitWidth + 16, tile.width - 8)
        height: 20
        radius: 10
        color: Theme.alpha(Theme.crust, 0.85)
        border.width: 1
        border.color: Theme.alpha(Theme.accent, 0.5)
        visible: opacity > 0 && tile.width > 50
        opacity: tile.hot ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }

        Text {
            id: titleText
            anchors.centerIn: parent
            width: parent.width - 16
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: tile.title
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: 11
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: tile.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
        property point pressPos
        property bool moved: false
        property bool wasDrag: false

        function rootPos(m) {
            var p = mouse.mapToItem(tile.dragSpace, m.x, m.y);
            return p;
        }

        onContainsMouseChanged: {
            tile.hoverChanged(containsMouse);
        }
        onPressed: (m) => { pressPos = Qt.point(m.x, m.y); moved = false; wasDrag = false; }
        onPositionChanged: (m) => {
            if (!pressed || !tile.dragSpace) return;
            var p = rootPos(m);
            if (!moved) {
                // Thresholds are in screen px; local coords are scaled by zoom.
                var dx = (m.x - pressPos.x) * tile.zoom, dy = (m.y - pressPos.y) * tile.zoom;
                if (Math.sqrt(dx * dx + dy * dy) < Theme.expoDragThreshold) return;
                moved = true;
                wasDrag = true;
                tile.dragStarted(p.x, p.y);
            }
            tile.dragMoved(p.x, p.y);
        }
        onReleased: (m) => {
            if (moved) {
                var p = rootPos(m);
                moved = false;
                tile.dragEnded(p.x, p.y);
            }
        }
        onClicked: if (!wasDrag) tile.picked()
    }
}
