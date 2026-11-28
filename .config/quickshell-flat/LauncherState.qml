pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// App launcher (modules/Launcher.qml, window in shell.qml): which screen it's
// open on ("" = closed). `qs -p ~/.config/quickshell-flat ipc call launcher
// toggle` (scripts/launcher.sh = Super+R, falling back to wofi if the shell
// is down) opens it on Wayfire's focused output.
Singleton {
    id: root
    property string openOn: ""
    // Text to start the search with (the sidebar's search box passes none).
    property string initialQuery: ""

    function open(screenName, query) {
        MenuState.close();
        SidebarState.close();
        root.initialQuery = query || "";
        root.openOn = screenName;
    }
    function toggle(screenName) {
        if (root.openOn !== "") root.close();
        else root.open(screenName);
    }
    function close() {
        root.openOn = "";
    }

    // Screen to open on when none is given: Wayfire's focused output (it
    // follows the cursor), else the focused window's, else the first.
    function defaultScreen() {
        if (Wayfire.focusedOutput) return Wayfire.focusedOutput;
        var focused = Wayfire.views.find(v => v.activated);
        if (focused) return focused.output;
        return Quickshell.screens.length ? Quickshell.screens[0].name : "";
    }

    // Grid items: the pinned apps first (DockPins order; custom-exec pins
    // like the floating kitty / Yazi included), then every other visible
    // application by name. A .desktop entry whose id is a pin's id is left
    // out of the rest, so nothing shows twice.
    // Item: { name, icon, pinned, entry (DesktopEntry or null), exec (pin
    // command or null), search fields }.
    function item(entry, pin) {
        return {
            name: (pin && pin.name) || (entry ? entry.name : pin.id),
            icon: (pin && pin.icon) || (entry ? entry.icon : ""),
            pinned: pin !== null,
            entry: entry,
            exec: pin && pin.exec ? pin.exec : null,
            id: entry ? entry.id : pin.id,
            genericName: entry ? entry.genericName || "" : "",
            keywords: entry ? entry.keywords || [] : [],
            comment: entry ? entry.comment || "" : ""
        };
    }
    function allApps() {
        var items = [];
        var pinIds = {};
        var pins = DockPins.pinnedApps;
        for (var p = 0; p < pins.length; p++) {
            var pin = pins[p];
            pinIds[pin.id.toLowerCase()] = true;
            // Exec pins keep the matching entry too, for its search keywords.
            var de = Apps.desktopEntryFor(pin.id);
            if (!pin.exec && !de) continue;   // pinned app since uninstalled
            items.push(root.item(de, pin));
        }
        var rest = DesktopEntries.applications.values
            .filter(e => !e.noDisplay && e.name && !pinIds[e.id.toLowerCase()])
            .sort((a, b) => a.name.localeCompare(b.name));
        for (var i = 0; i < rest.length; i++) items.push(root.item(rest[i], null));
        return items;
    }

    // Ranked search: name prefix, then a word in the name starting with the
    // query, then name contains, then generic name / keywords / comment /
    // id. Within a tier, pins come first; ties keep the grid order.
    function search(apps, query) {
        var q = query.trim().toLowerCase();
        if (q.length === 0) return apps;
        var scored = [];
        for (var i = 0; i < apps.length; i++) {
            var e = apps[i];
            var name = e.name.toLowerCase();
            var s = -1;
            if (name.indexOf(q) === 0) s = 0;
            else if (name.split(/[\s\-_.]+/).some(w => w.indexOf(q) === 0)) s = 1;
            else if (name.indexOf(q) !== -1) s = 2;
            else if (e.genericName.toLowerCase().indexOf(q) !== -1) s = 3;
            else if (e.keywords.some(k => k.toLowerCase().indexOf(q) === 0)) s = 4;
            else if (e.comment.toLowerCase().indexOf(q) !== -1
                || e.id.toLowerCase().indexOf(q) !== -1) s = 5;
            if (s >= 0) scored.push({ e: e, s: s * 2 + (e.pinned ? 0 : 1), i: i });
        }
        scored.sort((a, b) => a.s - b.s || a.i - b.i);
        return scored.map(x => x.e);
    }

    function launch(item) {
        if (!item) return;
        root.close();
        var cmd = item.exec;
        var cwd = Quickshell.env("HOME");
        if (!cmd) {
            var entry = item.entry;
            cmd = entry.command;
            if (!cmd || cmd.length === 0) { entry.execute(); return; }
            if (entry.runInTerminal) cmd = ["kitty", "-e"].concat(cmd);
            cwd = entry.workingDirectory || cwd;
        }
        // Explicit cwd: children otherwise inherit Quickshell's own.
        Quickshell.execDetached({ command: cmd, workingDirectory: cwd });
    }

    IpcHandler {
        target: "launcher"
        function toggle(): string {
            root.toggle(root.defaultScreen());
            return root.openOn || "closed";
        }
        function open(): string {
            root.open(root.defaultScreen());
            return root.openOn;
        }
        function close(): void { root.close(); }
    }
}
