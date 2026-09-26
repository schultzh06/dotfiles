pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Shared state for the two mutually exclusive tunnels -- the Tailscale exit
// node (tsx() in ~/.zshrc) and Proton (wg-quick "proton") -- polled from
// scripts/vpn-status.sh. One poller for every monitor's bar. The toggles
// run in a floating terminal because both need sudo, and each one brings
// the other tunnel down first.
QtObject {
    id: root

    property string exitHost: "-"
    property bool exitOnline: false
    property bool protonUp: false
    // Whether *some* outbound REJECT kill switch is in place (tsx's or
    // Proton's PostUp one -- indistinguishable without root).
    property string killswitch: "unknown"   // on | off | unknown

    readonly property bool exitOn: exitHost !== "-"
    readonly property bool ksOn: killswitch === "on"
    // A kill switch with neither tunnel up blocks all traffic.
    readonly property bool strandedKillswitch: ksOn && !exitOn && !protonUp

    function refresh() { poller.running = true; }

    function toggleExitNode() {
        _runInTerminal("ip link show dev proton &>/dev/null && sudo wg-quick down proton; tsx");
    }

    function toggleProton() {
        _runInTerminal("if ip link show dev proton &>/dev/null; then sudo wg-quick down proton; "
            + "else tailscale set --exit-node=; _tsx_fw del; sudo wg-quick up proton; fi; "
            + "printf 'public IP: '; curl -s --max-time 5 https://ifconfig.me; echo");
    }

    function _runInTerminal(script) {
        if (toggler.running) return;
        toggler.command = ["kitty", "--class", "kitty-float", "-o", "remember_window_size=no", "-o", "initial_window_width=105c", "-o", "initial_window_height=32c", "-e", "zsh", "-ic",
            script + "; read -sk1 '?press any key to close'"];
        toggler.running = true;
    }

    function _parse(text) {
        const f = text.trim().split(/\s+/);
        if (f.length < 4) return;
        exitHost = f[0];
        exitOnline = f[1] === "1";
        killswitch = f[2];
        protonUp = f[3] === "1";
    }

    property Process poller: Process {
        command: ["bash", Quickshell.shellPath("scripts/vpn-status.sh")]
        stdout: StdioCollector { onStreamFinished: root._parse(this.text) }
    }

    property Process toggler: Process {
        onExited: root.refresh()
    }

    property Timer timer: Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
