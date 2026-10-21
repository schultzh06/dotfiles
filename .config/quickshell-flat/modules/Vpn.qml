import QtQuick
import QtQuick.Layouts
import Quickshell
import "../"

// Single shield pill for the two mutually exclusive tunnels (Tailscale exit
// node via tsx() in ~/.zshrc, Proton via wg-quick "proton"; see VpnState).
// Shows whichever is up; click opens a dropdown to pick exit node / Proton /
// off. Shouts red when the kill switch is left up with no tunnel (all
// traffic blocked) or the exit node is on but offline.
Pill {
    id: root
    horizontalPadding: 6

    readonly property string mode: VpnState.mode
    readonly property bool ksOn: VpnState.ksOn
    readonly property bool stranded: VpnState.strandedKillswitch
    readonly property bool menuOpen: dropdown.open

    // Material Design icons (Symbols Nerd Font)
    readonly property string glyph: String.fromCodePoint(
        mode === "proton" ? 0xF099D                                     // shield-lock
        : mode === "exit" ? (ksOn && VpnState.exitOnline ? 0xF0565 : 0xF0498) // shield-check / shield
        : (stranded ? 0xF0498 : 0xF099E))                               // shield / shield-off
    readonly property color statusColor: {
        if (mode === "off") return stranded ? Theme.red : Theme.overlay0;
        if (mode === "exit" && !VpnState.exitOnline) return Theme.red;
        return ksOn ? Theme.green : Theme.yellow;
    }

    tooltipText: {
        if (menuOpen) return "";
        if (mode === "proton")
            return "Proton VPN: up\nKill switch: " + VpnState.killswitch;
        if (mode === "exit")
            return "Exit node: " + VpnState.exitHost + (VpnState.exitOnline ? "" : " (offline)")
                + "\nKill switch: " + VpnState.killswitch;
        return stranded ? "VPN off — kill switch still up, traffic blocked" : "VPN off";
    }

    onClicked: dropdown.toggle()

    Text {
        font.family: Theme.iconFontFamily
        font.pixelSize: 13
        text: root.glyph
        color: root.statusColor
        Behavior on color { ColorAnimation { duration: Theme.animMed } }
    }

    Text {
        visible: root.mode !== "off"
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: Theme.subtext1
        text: root.mode === "proton" ? "Proton" : VpnState.exitHost
        elide: Text.ElideRight
        Layout.maximumWidth: 90
    }

    BarDropdown {
        id: dropdown
        anchorItem: root
        currentKey: root.mode
        options: [
            { key: "exit",   label: "Exit node", glyph: 0xF0565, color: root.statusColor },
            { key: "proton", label: "Proton",    glyph: 0xF099D, color: root.statusColor },
            { key: "off",    label: "Off",       glyph: 0xF099E, color: root.statusColor }
        ]
        onSelected: option => {
            // Re-picking "off" is still useful to clear a stranded kill
            // switch; otherwise it's a no-op.
            if (option.key !== root.mode || (option.key === "off" && root.stranded))
                VpnState.setMode(option.key);
            MenuState.close();
        }
    }
}
