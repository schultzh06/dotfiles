import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "./modules" as Modules

// Workspace overview ("expo mode"), niri-overview style. Every workspace on
// this monitor is a card holding a scaled-down replica of the monitor, its
// windows (still frames, see ExpoTile) at their real position and size.
//
// Motion (all knobs in Theme.qml, "Expo animation knobs"):
// - Open: the current workspace's card starts out scaled up so its windows
//   sit exactly over the real ones, then springs down into its slot while
//   the backdrop (a slowed, dimmed copy of the aurora wallpaper sharing its
//   clock) fades in and the other cards pop in, rippling outward.
// - Close: the picked card (or the current one on Escape) springs back up
//   to fill the screen while everything else fades away; the workspace
//   switch is dispatched at the start so Hyprland's own slide finishes
//   behind the backdrop.
// - Hover/keyboard selection lifts cards and windows with springs + glows.
// - Windows can be dragged onto another card (or the trailing "+" card, a
//   new workspace) to move them there.
//
// Layouts: Theme.expoLayout "grid" (centred wrapping rows) or "column"
// (vertical stack, selected card centred, wheel/arrows scroll).
//
// Instantiated once per screen (shell.qml); toggled together via ExpoState,
// each instance animates and renders only its own monitor's workspaces.
// Keys: arrows/hjkl move between cards, Tab/Shift+Tab through a card's
// windows, Enter picks, 1-9/0 jump, Escape closes.
Item {
    id: root
    required property var screen
    readonly property string screenName: screen ? screen.name : ""
    readonly property var hyprMonitor: screen ? Hyprland.monitorFor(screen) : null
    readonly property bool columnMode: Theme.expoLayout === "column"

    // Open/close spring, 0 = the real desktop, 1 = the overview.
    // `opened` flips on once the desktop snapshot is in (see desktopShot),
    // so the zoom starts from a picture of the real screen.
    property bool opened: false
    property real progress: opened ? 1 : 0
    Behavior on progress {
        SpringAnimation {
            id: zoomAnim
            // Closing has its own stiffer, non-bouncy spring: the snapshot
            // should get out of the way of the live screen fast.
            spring: root.opened ? Theme.expoZoomSpring : Theme.expoCloseSpring
            damping: root.opened ? Theme.expoZoomDamping : Theme.expoCloseDamping
            mass: Theme.expoZoomMass
            epsilon: 0.002
        }
    }
    readonly property real p01: Math.max(0, Math.min(1, progress))
    // Window stays mapped while open or still animating closed -- but not
    // through the spring's slow settling tail: by then the overlay has
    // crossfaded away (opacity below) and the live screen should show.
    readonly property bool alive: opened || progress > Theme.expoCloseUnmapAt
    // Closing: the whole overlay crossfades to the live screen over the last
    // stretch of the zoom (the cards are a snapshot; what's under them is
    // the real, already-switched workspace).
    opacity: opened ? 1 : Math.min(1, Math.max(0, progress) / Theme.expoCloseFade)

    // Workspace whose card zooms to/from the full desktop.
    property int zoomId: -1
    property int activeId: -1
    property int selectedId: -1
    property int selectedWin: -1       // index into the selected card's windows, -1 = the card
    property bool _picked: false

    property var workspaceGroups: []
    // Hidden-window stills for this session, by address (see ExpoTile).
    property var thumbCache: ({})
    // Skip reassigning workspaceGroups when nothing changed (Dock.qml's 400ms
    // refreshToplevels() re-fires toplevels.valuesChanged constantly);
    // reassigning recreates every card and restarts every capture.
    property string _groupsSignature: ""

    readonly property real monW: screen ? screen.width : 1
    readonly property real monH: screen ? screen.height : 1
    readonly property int labelH: 26
    readonly property int labelGap: 10
    readonly property int pad: Theme.expoWorkspacePadding

    function hoverSelects() { return root.p01 > 0.5 && !root.dragTile && !root.columnMode; }
    function fade(c, a) { return Qt.rgba(c.r, c.g, c.b, c.a * a); }
    function groupIndex(id) {
        for (var i = 0; i < workspaceGroups.length; i++) if (workspaceGroups[i].id === id) return i;
        return -1;
    }
    function group(id) { var i = groupIndex(id); return i >= 0 ? workspaceGroups[i] : null; }

    function rebuildGroups() {
        // Frozen while closing: the pick's own workspace switch must not
        // recreate the cards mid-animation.
        if (!ExpoState.shown) return;
        if (!root.hyprMonitor) { root.workspaceGroups = []; return; }

        // Window geometry and the monitor's x/y are global logical px;
        // screen.width/height are logical too, and already rotated (DP-2).
        var monX = root.hyprMonitor.x;
        var monY = root.hyprMonitor.y;
        var monW = root.monW, monH = root.monH;
        var baseScale, maxPreviewWidth, minPreviewWidth;
        if (root.columnMode) {
            baseScale = (monH * Theme.expoColumnHeight) / monH;
            maxPreviewWidth = monW * 0.9 - pad * 2;
        } else {
            baseScale = Theme.expoPreviewWidth / monW;
            maxPreviewWidth = Theme.expoPreviewWidth * Theme.expoMaxWidthFactor;
        }
        minPreviewWidth = monW * baseScale;
        var previewHeight = monH * baseScale;
        var aw = root.hyprMonitor.activeWorkspace;
        root.activeId = aw ? aw.id : -1;

        var list = Hyprland.workspaces.values;
        var groups = [];
        var usedIds = {};
        for (var i = 0; i < list.length; i++) {
            var w = list[i];
            usedIds[w.id] = true;
            if (w.id <= 0 || !w.monitor || w.monitor.name !== root.screenName) continue;

            // Scrolling layout: off-screen columns have real coordinates on
            // the tape, so a card spans the monitor plus every window; it
            // widens up to maxPreviewWidth, then zooms out instead.
            var toplevels = w.toplevels.values;
            var geos = [];
            var minX = monX, minY = monY, maxX = monX + monW, maxY = monY + monH;
            for (var j = 0; j < toplevels.length; j++) {
                var geo = toplevels[j].lastIpcObject;
                if (!geo || !geo.at || !geo.size) continue;
                geos.push({ toplevel: toplevels[j], geo: geo });
                minX = Math.min(minX, geo.at[0]);
                minY = Math.min(minY, geo.at[1]);
                maxX = Math.max(maxX, geo.at[0] + geo.size[0]);
                maxY = Math.max(maxY, geo.at[1] + geo.size[1]);
            }
            var extW = maxX - minX, extH = maxY - minY;
            var previewScale = Math.min(baseScale, maxPreviewWidth / extW, previewHeight / extH);
            var previewWidth = Math.max(minPreviewWidth, extW * previewScale);
            var offX = (previewWidth - extW * previewScale) / 2;
            var offY = (previewHeight - extH * previewScale) / 2;

            var onScreen = root.hyprMonitor.activeWorkspace === w;
            var windows = [];
            for (var k = 0; k < geos.length; k++) {
                var g0 = geos[k].geo;
                windows.push({
                    // Where it sits in the monitor snapshot (local logical px).
                    shotRect: Qt.rect(g0.at[0] - monX, g0.at[1] - monY, g0.size[0], g0.size[1]),
                    // See ExpoTile.capturable: only what's on screen is in it.
                    capturable: onScreen
                        && g0.at[0] + g0.size[0] > monX + 4 && g0.at[0] < monX + monW - 4
                        && g0.at[1] + g0.size[1] > monY + 4 && g0.at[1] < monY + monH - 4,
                    toplevel: geos[k].toplevel,
                    floating: !!g0.floating,
                    x: offX + (g0.at[0] - minX) * previewScale,
                    y: offY + (g0.at[1] - minY) * previewScale,
                    width: Math.max(3, g0.size[0] * previewScale),
                    height: Math.max(3, g0.size[1] * previewScale)
                });
            }
            // Floating windows last so they draw on top, as on screen.
            windows.sort(function (a, b) { return (a.floating ? 1 : 0) - (b.floating ? 1 : 0); });

            groups.push(makeGroup(w.id, w.name || String(w.id), false, windows, previewWidth, previewHeight,
                extW > monW + 1 || extH > monH + 1,
                offX + (monX - minX) * previewScale, offY + (monY - minY) * previewScale,
                monW * previewScale, monH * previewScale));
        }
        groups.sort(function (a, b) { return a.id - b.id; });

        // Trailing "+" card: the first unused workspace id (click to open
        // it, drop a window on it to move the window there).
        var newId = 1;
        while (usedIds[newId]) newId++;
        groups.push(makeGroup(newId, "New", true, [], minPreviewWidth, previewHeight, false,
            0, 0, minPreviewWidth, previewHeight));

        var sigParts = [root.columnMode ? "c" : "g", root.activeId];
        for (var g = 0; g < groups.length; g++) {
            var grp = groups[g];
            sigParts.push(grp.id + ":" + grp.windows.map(function (win) {
                return win.toplevel + "@" + Math.round(win.x) + "," + Math.round(win.y)
                    + "," + Math.round(win.width) + "," + Math.round(win.height);
            }).join(","));
        }
        var signature = sigParts.join(";");
        if (signature === root._groupsSignature) return;
        root._groupsSignature = signature;
        root.workspaceGroups = groups;
        if (root.groupIndex(root.selectedId) < 0) root.selectedId = root.activeId;
    }

    function makeGroup(id, name, isNew, windows, pw, ph, scrolled, vx, vy, vw, vh) {
        return {
            id: id, name: name, isNew: isNew, windows: windows,
            previewWidth: pw, previewHeight: ph,
            cardWidth: pw + pad * 2,
            cardHeight: ph + pad * 2 + labelH + labelGap,
            scrolled: scrolled, viewX: vx, viewY: vy, viewWidth: vw, viewHeight: vh
        };
    }

    // Card positions (top-left, root coords, before the column scroll).
    readonly property var layout: {
        var pos = {};
        var gs = workspaceGroups;
        var sp = Theme.expoWorkspaceSpacing;
        if (columnMode) {
            var y = 0;
            for (var i = 0; i < gs.length; i++) {
                pos[gs[i].id] = { x: (width - gs[i].cardWidth) / 2, y: y, w: gs[i].cardWidth, h: gs[i].cardHeight };
                y += gs[i].cardHeight + sp;
            }
            return pos;
        }
        // Grid: bin-pack into rows that fit, centre each row and the block.
        var rows = [], cur = [], curW = 0;
        var maxW = Math.max(1, width - 160);
        for (var j = 0; j < gs.length; j++) {
            var add = gs[j].cardWidth + (cur.length ? sp : 0);
            if (cur.length && curW + add > maxW) { rows.push({ items: cur, w: curW }); cur = []; curW = 0; add = gs[j].cardWidth; }
            cur.push(gs[j]); curW += add;
        }
        if (cur.length) rows.push({ items: cur, w: curW });
        var totalH = 0;
        for (var r = 0; r < rows.length; r++) {
            var rh = 0;
            for (var q = 0; q < rows[r].items.length; q++) rh = Math.max(rh, rows[r].items[q].cardHeight);
            rows[r].h = rh;
            totalH += rh + (r ? sp : 0);
        }
        var yy = (height - totalH) / 2;
        for (var r2 = 0; r2 < rows.length; r2++) {
            var xx = (width - rows[r2].w) / 2;
            for (var q2 = 0; q2 < rows[r2].items.length; q2++) {
                var it = rows[r2].items[q2];
                pos[it.id] = { x: xx, y: yy + (rows[r2].h - it.cardHeight) / 2, w: it.cardWidth, h: it.cardHeight };
                xx += it.cardWidth + sp;
            }
            yy += rows[r2].h + sp;
        }
        return pos;
    }

    // Column mode: keep the selected card centred.
    property real scrollY: {
        if (!columnMode) return 0;
        var l = layout[selectedId];
        return l ? height / 2 - (l.y + l.h / 2) : 0;
    }
    Behavior on scrollY {
        enabled: root.progress > 0.5
        SpringAnimation { spring: Theme.expoScrollSpring; damping: Theme.expoScrollDamping; epsilon: 0.25 }
    }

    // ── Actions ─────────────────────────────────────────────────────────
    function closeTo(id) {
        if (!ExpoState.shown) return;
        root._picked = true;
        root.zoomId = groupIndex(id) >= 0 ? id : root.activeId;
        ExpoState.hide();
    }
    function pickWorkspace(id) {
        closeTo(id);
        Hyprland.dispatch("hl.dsp.focus({ workspace = " + id + " })");
    }
    function pickWindow(toplevel, wsId) {
        closeTo(wsId);
        // Scrolls an off-screen column into view, unlike activate().
        WindowFocus.focus(toplevel);
    }
    function pickSelection() {
        var g = group(selectedId);
        if (!g) return;
        if (selectedWin >= 0 && selectedWin < g.windows.length) pickWindow(g.windows[selectedWin].toplevel, g.id);
        else pickWorkspace(g.id);
    }

    // Arrow keys: nearest card in that direction (works for both layouts).
    function moveSelection(dx, dy) {
        var from = layout[selectedId];
        if (!from) { selectedId = activeId; return; }
        var cx = from.x + from.w / 2, cy = from.y + from.h / 2;
        var best = -1, bestScore = 1e9;
        for (var i = 0; i < workspaceGroups.length; i++) {
            var id = workspaceGroups[i].id;
            if (id === selectedId) continue;
            var l = layout[id];
            var vx = l.x + l.w / 2 - cx, vy = l.y + l.h / 2 - cy;
            var along = vx * dx + vy * dy;
            if (along <= 1) continue;
            var across = Math.abs(vx * dy - vy * dx);
            var score = along + across * 2;
            if (score < bestScore) { bestScore = score; best = id; }
        }
        if (best >= 0) { selectedId = best; selectedWin = -1; }
    }
    function cycleWindow(step) {
        var g = group(selectedId);
        if (!g || !g.windows.length) return;
        var n = g.windows.length;
        selectedWin = selectedWin < 0 ? (step > 0 ? 0 : n - 1) : (selectedWin + step + n) % n;
    }
    function stepCard(step) {
        var i = groupIndex(selectedId);
        var j = Math.max(0, Math.min(workspaceGroups.length - 1, i + step));
        if (j !== i) { selectedId = workspaceGroups[j].id; selectedWin = -1; }
    }

    // ── Drag & drop ─────────────────────────────────────────────────────
    property var dragTile: null
    property var dragToplevel: null
    property int dragFromId: -1
    property int dropId: -1
    property point dragGrab: Qt.point(0, 0)

    function cardAt(x, y) {
        for (var i = 0; i < cards.count; i++) {
            var c = cards.itemAt(i);
            if (!c) continue;
            var p = c.frameItem.mapFromItem(root, x, y);
            if (p.x >= 0 && p.y >= 0 && p.x <= c.frameItem.width && p.y <= c.frameItem.height) return c.modelData.id;
        }
        return -1;
    }
    function dragStart(tile, toplevel, fromId, x, y) {
        var tl = tile.mapToItem(root, 0, 0);
        dragGrab = Qt.point(x - tl.x, y - tl.y);
        ghost.width = tile.width;
        ghost.height = tile.height;
        ghost.x = tl.x;
        ghost.y = tl.y;
        ghost.homeX = tl.x;
        ghost.homeY = tl.y;
        ghost.scale = 1;
        ghost.opacity = 1;
        dragTile = tile;
        dragToplevel = toplevel;
        dragFromId = fromId;
        tile.dragging = true;
    }
    function dragMove(x, y) {
        ghost.x = x - dragGrab.x;
        ghost.y = y - dragGrab.y;
        var id = cardAt(x, y);
        dropId = id === dragFromId ? -1 : id;
    }
    function dragEnd(x, y) {
        var target = dropId;
        dropId = -1;
        if (target >= 0 && dragToplevel && dragToplevel.address) {
            var addr = String(dragToplevel.address);
            if (addr.indexOf("0x") !== 0) addr = "0x" + addr;
            Hyprland.dispatch("hl.dsp.window.move({ workspace = " + target
                + ", window = \"address:" + addr + "\", follow = false })");
            // Land: fly into the target card's centre, shrinking and fading.
            var c = cards.itemAt(groupIndex(target));
            var p = c ? c.frameItem.mapToItem(root, c.frameItem.width / 2, c.frameItem.height / 2) : Qt.point(x, y);
            ghost.land(p.x - ghost.width / 2, p.y - ghost.height / 2);
            refreshAfterMove.restart();
        } else {
            ghost.home();
        }
    }
    function dragFinish() {
        if (dragTile) dragTile.dragging = false;
        dragTile = null;
        dragToplevel = null;
        dragFromId = -1;
    }
    Timer {
        id: refreshAfterMove
        interval: 150
        onTriggered: { Hyprland.refreshWorkspaces(); Hyprland.refreshToplevels(); rebuildLater.restart(); }
    }
    Timer { id: rebuildLater; interval: 120; onTriggered: root.rebuildGroups() }

    // ── Wiring ──────────────────────────────────────────────────────────
    Connections { target: Hyprland.toplevels; function onValuesChanged() { root.rebuildGroups(); } }
    Connections { target: Hyprland.workspaces; function onValuesChanged() { root.rebuildGroups(); } }
    Connections { target: Hyprland.monitors; function onValuesChanged() { root.rebuildGroups(); } }

    // Lets Keys.onPressed receive events (the window only gets OnDemand
    // keyboard focus; something inside still needs QML active focus).
    focus: true

    Connections {
        target: ExpoState
        function onShownChanged() {
            if (ExpoState.shown) {
                root._picked = false;
                root.dropId = -1;
                root._groupsSignature = "";
                root.rebuildGroups();
                root.zoomId = root.activeId;
                root.selectedId = root.activeId;
                root.selectedWin = -1;
                // Snapshot the monitor first (the overview isn't mapped yet,
                // so it isn't in the picture), then open.
                desktopShot.captureSource = null;
                desktopShot.captureSource = root.screen;
                shotTimeout.restart();
            } else {
                shotTimeout.stop();
                root.opened = false;
                if (!root._picked) root.zoomId = root.activeId;
                if (root.dragTile) { ghost.opacity = 0; root.dragFinish(); }
            }
        }
    }
    // One still capture of the whole monitor, taken right before opening.
    // Window previews are crops of it (ExpoTile.shot): output capture isn't
    // tied to any window, so a window closing can't hit the Quickshell /
    // Hyprland toplevel-export bug (pending frame + window closes =
    // "invalid object" protocol error = the shell gets disconnected).
    // Hidden from the scene (hideSource on every crop); only sampled.
    Item {
        id: desktopShotHolder
        width: root.monW
        height: root.monH
        ScreencopyView {
            id: desktopShot
            anchors.fill: parent
            paintCursor: false
            onHasContentChanged: if (hasContent && ExpoState.shown && !root.opened) root.beginOpen()
        }
    }
    ShaderEffectSource { sourceItem: desktopShotHolder; hideSource: true; width: 0; height: 0 }
    Timer {
        id: shotTimeout
        interval: 150
        onTriggered: if (ExpoState.shown && !root.opened) root.beginOpen()
    }
    function beginOpen() {
        shotTimeout.stop();
        root.opened = true;
        root.forceActiveFocus();
    }

    // Tear every tile (and its capture) down once the close animation is
    // done -- a cached tile holding a capture source for a window that
    // later closes crashed the shell before (Wayland protocol error).
    onAliveChanged: {
        if (!alive) {
            root._groupsSignature = "";
            root.workspaceGroups = [];
            root.thumbCache = ({});
        }
    }

    Keys.onPressed: (event) => {
        var k = event.key;
        if (k === Qt.Key_Escape) ExpoState.hide();
        else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) pickSelection();
        else if (k === Qt.Key_Left || k === Qt.Key_H) moveSelection(-1, 0);
        else if (k === Qt.Key_Right || k === Qt.Key_L) moveSelection(1, 0);
        else if (k === Qt.Key_Up || k === Qt.Key_K) moveSelection(0, -1);
        else if (k === Qt.Key_Down || k === Qt.Key_J) moveSelection(0, 1);
        else if (k === Qt.Key_Backtab || (k === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) cycleWindow(-1);
        else if (k === Qt.Key_Tab) cycleWindow(1);
        else if (k >= Qt.Key_0 && k <= Qt.Key_9) pickWorkspace(k === Qt.Key_0 ? 10 : k - Qt.Key_0);
        else return;
        event.accepted = true;
    }

    // ── Backdrop ────────────────────────────────────────────────────────
    Item {
        id: backdrop
        anchors.fill: parent
        // Fully in by the halfway point, so the real windows behind the
        // shrinking card are gone quickly.
        opacity: Math.min(1, root.p01 * 2)

        Loader {
            anchors.fill: parent
            active: Theme.shaderWallpaper
            sourceComponent: Modules.Wallpaper {
                syncKey: root.screenName
                speed: Theme.expoWallpaperSpeed
                running: WallpaperState.animate && root.alive
                // Zooms back from slightly close as the overview opens.
                scale: Theme.expoBackdropZoom + (1 - Theme.expoBackdropZoom) * root.p01
            }
        }
        Rectangle {
            anchors.fill: parent
            color: Theme.alpha(Theme.crust, Theme.shaderWallpaper ? Theme.expoBackdropDim : Theme.expoScrimAlpha)
        }
        MouseArea {
            anchors.fill: parent
            onClicked: ExpoState.hide()
            onWheel: (w) => { if (root.columnMode) root.stepCard(w.angleDelta.y > 0 ? -1 : 1); }
        }
    }

    // ── Cards ───────────────────────────────────────────────────────────
    Repeater {
        id: cards
        model: root.workspaceGroups
        delegate: Item {
            id: card
            required property var modelData
            required property int index
            readonly property alias frameItem: frame
            readonly property bool isZoom: modelData.id === root.zoomId
            readonly property bool isActive: modelData.id === root.activeId
            readonly property bool selected: modelData.id === root.selectedId && root.p01 > 0.5
            readonly property bool dropTarget: modelData.id === root.dropId
            readonly property var slot: root.layout[modelData.id] || ({ x: 0, y: 0 })
            readonly property real gx: slot.x
            readonly property real gy: slot.y + root.scrollY

            // Zoom: scaled so the card's monitor viewport covers the screen.
            readonly property real fullScale: root.monW / modelData.viewWidth
            readonly property real fx: -(root.pad + modelData.viewX) * fullScale
            readonly property real fy: -(root.labelH + root.labelGap + root.pad + modelData.viewY) * fullScale
            readonly property real t: isZoom ? Math.max(0, root.progress) : 1
            readonly property real chrome: isZoom ? root.p01 : 1

            width: modelData.cardWidth
            height: modelData.cardHeight
            x: fx + (gx - fx) * t
            y: fy + (gy - fy) * t
            scale: fullScale + (1 - fullScale) * t
            transformOrigin: Item.TopLeft
            z: isZoom ? 10 : (selected ? 2 : 0)

            // Pop-in for the other cards, staggered outward from the zoom card.
            property real appear: 0
            Behavior on appear {
                id: appearBehavior
                SpringAnimation { spring: Theme.expoCardSpring; damping: Theme.expoCardDamping; epsilon: 0.002 }
            }
            Timer {
                id: appearTimer
                interval: Math.abs(card.index - root.groupIndex(root.zoomId)) * Theme.expoStagger
                onTriggered: card.appear = 1
            }
            Component.onCompleted: {
                // Created mid-session (rebuild after a drop): just be there.
                if (root.opened) { appearBehavior.enabled = false; appear = 1; appearBehavior.enabled = true; }
            }
            Connections {
                target: root
                function onOpenedChanged() {
                    if (root.opened) appearTimer.start();
                    else { appearTimer.stop(); card.appear = 0; }
                }
            }
            readonly property real a01: Math.max(0, Math.min(1.2, appear))
            opacity: isZoom ? 1 : Math.min(1, a01)

            property real hoverLift: (selected || dropTarget) ? Theme.expoCardHoverScale : 1
            Behavior on hoverLift { SpringAnimation { spring: Theme.expoHoverSpring; damping: Theme.expoHoverDamping; epsilon: 0.0005 } }

            Item {
                id: body
                anchors.fill: parent
                transform: [
                    Scale {
                        origin.x: body.width / 2
                        origin.y: body.height / 2
                        readonly property real s: (card.isZoom ? 1 : Theme.expoCardFromScale + (1 - Theme.expoCardFromScale) * card.a01) * card.hoverLift
                        xScale: s
                        yScale: s
                    },
                    Translate { y: card.isZoom ? 0 : (1 - Math.min(1, card.a01)) * Theme.expoCardRise }
                ]

                // Label pill.
                Rectangle {
                    id: label
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(cardLabel.implicitWidth + 24, card.width)
                    height: root.labelH
                    radius: height / 2
                    opacity: card.chrome
                    color: card.isActive ? Theme.accent
                        : card.selected ? Theme.alpha(Theme.accent, 0.25)
                        : Theme.alpha(Theme.surface0, 0.85)
                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                    Text {
                        id: cardLabel
                        anchors.centerIn: parent
                        width: card.width - 24
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: card.modelData.isNew ? "+  New workspace" : card.modelData.name
                        color: card.isActive ? Theme.base : (card.selected ? Theme.text : Theme.subtext1)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.bold: card.isActive || card.selected
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.pickWorkspace(card.modelData.id)
                    }
                }

                // Glow behind the frame: selected, or a drop target.
                RectangularShadow {
                    anchors.fill: frame
                    radius: frame.radius
                    blur: Theme.expoGlowBlur
                    color: Theme.alpha(Theme.accent, Theme.expoGlowAlpha * (card.dropTarget ? 1.4 : 1))
                    opacity: (card.selected && root.selectedWin < 0) || card.dropTarget ? card.chrome : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }
                }

                Rectangle {
                    id: frame
                    y: root.labelH + root.labelGap
                    width: card.width
                    height: card.height - y
                    radius: 12
                    color: Theme.alpha(Theme.mantle, 0.85 * card.chrome)
                    border.width: card.dropTarget ? 3 : ((card.selected || card.isActive) ? 2 : 1)
                    // Faded with chrome: no border while zoomed to the desktop.
                    border.color: root.fade(card.dropTarget || card.selected ? Theme.accent
                        : card.isActive ? Theme.alpha(Theme.accent, 0.6)
                        : Theme.alpha(Theme.subtext0, card.modelData.isNew ? 0.4 : 0.2), card.chrome)
                    Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        // Grid only: in column mode selecting scrolls the stack, which would
                        // slide another card under a still cursor and select that (loop).
                        onContainsMouseChanged: if (containsMouse && root.hoverSelects()) { root.selectedId = card.modelData.id; root.selectedWin = -1; }
                        onClicked: root.pickWorkspace(card.modelData.id)
                        onWheel: (w) => { if (root.columnMode) root.stepCard(w.angleDelta.y > 0 ? -1 : 1); }
                    }

                    Text {
                        visible: card.modelData.isNew
                        anchors.centerIn: parent
                        text: "+"
                        color: card.selected || card.dropTarget ? Theme.accent : Theme.overlay0
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.min(64, parent.height * 0.4)
                        font.weight: Font.Light
                    }

                    // The mini-desktop: windows at their real coordinates.
                    Item {
                        id: desktop
                        anchors.centerIn: parent
                        width: card.modelData.previewWidth
                        height: card.modelData.previewHeight
                        // Unclipped while zooming, so nothing pops at the edges.
                        clip: card.chrome > 0.98 && !card.isZoom

                        Repeater {
                            model: card.modelData.windows
                            delegate: Modules.ExpoTile {
                                id: tileItem
                                required property var modelData
                                required property int index
                                x: modelData.x
                                y: modelData.y
                                width: modelData.width
                                height: modelData.height
                                toplevel: modelData.toplevel
                                alive: root.alive
                                capturable: modelData.capturable
                                thumbCache: root.thumbCache
                                // At open: right away. Mid-session (a rebuild):
                                // new windows wait, so a closing one is never captured.
                                captureDelay: root.opened ? 400 : 0
                                shot: desktopShotHolder
                                shotRect: modelData.shotRect
                                zoom: card.scale
                                chrome: card.chrome
                                selected: card.modelData.id === root.selectedId && index === root.selectedWin && root.p01 > 0.5
                                dragSpace: root
                                onPicked: root.pickWindow(modelData.toplevel, card.modelData.id)
                                onHoverChanged: (on) => {
                                    if (on && root.p01 > 0.5 && !root.dragTile
                                        && (!root.columnMode || card.modelData.id === root.selectedId)) { root.selectedId = card.modelData.id; root.selectedWin = index; }
                                }
                                onDragStarted: (x, y) => root.dragStart(tileItem, modelData.toplevel, card.modelData.id, x, y)
                                onDragMoved: (x, y) => root.dragMove(x, y)
                                onDragEnded: (x, y) => root.dragEnd(x, y)
                            }
                        }

                        // Viewport marker: the slice of a scrolled tape on screen.
                        Rectangle {
                            visible: card.modelData.scrolled
                            x: card.modelData.viewX
                            y: card.modelData.viewY
                            width: card.modelData.viewWidth
                            height: card.modelData.viewHeight
                            radius: 4
                            color: "transparent"
                            opacity: card.chrome
                            border.width: 1
                            border.color: Theme.alpha(Theme.accent, card.isActive ? 0.7 : 0.4)
                        }

                        Text {
                            visible: !card.modelData.isNew && card.modelData.windows.length === 0
                            anchors.centerIn: parent
                            text: "Empty"
                            opacity: card.chrome
                            color: Theme.overlay0
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                        }
                    }
                }
            }
        }
    }

    // ── Dragged-window ghost ────────────────────────────────────────────
    Item {
        id: ghost
        visible: root.dragTile !== null
        z: 100
        property real homeX: 0
        property real homeY: 0
        transformOrigin: Item.Center

        function land(tx, ty) {
            homeAnim.stop();
            landX.to = tx; landY.to = ty;
            landAnim.start();
        }
        function home() {
            landAnim.stop();
            homeX2.to = homeX; homeY2.to = homeY;
            homeAnim.start();
        }

        RectangularShadow {
            anchors.fill: ghostShot
            radius: Theme.expoTileRadius
            blur: Theme.expoGlowBlur
            color: Theme.alpha(root.dropId >= 0 ? Theme.accent : Theme.crust, 0.7)
        }
        ShaderEffectSource {
            id: ghostShot
            anchors.fill: parent
            anchors.margins: -parent.width * 0.04
            sourceItem: root.dragTile ? root.dragTile.frameItem : null
            live: true
            hideSource: false
            smooth: true
        }
        Rectangle {
            anchors.fill: ghostShot
            radius: Theme.expoTileRadius
            color: "transparent"
            border.width: 2
            border.color: Theme.accent
        }

        ParallelAnimation {
            id: landAnim
            NumberAnimation { id: landX; target: ghost; property: "x"; duration: 280; easing.type: Easing.OutCubic }
            NumberAnimation { id: landY; target: ghost; property: "y"; duration: 280; easing.type: Easing.OutCubic }
            NumberAnimation { target: ghost; property: "scale"; to: 0.3; duration: 280; easing.type: Easing.InCubic }
            NumberAnimation { target: ghost; property: "opacity"; to: 0; duration: 280; easing.type: Easing.InCubic }
            onFinished: root.dragFinish()
        }
        ParallelAnimation {
            id: homeAnim
            SpringAnimation { id: homeX2; target: ghost; property: "x"; spring: Theme.expoHoverSpring; damping: Theme.expoHoverDamping; epsilon: 0.5 }
            SpringAnimation { id: homeY2; target: ghost; property: "y"; spring: Theme.expoHoverSpring; damping: Theme.expoHoverDamping; epsilon: 0.5 }
            onFinished: root.dragFinish()
        }
    }
}
