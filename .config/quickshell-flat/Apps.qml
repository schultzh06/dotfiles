pragma Singleton
import QtQuick
import Quickshell

// Taskbar contents: pinned apps (DockPins) merged with every running Wayfire
// window, grouped by app. Computed once for all monitors' panels (the macOS
// profile does this per dock, in Dock.qml).
//
// entries: [{ pinned, pinId, desktopEntry, desktopId, name, icon, glyph,
//             appIdKey, execCommand, alwaysNew, favorite, toplevels }]
// favorite = pinned with `taskbar: true` (kept in the taskbar while idle);
// the sidebar's app grid shows every pin.
// toplevels are Wayfire.views snapshots, only refreshed when the set of
// windows changes -- look a window up with Wayfire.view(id) for live state.
Singleton {
    id: root

    property var entries: []
    // Signature of the committed entries, so a rebuild that changed nothing
    // (e.g. a title-only update) doesn't recreate every taskbar delegate.
    property string _signature: ""

    function desktopEntryFor(id) {
        return DesktopEntries.byId(id + ".desktop")
            || root.steamEntryFor(id)
            || DesktopEntries.heuristicLookup(id)
            || null;
    }

    // Proton/XWayland Steam games run as steam_app_<appid>; Steam's generated
    // shortcuts only reference that id in Exec (steam://rungameid/<appid>).
    function steamEntryFor(id) {
        var m = /^steam_app_(\d+)$/.exec(id || "");
        if (!m) return null;
        var apps = DesktopEntries.applications.values;
        for (var i = 0; i < apps.length; i++) {
            if (apps[i].execString.indexOf("steam://rungameid/" + m[1]) !== -1) return apps[i];
        }
        return null;
    }

    // Some windows share a class with others that belong to a different
    // group, or vice versa (see the macOS profile's Dock.qml for history):
    // floating kitty variants fold into kitty, Yazi in any kitty groups with
    // the Yazi pin, Bitwarden's two Brave classes merge, and Minecraft (GLFW
    // uses the window title, "Minecraft* 26.2", as its app-id) drops the version.
    function effectiveGroupKey(rawClass, title) {
        var c = (rawClass || "").toLowerCase();
        var isYazi = title && /^yazi:/i.test(title);
        if (isYazi && (c === "kitty" || c === "kitty-float" || c === "yazi-float")) return "yazi-float";
        if (c === "kitty-float" || c === "btop-float" || c === "fastfetch-float" || c === "kitty-scaletest") return "kitty";
        if (/^minecraft\*? \d/.test(c)) return "minecraft";
        if (c.indexOf("brave-nngceckbapebfimnlniiiahkandclblb") === 0) return "brave-nngceckbapebfimnlniiiahkandclblb-default";
        return c;
    }

    // Unpinned window classes with no .desktop file of their own, which the
    // heuristic lookup would otherwise mismatch (clipse-float -> Eclipse).
    // `desktop` instead points a class at a .desktop file that doesn't
    // declare it (native Steam games pick their own class).
    readonly property var classOverrides: ({
        "clipse-float": { name: "Clipboard", icon: "clipse-gui" },
        "minecraft": { name: "Minecraft", icon: "minecraft" },
        "cs2": { desktop: "Counter-Strike 2" }
    })

    function rebuild() {
        var running = {};
        var views = Wayfire.views;
        for (var i = 0; i < views.length; i++) {
            var key = root.effectiveGroupKey(views[i].appId, views[i].title);
            if (!key) continue;
            if (!running[key]) running[key] = [];
            running[key].push(views[i]);
        }

        var entries = [];
        var trailing = [];
        var used = {};
        var pins = DockPins.pinnedApps;
        for (var p = 0; p < pins.length; p++) {
            var pd = pins[p];
            var entry = pd.exec ? null : root.desktopEntryFor(pd.id);
            var matchKey = (pd.matchClass || pd.id).toLowerCase();
            var wmClass = entry && entry.startupClass ? entry.startupClass.toLowerCase() : "";
            var actualKey = null;
            for (var k in running) {
                if (k === matchKey || (wmClass && k === wmClass)) { actualKey = k; break; }
            }
            (pd.trailing ? trailing : entries).push({
                pinned: true,
                pinId: pd.id,
                desktopEntry: entry,
                desktopId: pd.exec ? null : pd.id,
                name: pd.name || (entry ? entry.name : pd.id),
                icon: pd.icon || (entry ? entry.icon : ""),
                glyph: pd.glyph || "",
                appIdKey: actualKey || matchKey,
                execCommand: pd.exec || null,
                alwaysNew: pd.alwaysNew === true,
                favorite: pd.taskbar === true,
                toplevels: actualKey ? running[actualKey] : []
            });
            if (actualKey) used[actualKey] = true;
        }
        for (var k2 in running) {
            if (used[k2]) continue;
            var ov = root.classOverrides[k2];
            var id2 = ov ? (ov.desktop || null) : k2;
            var e2 = id2 ? root.desktopEntryFor(id2) : null;
            if (ov && ov.desktop) ov = null;
            entries.push({
                pinned: false,
                pinId: null,
                desktopEntry: e2,
                desktopId: id2,
                name: ov ? ov.name : (e2 ? e2.name : k2),
                icon: ov ? ov.icon : (e2 ? e2.icon : ""),
                glyph: "",
                appIdKey: k2,
                execCommand: null,
                alwaysNew: false,
                favorite: false,
                toplevels: running[k2]
            });
        }
        entries = entries.concat(trailing);

        var sig = entries.map(en => en.appIdKey + "|" + en.pinned + "|" + en.icon + "|" + en.glyph + "|"
            + en.name + "|" + en.favorite + "|" + en.toplevels.map(t => t.id).join(",")).join(";;");
        if (sig === root._signature) return;
        root._signature = sig;
        root.entries = entries;
    }

    function iconPath(entry) {
        if (!entry || entry.glyph) return "";
        if (entry.icon) return Quickshell.iconPath(entry.icon, true);
        if (entry.appIdKey) return Quickshell.iconPath(entry.appIdKey, true);
        return "";
    }

    function launch(entry) {
        if (entry.execCommand) {
            // Explicit cwd: children otherwise inherit Quickshell's own.
            Quickshell.execDetached({ command: entry.execCommand, workingDirectory: Quickshell.env("HOME") });
        } else if (entry.desktopId) {
            // Look the entry up again: the cached DesktopEntry dies when its
            // .desktop file is rewritten (Claude Desktop regenerates its own
            // on every start), leaving entry.desktopEntry a dead object.
            var de = root.desktopEntryFor(entry.desktopId);
            if (de) de.execute();
        }
    }

    // Live views of an entry's windows on an output's current workspace
    // (what that output's taskbar shows; sticky views always count).
    function viewsOnWorkspace(entry, outputName) {
        var o = Wayfire.output(outputName);
        if (!entry || !o) return [];
        return entry.toplevels.map(t => Wayfire.view(t.id))
            .filter(v => v !== null && v.output === outputName && v.wsX === o.wsX && v.wsY === o.wsY);
    }

    // Click behavior: launch if nothing is open on this workspace (or the pin
    // always wants a fresh instance); minimize the app's only window if it's
    // already the focused one; otherwise focus the window after the focused
    // one, so repeated clicks cycle through the app's windows here.
    function activate(entry, outputName) {
        var tops = root.viewsOnWorkspace(entry, outputName);
        if (tops.length === 0 || entry.alwaysNew) {
            root.launch(entry);
            return;
        }
        var focusedIdx = tops.findIndex(v => v.activated && !v.minimized);
        if (tops.length === 1 && focusedIdx === 0) {
            Wayfire.minimize(tops[0]);
            return;
        }
        Wayfire.focus(tops[(focusedIdx + 1) % tops.length]);
    }

    function pin(appIdKey) { DockPins.pin(appIdKey); }
    function setTaskbar(pinId, shown) { DockPins.setTaskbar(pinId, shown); }
    function unpin(pinId) { DockPins.unpin(pinId); }

    property Connections viewsWatcher: Connections {
        target: Wayfire
        function onViewsChanged() { root.rebuild(); }
    }
    // Rebuild with fresh DesktopEntry objects when .desktop files change;
    // the signature can't see that, so force the reassignment.
    property Connections desktopEntriesWatcher: Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { root._signature = ""; root.rebuild(); }
    }
    property Connections pinsWatcher: Connections {
        target: DockPins
        function onPinnedAppsChanged() { root.rebuild(); }
    }
    Component.onCompleted: rebuild()
}
