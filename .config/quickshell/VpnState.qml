pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Shared state for the two mutually exclusive tunnels -- the Tailscale exit
// node (tsx() in ~/.zshrc) and Proton (wg-quick "proton") -- polled from
// scripts/vpn-status.sh. One poller for every monitor's bar. Mode switches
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

    // Which tunnel is up: "exit" | "proton" | "off". Proton wins if both
    // somehow are, since its routes take over anyway.
    readonly property string mode: protonUp ? "proton" : (exitOn ? "exit" : "off")

    // Switch to a tunnel (or none), bringing the other one down first. "off"
    // also clears a stranded tsx kill switch.
    function setMode(target) {
        const protonDown = "ip link show dev proton &>/dev/null && sudo wg-quick down proton; ";
        const exitSet = "tailscale status --json | jq -e '.ExitNodeStatus' >/dev/null 2>&1";
        const showIp = "printf 'public IP: '; curl -s --max-time 5 https://ifconfig.me; echo";
        if (target === "exit") {
            _runInTerminal(protonDown + exitSet + " || tsx");
        } else if (target === "proton") {
            _runInTerminal("if ! ip link show dev proton &>/dev/null; then "
                + "tailscale set --exit-node=; _tsx_fw del; sudo wg-quick up proton; fi; " + showIp);
        } else {
            _runInTerminal(protonDown + "tailscale set --exit-node=; _tsx_fw del; " + showIp);
        }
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
