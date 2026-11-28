pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Workspace names, per output: plain numbers (1..9 on the 3x3 grid) unless
// renamed. Renaming is `ipc call workspaces rename` (Super+N in
// wayfire.ini): a text field for the focused output's current workspace
// (modules/WorkspaceRename.qml). Names last the login session: kept in
// $XDG_RUNTIME_DIR (survives shell restarts, cleared on reboot/logout).
//
// Also drives the workspace OSD (modules/WorkspaceOsd.qml): on every
// workspace switch, that output's workspace name shows briefly at the top
// of it.
Singleton {
    id: root

    // Custom names only: { "<output>:<n>": "name" }, n 1-based.
    property var names: ({})

    // OSD: screen it's showing on ("" = hidden) and its workspace number.
    property string osdScreen: ""
    property int osdIndex: 0
    readonly property int osdDuration: 1200

    // Rename field: screen it's open on ("" = closed) and which workspace.
    property string renamingOn: ""
    property int renamingIndex: 0

    // 1-based number of workspace (x, y) on an output's grid.
    function indexOf(output, x, y) {
        return y * output.gridWidth + x + 1;
    }
    function currentIndex(outputName) {
        var o = Wayfire.output(outputName);
        return o ? indexOf(o, o.wsX, o.wsY) : 0;
    }
    function customName(outputName, n) {
        return root.names[outputName + ":" + n] || "";
    }
    function nameOf(outputName, n) {
        return customName(outputName, n) || String(n);
    }

    // Empty (or just the number) resets to the number.
    function setName(outputName, n, name) {
        var copy = Object.assign({}, root.names);
        var key = outputName + ":" + n;
        name = (name || "").trim();
        if (name.length === 0 || name === String(n)) delete copy[key];
        else copy[key] = name;
        root.names = copy;
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf %s "$2" > "$1"',
            "sh", root.storePath, JSON.stringify(copy)]);
    }

    // Shows the OSD for an output's current workspace. `delayed` (workspace
    // switches) waits Theme.workspaceOsdDelay so it comes down as Wayfire's
    // switch / expo zoom finishes, not as it starts; another switch during
    // the wait restarts it.
    function show(outputName, delayed) {
        if (delayed) {
            root._pendingScreen = outputName;
            showTimer.restart();
            return;
        }
        showTimer.stop();
        root.osdIndex = root.currentIndex(outputName);
        root.osdScreen = outputName;
        hideTimer.restart();
    }
    property string _pendingScreen: ""
    Timer {
        id: showTimer
        interval: Theme.workspaceOsdDelay
        onTriggered: if (root.renamingOn !== root._pendingScreen) root.show(root._pendingScreen, false)
    }

    function startRename() {
        var out = Wayfire.focusedOutput
            || (Quickshell.screens.length ? Quickshell.screens[0].name : "");
        if (!out || !Wayfire.output(out)) return "";
        root.osdScreen = "";
        root.renamingIndex = root.currentIndex(out);
        root.renamingOn = out;
        return out;
    }
    function finishRename(text) {
        var out = root.renamingOn;
        if (!out) return;
        root.setName(out, root.renamingIndex, text);
        root.renamingOn = "";
        root.show(out, false);
    }
    function cancelRename() {
        root.renamingOn = "";
    }

    // Switch detection: last seen workspace per output. The first snapshot
    // (and an output appearing) only records, so startup shows nothing.
    property var _seen: ({})
    Connections {
        target: Wayfire
        function onOutputsChanged() {
            var seen = {};
            for (var i = 0; i < Wayfire.outputs.length; i++) {
                var o = Wayfire.outputs[i];
                var ws = o.wsX + "," + o.wsY;
                seen[o.name] = ws;
                var before = root._seen[o.name];
                if (before !== undefined && before !== ws && root.renamingOn !== o.name)
                    root.show(o.name, true);
            }
            root._seen = seen;
        }
    }

    Timer {
        id: hideTimer
        interval: root.osdDuration
        onTriggered: root.osdScreen = ""
    }

    readonly property string storePath:
        (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/quickshell-flat/workspace-names.json"
    FileView {
        id: store
        path: root.storePath
        preload: true
        printErrors: false
    }
    Connections {
        target: store
        function onLoadedOrAsyncChanged() {
            if (!store.loaded) return;
            try {
                var parsed = JSON.parse(store.text());
                if (parsed && typeof parsed === "object") root.names = parsed;
            } catch (e) {}
        }
    }

    IpcHandler {
        target: "workspaces"
        // Open the rename field on the focused output.
        function rename(): string {
            return root.startRename() || "no output";
        }
        // Current workspace name of the focused output.
        function current(): string {
            var out = Wayfire.focusedOutput;
            return out ? root.nameOf(out, root.currentIndex(out)) : "";
        }
    }
}
