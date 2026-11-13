pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Idle mode shared by every monitor's bar (modules/Idle.qml), layered on
// top of hypridle (~/.config/hypr/hypridle-wayfire.conf + scripts/idle-wayfire.sh):
//   normal    -- hypridle as configured
//   nosuspend -- dim/lock/screen-off as usual, but never suspend. Just a
//                flag file the idle script checks before suspending.
//   awake     -- every Idle pill enables a Wayland IdleInhibitor, so
//                hypridle never fires at all. Optionally timed
//                (awakeUntil); reverts to normal when it runs out.
//
// Both modes live in flag files under $XDG_RUNTIME_DIR/hypr-idle, so they
// survive shell restarts/crashes and output teardown on suspend, and are
// cleared on logout/reboot. "awake" holds its expiry (epoch seconds, 0 =
// indefinitely) and the idle script honors it too: the inhibitor alone
// stops working whenever the panel isn't visible (lock screen, outputs
// gone during suspend), and hypridle would dim/screen-off/suspend anyway.
QtObject {
    id: root

    property string mode: "normal"
    property real awakeUntil: 0     // ms epoch; 0 = indefinitely
    property real now: Date.now()

    readonly property bool keepAwake: mode === "awake"
    readonly property int minutesLeft: awakeUntil > 0
        ? Math.max(0, Math.ceil((awakeUntil - now) / 60000)) : 0

    readonly property string stateDir:
        (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/hypr-idle"
    readonly property string flagFile: stateDir + "/nosuspend"
    readonly property string awakeFile: stateDir + "/awake"

    // minutes only applies to "awake"; 0 = until turned off.
    function setMode(target, minutes) {
        mode = target;
        awakeUntil = target === "awake" && minutes > 0 ? Date.now() + minutes * 60000 : 0;
        now = Date.now();
        // $1 = dir, $2 = mode, $3 = awake expiry in epoch seconds
        Quickshell.execDetached(["sh", "-c",
            'mkdir -p "$1" && rm -f "$1/nosuspend" "$1/awake"; ' +
            'case "$2" in nosuspend) touch "$1/nosuspend" ;; awake) echo "$3" >"$1/awake" ;; esac',
            "sh", stateDir, target, String(Math.floor(awakeUntil / 1000))]);
    }

    function lockNow() { Quickshell.execDetached(["loginctl", "lock-session"]); }
    function suspendNow() { Quickshell.execDetached([Quickshell.env("HOME") + "/.config/quickshell-flat/scripts/suspend.sh"]); }

    // Restore the mode left by a previous shell instance. Prints
    // "awake <until>" or "nosuspend"; an expired timed awake is dropped.
    property Process restore: Process {
        running: true
        command: ["sh", "-c",
            'if [ -e "$1/awake" ]; then u=$(cat "$1/awake"); ' +
            'if [ "${u:-0}" -eq 0 ] 2>/dev/null || [ "$u" -gt "$(date +%s)" ] 2>/dev/null; then echo "awake $u"; exit; fi; ' +
            'rm -f "$1/awake"; fi; [ -e "$1/nosuspend" ] && echo nosuspend',
            "sh", root.stateDir]
        stdout: SplitParser {
            onRead: line => {
                if (root.mode !== "normal") return;
                const parts = line.trim().split(" ");
                if (parts[0] === "awake") {
                    const until = Number(parts[1]) || 0;
                    root.awakeUntil = until > 0 ? until * 1000 : 0;
                    root.now = Date.now();
                    root.mode = "awake";
                } else if (parts[0] === "nosuspend") {
                    root.mode = "nosuspend";
                }
            }
        }
    }

    property Timer countdown: Timer {
        interval: 15000
        repeat: true
        running: root.awakeUntil > 0
        onTriggered: {
            root.now = Date.now();
            if (root.now >= root.awakeUntil) root.setMode("normal", 0);
        }
    }
}
