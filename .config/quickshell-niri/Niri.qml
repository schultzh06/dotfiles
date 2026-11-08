pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Live niri state from `niri msg --json event-stream` (stands in for
// Quickshell.Hyprland in the Hyprland config). The stream starts with a
// full snapshot (WorkspacesChanged, WindowsChanged, ...) and then sends
// deltas, so everything here is event-driven -- no polling.
//
// Shapes are niri's own IPC JSON:
//   workspace: { id, idx, name, output, is_active, is_focused, is_urgent, active_window_id }
//   window:    { id, title, app_id, pid, workspace_id, is_focused, is_floating, is_urgent,
//                layout: { pos_in_scrolling_layout, tile_size, window_size,
//                          tile_pos_in_workspace_view (floating only), window_offset_in_tile } }
//   output:    { name, logical: { x, y, width, height, scale } }  (from `niri msg --json outputs`)
//
// Workspace `idx` is per-output (1-based, dynamic: niri keeps one empty
// workspace at the end of each output). Ids are global and stable.
QtObject {
    id: root

    property var workspaces: []     // sorted by output, then idx
    property var windows: []
    property var outputs: ({})      // name -> output object
    property var focusedWindowId: null
    property bool overviewOpen: false

    // Bumped on every window change (incl. layout-only changes) so bindings
    // can depend on it cheaply.
    property int windowsRevision: 0

    // ---- queries ----
    function workspacesOn(outputName) {
        return root.workspaces.filter(w => w.output === outputName);
    }
    function activeWorkspaceOn(outputName) {
        for (var i = 0; i < root.workspaces.length; i++) {
            var w = root.workspaces[i];
            if (w.output === outputName && w.is_active) return w;
        }
        return null;
    }
    function workspaceById(id) {
        for (var i = 0; i < root.workspaces.length; i++)
            if (root.workspaces[i].id === id) return root.workspaces[i];
        return null;
    }
    function windowsOnWorkspace(wsId) {
        return root.windows.filter(w => w.workspace_id === wsId);
    }
    function windowById(id) {
        for (var i = 0; i < root.windows.length; i++)
            if (root.windows[i].id === id) return root.windows[i];
        return null;
    }
    readonly property var focusedWindow: {
        root.windowsRevision;
        return root.focusedWindowId === null ? null : root.windowById(root.focusedWindowId);
    }

    // ---- actions ----
    // `niri msg action <args...>`, e.g. action(["focus-workspace", "3"]).
    function action(args) {
        Quickshell.execDetached(["niri", "msg", "action"].concat(args));
    }
    function focusWorkspaceOn(outputName, idx) {
        // focus-workspace takes an index on the *focused* output, so move
        // focus to the right monitor first when clicking another bar.
        Quickshell.execDetached(["sh", "-c",
            "niri msg action focus-monitor \"$1\" && niri msg action focus-workspace \"$2\"",
            "sh", outputName, String(idx)]);
    }
    function focusWindow(id) {
        root.action(["focus-window", "--id", String(id)]);
    }

    // ---- event handling ----
    function _sortWorkspaces(list) {
        return list.slice().sort((a, b) => a.output === b.output ? a.idx - b.idx
            : (a.output < b.output ? -1 : 1));
    }
    function _setWindows(list) {
        root.windows = list;
        root.windowsRevision++;
    }
    function _handle(ev) {
        var k = Object.keys(ev)[0];
        var d = ev[k];
        switch (k) {
        case "WorkspacesChanged":
            root.workspaces = root._sortWorkspaces(d.workspaces);
            outputsProc.running = true;
            break;
        case "WorkspaceActivated": {
            var target = root.workspaceById(d.id);
            if (!target) break;
            root.workspaces = root.workspaces.map(w => {
                var c = Object.assign({}, w);
                if (w.output === target.output) c.is_active = (w.id === d.id);
                if (d.focused) c.is_focused = (w.id === d.id);
                return c;
            });
            break;
        }
        case "WorkspaceActiveWindowChanged":
            root.workspaces = root.workspaces.map(w => w.id === d.workspace_id
                ? Object.assign({}, w, { active_window_id: d.active_window_id }) : w);
            break;
        case "WorkspaceUrgencyChanged":
            root.workspaces = root.workspaces.map(w => w.id === d.id
                ? Object.assign({}, w, { is_urgent: d.urgent }) : w);
            break;
        case "WindowsChanged":
            root._setWindows(d.windows);
            var f = d.windows.find(w => w.is_focused);
            root.focusedWindowId = f ? f.id : null;
            break;
        case "WindowOpenedOrChanged": {
            var win = d.window;
            var list = root.windows.filter(w => w.id !== win.id);
            if (win.is_focused) {
                list = list.map(w => w.is_focused ? Object.assign({}, w, { is_focused: false }) : w);
                root.focusedWindowId = win.id;
            }
            // Keep the original order so dock grouping doesn't reshuffle.
            var idx = root.windows.findIndex(w => w.id === win.id);
            if (idx < 0) list.push(win); else list.splice(idx, 0, win);
            root._setWindows(list);
            break;
        }
        case "WindowClosed":
            root._setWindows(root.windows.filter(w => w.id !== d.id));
            if (root.focusedWindowId === d.id) root.focusedWindowId = null;
            break;
        case "WindowFocusChanged":
            root.focusedWindowId = d.id;
            root._setWindows(root.windows.map(w => (w.is_focused !== (w.id === d.id))
                ? Object.assign({}, w, { is_focused: w.id === d.id }) : w));
            break;
        case "WindowUrgencyChanged":
            root._setWindows(root.windows.map(w => w.id === d.id
                ? Object.assign({}, w, { is_urgent: d.urgent }) : w));
            break;
        case "WindowLayoutsChanged": {
            var byId = {};
            for (var i = 0; i < d.changes.length; i++) byId[d.changes[i][0]] = d.changes[i][1];
            root._setWindows(root.windows.map(w => byId[w.id] !== undefined
                ? Object.assign({}, w, { layout: byId[w.id] }) : w));
            break;
        }
        case "OverviewOpenedOrClosed":
            root.overviewOpen = d.is_open;
            break;
        }
    }

    property Process eventStream: Process {
        command: ["niri", "msg", "--json", "event-stream"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                if (!line) return;
                try { root._handle(JSON.parse(line)); }
                catch (e) { console.warn("Niri: bad event:", e, line.slice(0, 200)); }
            }
        }
        // niri restarts / socket hiccups: reconnect (the new stream
        // starts with a fresh full snapshot).
        onExited: restartTimer.start()
    }
    property Timer restartTimer: Timer {
        interval: 1000
        onTriggered: root.eventStream.running = true
    }

    // Outputs aren't in the event stream; re-read them whenever the
    // workspace list changes (which it does on any output add/remove).
    property Process outputsProc: Process {
        command: ["niri", "msg", "--json", "outputs"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.outputs = JSON.parse(text); }
                catch (e) { console.warn("Niri: bad outputs json:", e); }
            }
        }
    }
}
