import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import "../"

// Bluetooth launcher: the dropdown just opens a floating kitty running the
// fzf-based bt() from ~/.zshrc (bt / bt off / bt scan / bt rm) -- device
// picking stays in that one place. The icon itself is live via
// Quickshell.Bluetooth: blue while something's connected, grey otherwise.
// (Named BluetoothPill so it doesn't shadow the Quickshell.Bluetooth
// singleton.)
Pill {
    id: root
    horizontalPadding: 6

    property bool menuOpen: false

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool powered: adapter !== null && adapter.enabled
    readonly property var connected: Bluetooth.devices.values.filter(d => d.connected)

    tooltipText: {
        if (menuOpen) return "";
        if (!powered) return "Bluetooth off";
        if (connected.length === 0) return "Bluetooth: nothing connected";
        return "Bluetooth: " + connected.map(d => d.name).join(", ");
    }

    onClicked: menuOpen = !menuOpen

    // Keeps the window up only if bt() failed (or the fzf pick was
    // cancelled -- indistinguishable from outside), so errors stay readable.
    function runBt(arg) {
        Quickshell.execDetached(["kitty", "--class", "kitty-float",
            "-o", "remember_window_size=no", "-o", "initial_window_width=80c", "-o", "initial_window_height=20c",
            "-e", "zsh", "-ic", "bt " + arg + " && sleep 1 || read -sk1 '?press any key to close'"]);
    }

    Text {
        font.family: Theme.iconFontFamily
        font.pixelSize: 13
        text: String.fromCodePoint(!root.powered ? 0xF00B2                    // bluetooth-off
            : root.connected.length > 0 ? 0xF00B1 : 0xF00AF)                  // bluetooth-connect / bluetooth
        color: root.powered && root.connected.length > 0 ? Theme.blue : Theme.overlay0
        Behavior on color { ColorAnimation { duration: Theme.animMed } }
    }

    BarDropdown {
        anchorItem: root
        open: root.menuOpen
        options: [
            { key: "",     label: "Connect",       glyph: 0xF00B1, action: true },
            { key: "off",  label: "Disconnect",    glyph: 0xF0338, action: true }, // link-off
            { key: "scan", label: "Scan & pair",   glyph: 0xF0349, action: true }, // magnify
            { key: "rm",   label: "Forget device", glyph: 0xF01B4, action: true }  // delete
        ]
        onDismissed: root.menuOpen = false
        onSelected: option => {
            root.menuOpen = false;
            root.runBt(option.key);
        }
    }
}
