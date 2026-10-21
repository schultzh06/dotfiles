pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Idle mode shared by every monitor's bar (modules/Idle.qml), layered on
// top of hypridle (~/.config/hypr/hypridle.conf + scripts/idle.sh):
//   normal    -- hypridle as configured
//   nosuspend -- dim/lock/screen-off as usual, but never suspend. Just a
//                flag file idle.sh checks before suspending, so it
//                survives a shell reload.
//   awake     -- every Idle pill enables a Wayland IdleInhibitor, so
//                hypridle never fires at all. Optionally timed
//                (awakeUntil); reverts to normal when it runs out.
// "awake" deliberately doesn't survive a shell restart -- the inhibitor
// dies with the process anyway, and silently re-arming it is how a laptop
// ends up never sleeping.
QtObject {
    id: root

    property string mode: "normal"
    property real awakeUntil: 0     // ms epoch; 0 = indefinitely
    property real now: Date.now()

    readonly property bool keepAwake: mode === "awake"
    readonly property int minutesLeft: awakeUntil > 0
        ? Math.max(0, Math.ceil((awakeUntil - now) / 60000)) : 0

    readonly property string flagFile:
        (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/hypr-idle/nosuspend"

    // minutes only applies to "awake"; 0 = until turned off.
    function setMode(target, minutes) {
        mode = target;
        awakeUntil = target === "awake" && minutes > 0 ? Date.now() + minutes * 60000 : 0;
        now = Date.now();
        Quickshell.execDetached(target === "nosuspend"
            ? ["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && touch \"$1\"", "sh", flagFile]
            : ["rm", "-f", flagFile]);
    }

    function lockNow() { Quickshell.execDetached(["loginctl", "lock-session"]); }
    function suspendNow() { Quickshell.execDetached(["systemctl", "suspend"]); }

    // Pick up a "No suspend" left set by a previous shell instance.
    property Process flagProbe: Process {
        running: true
        command: ["test", "-e", root.flagFile]
        onExited: code => { if (code === 0 && root.mode === "normal") root.mode = "nosuspend"; }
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
