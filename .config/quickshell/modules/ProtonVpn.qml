import QtQuick
import QtQuick.Layouts
import "../"

// Proton VPN (wg-quick "proton") status + toggle; see VpnState. Mutually
// exclusive with the Tailscale exit node widget next to it.
Pill {
    id: root
    horizontalPadding: 6

    readonly property bool up: VpnState.protonUp

    // Material Design icons (Symbols Nerd Font): lock when up, globe (web) when down
    readonly property string glyph: String.fromCodePoint(up ? 0xF033E : 0xF059F)
    readonly property color statusColor: !up ? Theme.overlay0
        : (VpnState.ksOn ? Theme.green : Theme.yellow)

    tooltipText: up
        ? "Proton VPN: up\nKill switch: " + VpnState.killswitch
        : "Proton VPN: down"

    onClicked: VpnState.toggleProton()

    Text {
        font.family: Theme.iconFontFamily
        font.pixelSize: 13
        text: root.glyph
        color: root.statusColor
        Behavior on color { ColorAnimation { duration: Theme.animMed } }
    }

    Text {
        visible: root.up
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: Theme.subtext1
        text: "Proton"
    }
}
