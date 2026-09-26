import QtQuick
import QtQuick.Layouts
import "../"

// Tailscale exit node + kill switch status (see tsx() in ~/.zshrc and
// VpnState). Dim when off; shouts when the kill switch is left up with no
// tunnel (all traffic blocked) or the exit node is on but unprotected/offline.
Pill {
    id: root
    horizontalPadding: 6

    readonly property bool exitOn: VpnState.exitOn
    readonly property bool ksOn: VpnState.ksOn
    readonly property bool stranded: VpnState.strandedKillswitch

    // Material Design icons (Symbols Nerd Font)
    readonly property string glyph: String.fromCodePoint(!exitOn
        ? (stranded ? 0xF0498 : 0xF099E)                     // shield / shield-off
        : (ksOn && VpnState.exitOnline ? 0xF0565 : 0xF0498)) // shield-check / shield
    readonly property color statusColor: {
        if (!exitOn) return stranded ? Theme.red : Theme.overlay0;
        if (!VpnState.exitOnline) return Theme.red;
        return ksOn ? Theme.green : Theme.yellow;
    }

    tooltipText: {
        if (!exitOn)
            return stranded ? "Exit node off — kill switch still up, traffic blocked"
                            : "Exit node off";
        return "Exit node: " + VpnState.exitHost + (VpnState.exitOnline ? "" : " (offline)")
            + "\nKill switch: " + VpnState.killswitch;
    }

    onClicked: VpnState.toggleExitNode()

    Text {
        font.family: Theme.iconFontFamily
        font.pixelSize: 13
        text: root.glyph
        color: root.statusColor
        Behavior on color { ColorAnimation { duration: Theme.animMed } }
    }

    Text {
        visible: root.exitOn
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: Theme.subtext1
        text: VpnState.exitHost
        elide: Text.ElideRight
        Layout.maximumWidth: 90
    }
}
