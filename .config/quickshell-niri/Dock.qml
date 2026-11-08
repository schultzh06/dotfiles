import QtQuick
import Quickshell
import Quickshell.Wayland
import "./modules" as Modules

// macOS-style dock: pinned apps + running apps, icon magnification that
// follows the cursor, and auto-hide that only kicks in once a window on the
// active workspace actually overlaps the dock's footprint (matching real
// macOS behavior, not a dumb always-hidden panel).
//
// Instantiated once per screen (see shell.qml) -- pinned state lives in the
// DockPins singleton so every monitor's dock stays in sync.
Item {
    id: root
    required property var screen
    readonly property string screenName: screen ? screen.name : ""

    property alias maskItem: restArea
    // Always part of the input region (shell.qml unions it with restArea):
    // the bottom-edge reveal strip, fixed in place.
    property alias stripItem: revealStrip

    property var dockEntries: []
    // Signature of the last-committed dockEntries, so rebuildEntries()
    // below can skip reassigning it when nothing actually changed --
    // reassigning tears down and recreates every DockIcon delegate (a
    // plain JS-array model gets no finer-grained diffing), which would
    // silently invalidate previewAnchorItem/contextMenuAnchorItem (both
    // hold a reference to a specific delegate instance) on every 400ms
    // poll tick even when the dock's contents hadn't actually changed.
    property string _entriesSignature: ""
    property real trackMouseX: -1
    property bool hoveredZone: false
    property bool windowOverlaps: false
    // Grace period after the cursor leaves: keeps the dock up for a beat
    // instead of hiding the instant the mouse strays off it.
    property bool pendingHide: false
    // The right-click menu and hover preview are separate popup windows --
    // moving onto either takes the cursor out of the dock's own hit area
    // (hoveredZone would go false), so keep the dock up unconditionally
    // the whole time either is open rather than letting it hide out from
    // under them.
    readonly property bool shown: hoveredZone || !windowOverlaps || pendingHide || contextMenuEntry !== null || previewEntry !== null

    Timer {
        id: hideGraceTimer
        interval: 250
        onTriggered: root.pendingHide = false
    }
    onHoveredZoneChanged: {
        if (hoveredZone) {
            hideGraceTimer.stop();
            root.pendingHide = false;
        } else if (root.windowOverlaps) {
            root.pendingHide = true;
            hideGraceTimer.restart();
        }
    }

    property var contextMenuEntry: null
    property var contextMenuAnchorItem: null
    // Tracked separately by index (not just via contextMenuAnchorItem)
    // because it's what drives forcing that one icon to full magnification
    // while its menu is open -- see magnifyFor() -- so the user can always
    // tell which icon the open menu belongs to, even after the cursor has
    // moved off the dock entirely and onto the menu itself.
    property int contextMenuIndex: -1

    function closeMenu() {
        root.contextMenuEntry = null;
        root.contextMenuAnchorItem = null;
        root.contextMenuIndex = -1;
    }

    // Hover preview: shows a strip of live per-window thumbnails before
    // you click, for apps with open windows.
    //
    // hoveredIconIndex is the raw, live "which icon is the cursor over
    // right now" (-1 if none), updated unconditionally from every
    // onEntered/onPositionChanged -- QML's property system already
    // no-ops a reassignment to the same value, so there's no need to
    // hand-roll an "did it actually change" check here (an earlier
    // version did that manually and was the actual bug: it compared
    // against its own not-yet-updated value in a way that could get
    // stuck, so hovering a second icon after the first successful
    // preview silently stopped re-triggering anything).
    //
    // settledIconIndex only catches up to hoveredIconIndex after it's
    // held still for a beat (see the two timers below), and previewEntry/
    // previewAnchorItem are plain derived bindings off settledIconIndex --
    // not imperatively assigned anywhere -- so they can never go stale or
    // get stuck: they always reflect whatever settledIconIndex currently
    // is, recomputed automatically.
    property int hoveredIconIndex: -1
    property int settledIconIndex: -1
    // Reference count, not a plain bool: the popup's background area and
    // each card's own MouseArea overlap (a card sits on top of the
    // background), so moving from the background onto a card delivers
    // the new area's enter and the old one's exit as two independent
    // events with no guaranteed order. With a plain "last write wins"
    // bool, whichever happened to arrive second decided the outcome --
    // observed in practice as enter-then-exit, which left it stuck on
    // "not hovered" while the cursor was still very much on the popup,
    // and the close timer fired out from under it. A count that every
    // area increments/decrements nets out to the same right answer
    // (still > 0) regardless of which order the two events land in.
    property int previewPopupHoverCount: 0
    readonly property bool previewPopupHovered: previewPopupHoverCount > 0

    readonly property var settledIcon: root.settledIconIndex >= 0 ? iconRepeater.itemAt(root.settledIconIndex) : null
    readonly property var previewEntry: {
        // Hover previews switched off via Theme (code kept intact) --
        // flip Theme.dockPreviewsEnabled back to true to restore them.
        if (!Theme.dockPreviewsEnabled) return null;
        var icon = root.settledIcon;
        if (!icon || !icon.entry || icon.entry.isLauncher || icon.toplevels.length === 0) return null;
        return icon.entry;
    }
    readonly property var previewAnchorItem: root.previewEntry ? root.settledIcon : null

    function closePreview() {
        previewShowTimer.stop();
        previewHideTimer.stop();
        root.hoveredIconIndex = -1;
        root.settledIconIndex = -1;
        root.previewPopupHoverCount = 0;
    }

    // Called by DockPreview.qml's own hover areas (background + each
    // card) so moving the cursor from the icon up onto the popup (which
    // briefly leaves the dock's restArea) doesn't get treated as "the
    // user looked away".
    function notePreviewHover(hovered) {
        root.previewPopupHoverCount = Math.max(0, root.previewPopupHoverCount + (hovered ? 1 : -1));
        if (root.previewPopupHovered) previewHideTimer.stop();
        else if (root.hoveredIconIndex < 0) previewHideTimer.restart();
    }

    Timer {
        id: previewShowTimer
        interval: 450
        onTriggered: root.settledIconIndex = root.hoveredIconIndex
    }
    Timer {
        id: previewHideTimer
        interval: 300
        onTriggered: root.settledIconIndex = -1
    }
    onHoveredIconIndexChanged: {
        previewShowTimer.stop();
        previewHideTimer.stop();
        if (hoveredIconIndex >= 0) {
            // Switching straight from one icon to another while a preview
            // is already up should feel like browsing, not like opening a
            // fresh preview each time -- only the very first trigger (from
            // no preview at all) needs the settle delay, so scrubbing
            // across icons on the way to one you actually want doesn't
            // flash a preview for each one along the way.
            if (root.settledIconIndex >= 0) root.settledIconIndex = hoveredIconIndex;
            else previewShowTimer.restart();
        } else if (!root.previewPopupHovered) {
            previewHideTimer.restart();
        }
    }

    // Shared by the click handler and hover tracking below: exact
    // geometry hit-test against each icon's real current position (not a
    // fixed resting-grid formula -- see onClicked's own comment for why
    // that matters once any icon is magnified).
    function iconIndexAt(x, y) {
        var pt = mouseArea.mapToItem(iconRow, x, y);
        for (var i = 0; i < iconRepeater.count; i++) {
            var candidate = iconRepeater.itemAt(i);
            if (candidate && pt.x >= candidate.x && pt.x < candidate.x + candidate.width)
                return candidate.entry && candidate.entry.isSeparator ? -1 : i;
        }
        return -1;
    }

    function desktopEntryFor(id) {
        return DesktopEntries.byId(id + ".desktop")
            || DesktopEntries.heuristicLookup(id)
            || null;
    }

    function pinApp(appIdKey) { DockPins.pin(appIdKey); }
    function unpinApp(pinId) { DockPins.unpin(pinId); }

    // Some windows share a class with others that conceptually belong to a
    // different group, or vice versa:
    // - "kitty-float" (mod+shift+Q, a plain floating terminal) and
    //   "fastfetch-float" (the startup fastfetch scratchpad terminal --
    //   see niri/config.kdl's spawn-at-startup) should just fold into
    //   the regular kitty group, not get their own icon -- they're still
    //   just a kitty window as far as the dock is concerned.
    // - Yazi run inside any kitty variant sets its window title to
    //   "Yazi: <path>" regardless of class -- catch that and group it with
    //   the dedicated Yazi entry even when it wasn't launched via the
    //   yazi-float keybind.
    function effectiveGroupKey(rawClass, title) {
        var c = (rawClass || "").toLowerCase();
        var isYazi = title && /^yazi:/i.test(title);
        if (isYazi && (c === "kitty" || c === "kitty-float" || c === "yazi-float")) return "yazi-float";
        if (c === "kitty-float" || c === "fastfetch-float") return "kitty";
        // Bitwarden's Brave extension window: the dock pin launches it via
        // --app=chrome-extension://.../popup/index.html (which gets its own
        // URL-derived class), while the extension's own pop-out uses the
        // plain extension-ID class. Fold both into one group.
        if (c.indexOf("brave-nngceckbapebfimnlniiiahkandclblb") === 0) return "brave-nngceckbapebfimnlniiiahkandclblb-default";
        return c;
    }

    function rebuildEntries() {
        var running = {};
        // wlr-foreign-toplevel windows (Quickshell.Wayland Toplevel):
        // compositor-agnostic, and activate()/close() work on niri.
        var list = ToplevelManager.toplevels.values;
        for (var i = 0; i < list.length; i++) {
            var t = list[i];
            var rawClass = t.appId || "";
            if (!rawClass) continue;
            var key = root.effectiveGroupKey(rawClass, t.title);
            if (!key) continue;
            if (!running[key]) running[key] = [];
            running[key].push(t);
        }

        var pinnedApps = DockPins.pinnedApps;
        var entries = [];
        // Pins marked `trailing` (e.g. the clipboard) go in the utility
        // section after the separator, next to the launcher, instead of
        // with the regular apps.
        var trailing = [];
        // Permanent launcher icon (last slot, after the utility pins) -- not a real app, never
        // has toplevels, so it rides the existing DockIcon/click machinery
        // for free (running is always false, so primaryAction() already
        // falls through to launchNew(), which already knows how to run
        // execCommand). isLauncher just tells the click handler and the
        // context menu to leave it alone. Reuses the exact toggle command
        // niri/config.kdl's Mod+R bind uses, so behavior matches.
        var launcher = {
            pinned: false,
            pinId: null,
            isLauncher: true,
            desktopEntry: null,
            name: "Application Launcher",
            icon: "icons/arch.svg",
            appIdKey: "__launcher__",
            execCommand: Theme.launcherCommand,
            alwaysNew: true,
            toplevels: []
        };
        var used = {};
        for (var p = 0; p < pinnedApps.length; p++) {
            var pd = pinnedApps[p];
            var entry = pd.exec ? null : root.desktopEntryFor(pd.id);
            var matchKey = (pd.matchClass || pd.id).toLowerCase();
            var actualKey = null;
            for (var k in running) {
                var wmClass = entry && entry.startupClass ? entry.startupClass.toLowerCase() : "";
                if (k === matchKey || (wmClass && k === wmClass)) { actualKey = k; break; }
            }
            (pd.trailing ? trailing : entries).push({
                pinned: true,
                pinId: pd.id,
                desktopEntry: entry,
                name: pd.name || (entry ? entry.name : pd.id),
                icon: pd.icon || (entry ? entry.icon : ""),
                glyph: pd.glyph || "",
                appIdKey: actualKey || matchKey,
                execCommand: pd.exec || null,
                alwaysNew: pd.alwaysNew === true,
                toplevels: actualKey ? running[actualKey] : []
            });
            if (actualKey) used[actualKey] = true;
        }
        for (var k2 in running) {
            if (used[k2]) continue;
            var e2 = root.desktopEntryFor(k2);
            entries.push({
                pinned: false,
                pinId: null,
                desktopEntry: e2,
                name: e2 ? e2.name : k2,
                icon: e2 ? e2.icon : "",
                appIdKey: k2,
                execCommand: null,
                alwaysNew: false,
                toplevels: running[k2]
            });
        }
        // Not an app -- a thin divider slot DockIcon renders as a line.
        // Never hoverable/clickable (iconIndexAt skips it) and never
        // magnified (see magnifyFor/slotWidth).
        entries.push({ isSeparator: true, pinned: false, pinId: null, name: "", icon: "", appIdKey: "__separator__", toplevels: [] });
        entries = entries.concat(trailing);
        entries.push(launcher);
        // Cheap identity-based signature: toplevel objects are the same
        // long-lived Toplevel instances across calls, so their default toString() is stable
        // per-object and differs between distinct objects -- enough to
        // detect "the same windows in the same apps" without needing a
        // dedicated stable id field.
        var sigParts = [];
        for (var e = 0; e < entries.length; e++) {
            var en = entries[e];
            sigParts.push(en.appIdKey + "|" + en.pinned + "|" + en.icon + "|" + (en.glyph || "") + "|" + en.name + "|" + en.toplevels.join(","));
        }
        var signature = sigParts.join(";;");
        if (signature === root._entriesSignature) return;
        root._entriesSignature = signature;
        root.dockEntries = entries;
    }

    function rectsOverlap(ax, ay, aw, ah, bx, by, bw, bh) {
        return ax < bx + bw && ax + aw > bx && ay < by + bh && ay + ah > by;
    }

    // niri version: window positions come from the Niri singleton, in the
    // output's logical (scale-adjusted) coordinates, same as
    // Niri.outputs[...].logical.width/height. Tiled windows always span
    // the full working-area height in niri's scrolling layout, so any tiled
    // window on the active workspace reaches down behind the dock; only
    // floating windows (which report tile_pos_in_workspace_view) need a
    // real rectangle test.
    function updateOverlap() {
        var ws = Niri.activeWorkspaceOn(root.screenName);
        var out = Niri.outputs[root.screenName];
        if (!ws || !out || !out.logical) { root.windowOverlaps = false; return; }
        var monW = out.logical.width;
        var monH = out.logical.height;

        // Always checked against the dock's full shown-state footprint,
        // never the current (possibly shrunk-to-a-strip) hit area -- this
        // decides whether the dock *would* have something behind it, which
        // must not depend on whether it's currently shown or hidden.
        var dockW = root.restWidth;
        var dockH = root.hitHeight + Theme.dockMarginBottom;
        var dockX = (monW - dockW) / 2;
        var dockY = monH - dockH;

        var list = Niri.windowsOnWorkspace(ws.id);
        for (var i = 0; i < list.length; i++) {
            var w = list[i];
            if (!w.is_floating) { root.windowOverlaps = true; return; }
            var lay = w.layout;
            if (!lay || !lay.tile_pos_in_workspace_view || !lay.tile_size) continue;
            if (root.rectsOverlap(lay.tile_pos_in_workspace_view[0], lay.tile_pos_in_workspace_view[1],
                    lay.tile_size[0], lay.tile_size[1], dockX, dockY, dockW, dockH)) {
                root.windowOverlaps = true;
                return;
            }
        }
        root.windowOverlaps = false;
    }

    Connections {
        target: Niri
        function onWindowsRevisionChanged() { root.updateOverlap(); }
        function onWorkspacesChanged() { root.updateOverlap(); }
        function onOutputsChanged() { root.updateOverlap(); }
    }
    Connections {
        target: ToplevelManager.toplevels
        function onValuesChanged() { root.rebuildEntries(); }
    }
    Connections {
        target: DockPins
        function onPinnedAppsChanged() { root.rebuildEntries(); }
    }
    Component.onCompleted: {
        root.rebuildEntries();
    }

    // Shape of the falloff only (0..1), not the magnification itself --
    // used as a weight for distributing a fixed growth budget below.
    function influenceWeight(distance) {
        if (distance >= Theme.dockInfluenceRadius) return 0;
        var t = 1 - distance / Theme.dockInfluenceRadius;
        return t * t;
    }

    // Total extra width (beyond resting size) available to hand out across
    // the whole row at any one time. Handing out a *fixed* budget rather
    // than letting each icon grow independently means the row's total
    // content width never changes as the cursor moves -- only how that
    // fixed amount of growth is distributed across nearby icons does. That
    // keeps the whole row (which Row centers as a unit) from continuously
    // resizing/recentering while scrubbing across it, which is what reads
    // as "bouncy". One icon isolated with no neighbors nearby still gets
    // the full budget, i.e. still reaches Theme.dockMaxScale exactly.
    readonly property real magnifyBudget: Theme.dockIconSize * (Theme.dockMaxScale - 1)

    // Resting width of one slot: icons are dockIconSize, the separator is
    // its own narrower fixed width and never magnifies.
    function slotWidth(entry) {
        return entry && entry.isSeparator ? Theme.dockSeparatorWidth : Theme.dockIconSize;
    }

    // Each slot's resting center (iconRow coordinates), accumulated rather
    // than i * (iconSize + spacing) since slots aren't all the same width.
    readonly property var restCenters: {
        var centers = [];
        var x = 0;
        for (var i = 0; i < dockEntries.length; i++) {
            var w = root.slotWidth(dockEntries[i]);
            centers.push(x + w / 2);
            x += w + Theme.dockIconSpacing;
        }
        return centers;
    }

    // Resting width of the whole row (all slots plus the gaps between).
    readonly property real restRowWidth: {
        var n = dockEntries.length;
        var total = Math.max(0, n - 1) * Theme.dockIconSpacing;
        for (var i = 0; i < n; i++) total += root.slotWidth(dockEntries[i]);
        return total;
    }

    function magnifyFor(index) {
        if (dockEntries[index] && dockEntries[index].isSeparator) return 1.0;
        if (index === root.contextMenuIndex) return Theme.dockMaxScale;
        if (root.trackMouseX < 0) return 1.0;
        var n = dockEntries.length;
        var weight = 0;
        var sumWeights = 0;
        for (var i = 0; i < n; i++) {
            if (dockEntries[i].isSeparator) continue;
            var w = root.influenceWeight(Math.abs(root.trackMouseX - root.restCenters[i]));
            if (i === index) weight = w;
            sumWeights += w;
        }
        if (sumWeights <= 0) return 1.0;
        return 1 + (root.magnifyBudget * weight / sumWeights) / Theme.dockIconSize;
    }

    // Constant by construction: resting row width plus the one fixed
    // growth budget above, regardless of where (or whether) the cursor is
    // hovering -- see magnifyFor().
    readonly property real hoveredRowWidth: root.restRowWidth + root.magnifyBudget

    Timer {
        interval: 400
        running: true
        repeat: true
        triggeredOnStart: true
        // Overlap is event-driven (Connections on Niri above); this tick is
        // a backstop. rebuildEntries() here also matters: a foreign
        // toplevel can appear before its app_id is set, and the later
        // appId change is filled in on the same object without firing
        // values-changed, so a just-opened window's icon could otherwise
        // stay stale until some unrelated open/close.
        onTriggered: { root.updateOverlap(); root.rebuildEntries(); }
    }

    readonly property int restWidth: Math.max(Theme.dockIconSize, root.restRowWidth) + Theme.dockPadding * 2
    // Fixed height sized for icons at their *resting* size only -- never
    // changes, so the background pill only ever moves (show/hide), never
    // resizes. Magnified icons overflow past its top edge, macOS-style,
    // rather than the pill growing to swallow them.
    readonly property int restHeight: Theme.dockIconSize + 24 + Theme.dockPadding
    // The interactive/hit area is taller than the pill itself -- it has to
    // cover the full height a magnified icon can reach so the overflowing
    // part stays hoverable/clickable, even though nothing is drawn there.
    readonly property int hitHeight: Math.round(Theme.dockIconSize * Theme.dockMaxScale) + 24 + Theme.dockPadding

    onShownChanged: {
        if (!shown) { root.closeMenu(); root.closePreview(); }
    }

    // The reveal strip on its own, never resized or moved, so the input
    // region always contains the bottom edge under the dock whatever
    // restArea is doing. It only shapes the input region (shell.qml); the
    // MouseArea inside restArea, which always includes this strip, does the
    // hover tracking.
    Item {
        id: revealStrip
        width: root.restWidth
        height: Theme.dockRevealStripHeight
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
    }

    // Hit region: dock-sized while shown (so magnification/clicks work over
    // its full visual extent, overflow included), shrunk to a thin strip at
    // the very bottom edge while hidden so it isn't just eating a huge slab
    // of the screen -- that strip is what makes edge-hover reveal work.
    Item {
        id: restArea
        // Mirrors dockVisual's own width switch exactly (same condition,
        // same expression) so this item's left/right edges stay pinned to
        // dockVisual's at all times -- both are horizontalCenter-anchored
        // to the same parent, so matching widths keeps them edge-aligned.
        // This matters for two things: (1) the magnified row can otherwise
        // visually overhang past this hit area's old fixed restWidth,
        // making the outer icons impossible to hover/click; (2)
        // trackMouseX below assumes "mouse.x - Theme.dockPadding" lands in
        // iconRow's own coordinate frame, which is only true when this
        // item's left edge coincides with dockVisual/iconRow's -- true at
        // rest, but not during magnification when this stayed frozen at
        // restWidth while dockVisual grew and recentered around it.
        width: (root.hoveredZone || root.contextMenuIndex >= 0) ? (root.hoveredRowWidth + Theme.dockPadding * 2) : root.restWidth
        height: root.shown ? (root.hitHeight + Theme.dockMarginBottom) : Theme.dockRevealStripHeight
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom

        // No height animation here (the visible dock animates separately):
        // while this grew over ~9 frames, each step moved the input region,
        // and niri sent a pointer leave mid-resize with the cursor sitting
        // still in the strip -- the dock then hid 250ms later ("doesn't
        // appear" / "appears, drops, appears again"). See revealStrip too.

        MouseArea {
            id: mouseArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onEntered: {
                root.hoveredZone = true;
                root.hoveredIconIndex = root.iconIndexAt(mouseArea.mouseX, mouseArea.mouseY);
            }
            onExited: {
                root.hoveredZone = false;
                root.trackMouseX = -1;
                root.hoveredIconIndex = -1;
            }
            onPositionChanged: (mouse) => {
                root.trackMouseX = mouse.x - Theme.dockPadding;
                root.hoveredIconIndex = root.iconIndexAt(mouse.x, mouse.y);
            }
            onClicked: (mouse) => {
                // Hit-test against each icon's actual current geometry
                // rather than a fixed resting-grid formula: once any icon
                // is magnified, later icons no longer sit at uniform
                // (iconSize + spacing) intervals, so the old formula's
                // guess drifted from what's on screen -- clicks landed on
                // the wrong icon (or none) depending on cursor position,
                // which is what read as the dock being unreliable to click.
                var idx = root.iconIndexAt(mouse.x, mouse.y);
                if (idx < 0) return;
                var icon = iconRepeater.itemAt(idx);
                if (!icon) return;
                root.closePreview();
                if (icon.entry && icon.entry.isLauncher) {
                    // Permanent launcher slot: no windows, no context menu,
                    // no pin/unpin -- any left click just (re)opens wofi.
                    if (mouse.button === Qt.LeftButton) icon.launchNew();
                    return;
                }
                if (mouse.button === Qt.RightButton
                    || (mouse.button === Qt.LeftButton && icon.toplevels.length > 1)) {
                    // Multiple windows: a plain left click used to cycle to
                    // "the next one", which in practice meant an arbitrary
                    // window got focused instead of the one you wanted --
                    // show the picker instead of guessing.
                    root.contextMenuEntry = icon.entry;
                    root.contextMenuAnchorItem = icon;
                    root.contextMenuIndex = idx;
                } else if (mouse.button === Qt.MiddleButton) {
                    icon.launchNew();
                } else {
                    icon.primaryAction();
                }
            }
        }
    }

    Item {
        id: dockVisual
        width: (root.hoveredZone || root.contextMenuIndex >= 0) ? (root.hoveredRowWidth + Theme.dockPadding * 2) : root.restWidth
        height: root.restHeight
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.shown ? (parent.height - height - Theme.dockMarginBottom) : parent.height
        opacity: root.shown ? 1 : 0

        Behavior on width { NumberAnimation { duration: Theme.animMed; easing.type: Theme.easeOutExpo } }
        Behavior on y { NumberAnimation { duration: Theme.animSlow; easing.type: Theme.easeOutExpo } }
        Behavior on opacity { NumberAnimation { duration: Theme.animMed } }

        // Gradient "border": Rectangle.border.color can't be a gradient, so
        // this is a ring trick -- an outer rounded rect filled with the same
        // horizontal fade used for the bar's bottom edge (transparent ->
        // accent -> transparent), with an inset rect of the dock's normal
        // fill color drawn on top, leaving only a border.width-wide ring of
        // the gradient visible around the edge.
        //
        // Floor under the ring: hyprland.lua's blur rule for this namespace
        // uses ignore_alpha = 0.15, so wherever the fading ring dropped below
        // that alpha the blur switched off -- a hard visible step partway
        // along the edge. This faint base-colored border (ring-only, so the
        // interior fill is unchanged) keeps the ring above the threshold.
        Rectangle {
            anchors.fill: dockBorderGlow
            radius: dockBorderGlow.radius
            color: "transparent"
            border.width: 2
            border.color: Theme.alpha(Theme.base, 0.2)
        }

        Rectangle {
            id: dockBorderGlow
            visible: Theme.barDockGradientsEnabled
            anchors.fill: parent
            anchors.topMargin: 6
            anchors.bottomMargin: 6
            radius: Theme.radius + 8
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Theme.alpha(Theme.accent, 0.0) }
                GradientStop { position: 0.5; color: Theme.alpha(Theme.accent, 0.38) }
                GradientStop { position: 1.0; color: Theme.alpha(Theme.accent, 0.0) }
            }
        }

        Rectangle {
            anchors.fill: dockBorderGlow
            anchors.margins: 2
            radius: Math.max(0, dockBorderGlow.radius - 2)
            color: Theme.alpha(Theme.base, 0.25)
        }

        Row {
            id: iconRow
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Theme.dockPadding
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.dockIconSpacing
            height: Theme.dockIconSize * Theme.dockMaxScale + 14

            Repeater {
                id: iconRepeater
                model: root.dockEntries
                delegate: Modules.DockIcon {
                    required property var modelData
                    required property int index
                    entry: modelData
                    magnify: root.magnifyFor(index)
                }
            }
        }
    }

    Modules.DockContextMenu {
        entry: root.contextMenuEntry
        anchorItem: root.contextMenuAnchorItem
        dockRoot: root
    }

    Modules.DockPreview {
        entry: root.previewEntry
        anchorItem: root.previewAnchorItem
        dockRoot: root
    }
}

