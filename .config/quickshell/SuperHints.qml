import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Hyprland

// Hold-Super navigation hints, one instance per screen (see shell.qml):
// an arrow at each screen edge that has something in that direction, with
// icons of what's there --
//   left/right: tiled windows of this monitor's active workspace that are
//               scrolled off-screen on the scrolling layout's tape
//               (nearest first);
//   up/down:    apps on the previous/next workspace of this monitor, in the
//               same order mainMod+Tab / the vertical workspace swipe walk.
// Purely visual -- the window this lives in is fully click-through.
Item {
    id: root
    required property var screen
    readonly property string screenName: screen ? screen.name : ""
    // Driven by the hosting window (shell.qml). Fades the whole layer and
    // slides each arrow in from its own screen edge.
    property bool revealed: false
    // True from the moment Super goes down (before the reveal delay ends):
    // the data and icon delegates get built while the layer is still
    // invisible, so nothing is created, loaded or resized mid-slide.
    property bool prepared: false
    readonly property bool live: prepared || revealed

    opacity: revealed ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.superHintFadeDuration; easing.type: Easing.OutCubic } }

    // The dock isn't an exclusive zone, so the down arrow has to dodge it
    // itself -- but only while it's actually showing on this screen.
    readonly property bool dockShown: DockState.shownByScreen[root.screenName] === true

    readonly property var hyprMonitor: {
        for (var i = 0; i < Hyprland.monitors.values.length; i++) {
            if (Hyprland.monitors.values[i].name === root.screenName) return Hyprland.monitors.values[i];
        }
        return null;
    }

    property var leftApps: []
    property var rightApps: []
    property var upWorkspace: null   // { name, apps }
    property var downWorkspace: null
    property string _signature: ""

    // Same class aliasing as Dock.qml's effectiveGroupKey (kitty variants
    // fold into kitty), so the icons match what the dock shows.
    function appIdFor(t) {
        var c = (t.wayland && t.wayland.appId) ? t.wayland.appId
            : ((t.lastIpcObject && t.lastIpcObject.class) || "");
        var lc = c.toLowerCase();
        if (lc === "kitty-float" || lc === "fastfetch-float" || lc === "yazi-float" || lc === "clipse-float") return "kitty";
        return c;
    }

    function iconFor(appId) {
        var entry = DesktopEntries.byId(appId + ".desktop") || DesktopEntries.heuristicLookup(appId);
        var name = (entry && entry.icon) ? entry.icon : appId;
        return Quickshell.iconPath(name, "application-x-executable");
    }

    function appEntry(t) {
        var id = root.appIdFor(t);
        return { appId: id, icon: root.iconFor(id) };
    }

    // Brings a ListModel in line with `items` ([{ key, icon }]) using the
    // fewest removes/inserts/moves, so the views below keep every icon
    // that's still there (no reload) and can animate just what changed.
    function syncModel(model, items) {
        var keep = {};
        for (var i = 0; i < items.length; i++) keep[items[i].key] = true;
        for (var r = model.count - 1; r >= 0; r--) {
            if (!keep[model.get(r).key]) model.remove(r);
        }
        for (var j = 0; j < items.length; j++) {
            var it = items[j];
            var found = -1;
            for (var k = j; k < model.count; k++) {
                if (model.get(k).key === it.key) { found = k; break; }
            }
            if (found < 0) {
                model.insert(j, { key: it.key, icon: it.icon });
            } else {
                if (found !== j) model.move(found, j, 1);
                if (model.get(j).icon !== it.icon) model.setProperty(j, "icon", it.icon);
            }
        }
    }

    // Unique apps on a workspace, in on-tape (left-to-right) order.
    function workspaceApps(ws) {
        var list = ws.toplevels.values.slice();
        list.sort(function (a, b) {
            var ga = a.lastIpcObject, gb = b.lastIpcObject;
            return ((ga && ga.at) ? ga.at[0] : 0) - ((gb && gb.at) ? gb.at[0] : 0);
        });
        var seen = {};
        var apps = [];
        for (var i = 0; i < list.length; i++) {
            var e = root.appEntry(list[i]);
            if (!e.appId || seen[e.appId]) continue;
            seen[e.appId] = true;
            apps.push({ key: e.appId, appId: e.appId, icon: e.icon });
        }
        return apps;
    }

    function rebuild() {
        var mon = root.hyprMonitor;
        var active = mon ? mon.activeWorkspace : null;
        if (!mon || !active) {
            root.leftApps = []; root.rightApps = [];
            root.upWorkspace = null; root.downWorkspace = null;
            root._signature = "";
            return;
        }

        // Window geometry is logical; monitor width is physical (see the
        // CLAUDE.md gotcha) -- divide by scale before comparing.
        var monLeft = mon.x;
        var monRight = mon.x + mon.width / mon.scale;
        var left = [], right = [];
        var tops = active.toplevels.values;
        for (var i = 0; i < tops.length; i++) {
            var geo = tops[i].lastIpcObject;
            if (!geo || !geo.at || !geo.size || geo.floating) continue;
            // Off-screen = its center lies past the monitor edge, so a
            // column that's mostly visible doesn't count as "over there".
            var cx = geo.at[0] + geo.size[0] / 2;
            var e = root.appEntry(tops[i]);
            // Keyed per window (not per app): two kitty columns are two icons.
            var key = tops[i].address || String(tops[i]);
            if (cx < monLeft) left.push({ dist: monLeft - cx, key: key, appId: e.appId, icon: e.icon });
            else if (cx > monRight) right.push({ dist: cx - monRight, key: key, appId: e.appId, icon: e.icon });
        }
        var byDist = function (a, b) { return a.dist - b.dist; };
        left.sort(byDist);
        right.sort(byDist);

        // Neighbouring workspaces on this monitor (no wrap-around: the
        // ends of the stack just show no arrow). Specials (id < 0) skipped.
        var wss = [];
        var all = Hyprland.workspaces.values;
        for (var j = 0; j < all.length; j++) {
            var w = all[j];
            if (w.id > 0 && w.monitor && w.monitor.name === root.screenName) wss.push(w);
        }
        wss.sort(function (a, b) { return a.id - b.id; });
        var idx = wss.indexOf(active);
        var up = idx > 0 ? wss[idx - 1] : null;
        var down = (idx >= 0 && idx < wss.length - 1) ? wss[idx + 1] : null;
        var upWs = up ? { name: up.name || String(up.id), apps: root.workspaceApps(up) } : null;
        var downWs = down ? { name: down.name || String(down.id), apps: root.workspaceApps(down) } : null;

        // Only hand the hints new arrays when something actually changed --
        // rebuild() runs on a poll while live, and each reassignment makes
        // every Hint re-diff its icon model.
        var keys = function (list) { return list.map(function (x) { return x.key; }).join(","); };
        var sig = [keys(left), keys(right),
                   upWs ? upWs.name + ":" + keys(upWs.apps) : "",
                   downWs ? downWs.name + ":" + keys(downWs.apps) : ""].join("|");
        if (sig === root._signature) return;
        root._signature = sig;
        root.leftApps = left;
        root.rightApps = right;
        root.upWorkspace = upWs;
        root.downWorkspace = downWs;
    }

    // lastIpcObject (window positions) is only refreshed on request, and
    // the tape scrolls under it while Super+H/L etc. are being pressed --
    // poll while visible so the hints follow along.
    Timer {
        running: root.live
        interval: 150
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            Hyprland.refreshToplevels();
            root.rebuild();
        }
    }
    Connections {
        target: Hyprland.toplevels
        enabled: root.live
        function onValuesChanged() { root.rebuild(); }
    }
    Connections {
        target: Hyprland
        enabled: root.live
        function onFocusedWorkspaceChanged() { root.rebuild(); }
    }

    // -- visuals --------------------------------------------------------

    // One hint: chevron (+ workspace label) + app icons in a translucent
    // pill. Icons live in a ListModel kept in sync by root.syncModel, so
    // scrolling the tape or switching workspace animates per icon (new ones
    // fade/scale in, gone ones fade out, the rest slide over) and the pill
    // eases to its new size, instead of everything being rebuilt at once.
    component Hint: Rectangle {
        id: hint
        property string glyph: ""
        property var apps: []        // [{ key, icon }]
        property string label: ""
        property bool vertical: false
        // Which screen edge this hint lives on, as an outward unit vector
        // (e.g. left = -1, 0): it sits pushed that way past its resting
        // spot while hidden and slides in from there.
        property real edgeX: 0
        property real edgeY: 0
        readonly property int maxIcons: 6

        // Whether this direction has anything at all. A hint that runs
        // out (e.g. scrolled to the last column) slides back out to its
        // edge rather than vanishing.
        readonly property bool present: apps.length > 0 || label !== ""
        readonly property bool showing: root.revealed && present

        // What's actually drawn -- frozen while the hint is leaving, so it
        // slides out with its last contents instead of collapsing first.
        property string shownLabel: ""
        property int extra: 0
        ListModel { id: iconModel }

        function sync() {
            // Not `hint.present`: this runs from onAppsChanged, which can
            // fire before that binding has re-evaluated off the same change.
            if (hint.apps.length === 0 && hint.label === "") return;
            hint.shownLabel = hint.label;
            hint.extra = Math.max(0, hint.apps.length - hint.maxIcons);
            root.syncModel(iconModel, hint.apps.slice(0, hint.maxIcons));
        }
        onAppsChanged: sync()
        onLabelChanged: sync()
        Component.onCompleted: sync()

        property real pop: showing ? 0 : 1
        Behavior on pop {
            NumberAnimation {
                // In is the mirror image of out: decelerate in from the
                // edge, accelerate back out to it.
                duration: hint.showing ? Theme.superHintPopDuration : Theme.superHintFadeDuration
                easing.type: hint.showing ? Easing.OutCubic : Easing.InCubic
            }
        }
        transform: Translate {
            x: hint.edgeX * hint.pop * Theme.superHintPopDistance
            y: hint.edgeY * hint.pop * Theme.superHintPopDistance
        }
        // Fades with its own slide, on top of the whole layer's fade.
        // Squared so the fade trails the motion a little -- it reads as
        // fading in while sliding, not just sliding.
        opacity: (1 - pop) * (1 - pop)
        visible: opacity > 0

        radius: Theme.radius + 8 // same corner as the dock pill
        color: Theme.alpha(Theme.mantle, Theme.superHintBackgroundAlpha)
        border.width: 1
        border.color: Theme.alpha(Theme.accent, 0.35)
        implicitWidth: content.implicitWidth + 20
        implicitHeight: content.implicitHeight + 20
        Behavior on implicitWidth { NumberAnimation { duration: Theme.superHintMorphDuration; easing.type: Easing.OutCubic } }
        Behavior on implicitHeight { NumberAnimation { duration: Theme.superHintMorphDuration; easing.type: Easing.OutCubic } }

        Grid {
            id: content
            anchors.centerIn: parent
            flow: hint.vertical ? Grid.TopToBottom : Grid.LeftToRight
            columns: hint.vertical ? 1 : -1
            rows: hint.vertical ? -1 : 1
            spacing: 8
            horizontalItemAlignment: Grid.AlignHCenter
            verticalItemAlignment: Grid.AlignVCenter
            // Siblings (e.g. the "+N" counter) glide when the icon strip
            // grows or shrinks next to them.
            move: Transition {
                NumberAnimation { properties: "x,y"; duration: Theme.superHintMorphDuration; easing.type: Easing.OutCubic }
            }

            Text {
                text: hint.glyph
                color: Theme.accent
                font.family: Theme.iconFontFamily
                font.pixelSize: 20
            }
            Text {
                visible: hint.shownLabel !== ""
                text: hint.shownLabel
                color: Theme.subtext1
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.bold: true
            }
            ListView {
                id: iconList
                orientation: hint.vertical ? ListView.Vertical : ListView.Horizontal
                interactive: false
                spacing: 8
                model: iconModel
                // Sized from the item count, not contentWidth/Height: a
                // ListView only instantiates delegates inside its own
                // bounds, so one sized to its content starts at 0 and never
                // creates anything. Not clipped, so a fading-out icon can
                // briefly sit past the (already shrunk) end.
                readonly property int extent: count > 0 ? count * Theme.superHintIconSize + (count - 1) * spacing : 0
                width: hint.vertical ? Theme.superHintIconSize : extent
                height: hint.vertical ? extent : Theme.superHintIconSize
                delegate: IconImage {
                    required property string icon
                    implicitSize: Theme.superHintIconSize
                    source: icon
                }
                add: Transition {
                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.superHintMorphDuration; easing.type: Easing.OutCubic }
                    NumberAnimation { property: "scale"; from: 0.5; to: 1; duration: Theme.superHintMorphDuration; easing.type: Easing.OutCubic }
                }
                remove: Transition {
                    NumberAnimation { property: "opacity"; to: 0; duration: Theme.superHintMorphDuration; easing.type: Easing.InCubic }
                    NumberAnimation { property: "scale"; to: 0.5; duration: Theme.superHintMorphDuration; easing.type: Easing.InCubic }
                }
                move: Transition {
                    NumberAnimation { properties: "x,y"; duration: Theme.superHintMorphDuration; easing.type: Easing.OutCubic }
                }
                displaced: Transition {
                    NumberAnimation { properties: "x,y"; duration: Theme.superHintMorphDuration; easing.type: Easing.OutCubic }
                    // An add/remove interrupted mid-way leaves its item
                    // part-faded; displacement finishes it off.
                    NumberAnimation { properties: "opacity,scale"; to: 1; duration: Theme.superHintMorphDuration }
                }
            }
            Text {
                visible: hint.extra > 0
                text: "+" + hint.extra
                color: Theme.subtext0
                font.family: Theme.fontFamily
                font.pixelSize: 12
            }
        }
    }

    Hint {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Theme.superHintEdgeMargin
        vertical: true
        edgeX: -1
        glyph: "" // nf-fa-chevron_left
        apps: root.leftApps
    }
    Hint {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.rightMargin: Theme.superHintEdgeMargin
        vertical: true
        edgeX: 1
        glyph: "" // nf-fa-chevron_right
        apps: root.rightApps
    }
    Hint {
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: Theme.superHintEdgeMargin
        edgeY: -1
        glyph: "" // nf-fa-chevron_up
        label: root.upWorkspace ? root.upWorkspace.name : ""
        apps: root.upWorkspace ? root.upWorkspace.apps : []
    }
    Hint {
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        // Sits above the dock while it's showing, at the screen bottom
        // (same margin as the other edges) while it's auto-hidden.
        anchors.bottomMargin: root.dockShown ? Theme.superHintBottomMargin : Theme.superHintEdgeMargin
        Behavior on anchors.bottomMargin { NumberAnimation { duration: Theme.superHintPopDuration; easing.type: Easing.OutCubic } }
        edgeY: 1
        glyph: "" // nf-fa-chevron_down
        label: root.downWorkspace ? root.downWorkspace.name : ""
        apps: root.downWorkspace ? root.downWorkspace.apps : []
    }
}

