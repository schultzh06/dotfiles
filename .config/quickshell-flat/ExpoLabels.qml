pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Feeds the patched Wayfire expo's workspace labels (expo-labels.patch in
// ~/.local/lib/wayfire/): keeps $XDG_RUNTIME_DIR/quickshell-flat/
// expo-labels.json up to date with
//   { accent: "#rrggbb", names: WorkspaceNames.names,
//     icons: { "<app id, lowercase>": "<png path>" } }
// The plugin re-reads it whenever expo opens and lists each workspace's
// windows itself. Icons use the same app-id -> icon mapping as the taskbar
// (Apps, incl. its class aliasing), rendered to PNG by scripts/icon-png.py
// (cairo can't load Papirus' SVGs) into ~/.cache/quickshell-flat/expo-icons.
Singleton {
    id: root

    readonly property string path:
        (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/quickshell-flat/expo-labels.json"
    readonly property string cacheDir: Quickshell.env("HOME") + "/.cache/quickshell-flat/expo-icons"

    // Icon name -> PNG path ("" = not found), filled by icon-png.py.
    property var pngs: ({})

    // App id (lowercase) -> icon name, from the taskbar's entries.
    readonly property var iconNames: {
        var map = {};
        var entries = Apps.entries;
        for (var i = 0; i < entries.length; i++) {
            var e = entries[i];
            if (e.glyph) continue;
            var icon = e.icon || e.appIdKey;
            if (!icon) continue;
            map[e.appIdKey.toLowerCase()] = icon;
            for (var j = 0; j < e.toplevels.length; j++) {
                var id = (e.toplevels[j].appId || "").toLowerCase();
                if (id) map[id] = icon;
            }
        }
        return map;
    }

    readonly property string json: {
        var icons = {};
        for (var id in root.iconNames) {
            var png = root.pngs[root.iconNames[id]];
            if (png) icons[id] = png;
        }
        return JSON.stringify({
            accent: Theme.accent.toString(),
            names: WorkspaceNames.names,
            icons: icons
        });
    }

    onIconNamesChanged: resolve()
    onJsonChanged: writeTimer.restart()
    Component.onCompleted: { resolve(); writeTimer.restart(); }

    // Render any icon names not seen yet; one run at a time.
    property var _pending: []
    function resolve() {
        var want = [];
        for (var id in root.iconNames) {
            var name = root.iconNames[id];
            if (root.pngs[name] === undefined && want.indexOf(name) < 0) want.push(name);
        }
        if (want.length === 0) return;
        if (renderer.running) { root._pending = want; return; }
        renderer.command = ["python3", "-I", Quickshell.shellPath("scripts/icon-png.py"),
            root.cacheDir, "Papirus-Dark"].concat(want);
        renderer.running = true;
    }

    Process {
        id: renderer
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.pngs = Object.assign({}, root.pngs, JSON.parse(text));
                } catch (e) {
                    console.warn("ExpoLabels: bad icon-png output:", e);
                }
            }
        }
        onExited: if (root._pending.length) { root._pending = []; root.resolve(); }
    }

    Timer {
        id: writeTimer
        interval: 300
        onTriggered: Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf %s "$2" > "$1.tmp" && mv "$1.tmp" "$1"',
            "sh", root.path, root.json])
    }
}
