pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Live Wayfire compositor state (outputs, workspaces, windows) plus the
// actions the shell needs, via scripts/wayfire-bridge.py -- Wayfire's IPC
// socket speaks length-prefixed binary JSON, which Process/SplitParser
// can't, so the bridge translates to one JSON snapshot per line.
//
// Needs the `ipc` and `ipc-rules` plugins in wayfire.ini.
//
// outputs: [{ id, name, x, y, width, height, wsX, wsY, gridWidth, gridHeight }]
//          (layout-space, logical px; wsX/wsY = current workspace)
// views:   [{ id, appId, title, output, outputId, x, y, width, height,
//             wsX, wsY, activated, minimized, fullscreen, sticky, onTop,
//             focusTs }]
//          (sticky = on every workspace, onTop = always on top; wm-actions)
//          (x/y relative to the output's *current* workspace, so a view on
//           another workspace sits off-screen by whole output sizes)
// focusedOutput: name of Wayfire's focused output (follows the cursor with
//          the follow-focus plugin; updated on output-gain-focus)
Singleton {
    id: root

    property var outputs: []
    property var views: []
    property string focusedOutput: ""
    readonly property bool connected: bridge.running

    function output(name) {
        for (var i = 0; i < outputs.length; i++) {
            if (outputs[i].name === name) return outputs[i];
        }
        return null;
    }

    function view(id) {
        for (var i = 0; i < views.length; i++) {
            if (views[i].id === id) return views[i];
        }
        return null;
    }

    // Windows on an output's current workspace (minimized ones included).
    function viewsOnActiveWorkspace(outputName) {
        var o = output(outputName);
        if (!o) return [];
        return views.filter(v => v.output === outputName && v.wsX === o.wsX && v.wsY === o.wsY);
    }

    // The window the bar should describe for an output: the globally active
    // one if it's on that output's current workspace, otherwise the most
    // recently focused one there, otherwise null (just the desktop).
    function focusedOn(outputName) {
        var vs = viewsOnActiveWorkspace(outputName).filter(v => !v.minimized);
        var best = null;
        for (var i = 0; i < vs.length; i++) {
            if (vs[i].activated) return vs[i];
            if (!best || vs[i].focusTs > best.focusTs) best = vs[i];
        }
        return best;
    }

    function focus(view) {
        if (!view) return false;
        send({ focus: view.id });
        return true;
    }
    function minimize(view) {
        if (view) send({ method: "wm-actions/set-minimized", data: { view_id: view.id, state: true } });
    }
    // Where the genie minimize effect (layer-slide plugin) sends a window:
    // a rect in output-local logical px.
    function setMinimizeHint(view, x, y, width, height) {
        if (view) send({ method: "layer-slide/set-minimize-hint", data: {
            "view-id": view.id, x: Math.round(x), y: Math.round(y),
            width: Math.round(width), height: Math.round(height) } });
    }
    function close(view) {
        if (view) send({ method: "window-rules/close-view", data: { id: view.id } });
    }
    function setWorkspace(outputName, x, y) {
        var o = output(outputName);
        if (o) send({ method: "vswitch/set-workspace", data: { x: x, y: y, "output-id": o.id } });
    }

    function send(request) {
        if (bridge.running) bridge.write(JSON.stringify(request) + "\n");
    }

    Process {
        id: bridge
        command: ["python3", "-I", Quickshell.shellPath("scripts/wayfire-bridge.py")]
        running: true
        stdinEnabled: true
        stdout: SplitParser {
            onRead: data => {
                try {
                    var state = JSON.parse(data);
                    root.outputs = state.outputs;
                    root.views = state.views;
                    root.focusedOutput = state.focusedOutput || "";
                } catch (e) {
                    console.warn("Wayfire: bad snapshot:", e);
                }
            }
        }
        stderr: SplitParser {
            onRead: data => console.warn(data)
        }
        // Wayfire restarting/reloading its ipc plugin drops the socket;
        // the bridge exits on that, so just keep trying to come back.
        onExited: restartTimer.start()
    }
    Timer {
        id: restartTimer
        interval: 2000
        onTriggered: bridge.running = true
    }
}
