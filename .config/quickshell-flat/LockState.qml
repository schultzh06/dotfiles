pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam

// Lock screen state + PAM auth. The lock itself (WlSessionLock + surfaces)
// is LockScreen.qml; `qs -p ~/.config/quickshell-flat ipc call lock lock`
// (scripts/lock.sh, hypridle's lock_cmd) calls lock().
//
// `locked` lives in PersistentProperties so a hot reload while locked
// re-creates the lock still locked (WlSessionLock is Reloadable and takes
// the old lock over) instead of resetting to false and unlocking.
//
// A full restart or crash loses PersistentProperties, so the lock is also
// mirrored to $XDG_RUNTIME_DIR/quickshell-flat/locked: a new instance that
// finds it locks again at once (taking over Wayfire's crashed-lock screen),
// and scripts/run.sh restarts a dead qs. Cleared only on a real unlock.
//
// One password buffer is shared by every screen's surface: whichever lock
// surface the compositor gives keyboard focus to feeds it, and the main
// screen's field just displays it.
QtObject {
    id: root

    property PersistentProperties persist: PersistentProperties {
        reloadableId: "lockState"
        property bool locked: false
    }
    readonly property bool locked: persist.locked

    // Screen that gets the clock, input and media; the rest only show the
    // wallpaper. First connected of these, else the first screen.
    readonly property var preferredScreens: ["HDMI-A-1", "DP-1"]
    readonly property string mainScreen: {
        var names = Quickshell.screens.map(s => s.name);
        for (var i = 0; i < preferredScreens.length; i++)
            if (names.indexOf(preferredScreens[i]) >= 0) return preferredScreens[i];
        return names.length ? names[0] : "";
    }

    property string buffer: ""
    property bool checking: false
    property bool failed: false     // last attempt was wrong (until typing again)
    property int failCount: 0
    property string message: ""     // PAM error text (e.g. faillock), if any
    property bool unlocking: false  // success: content fades, then unlock
    // A fresh lock (IPC) fades the surfaces in over the live desktop:
    // Wayfire's session-lock keeps rendering everything below the LOCK
    // layer, so a translucent lock surface shows the desktop through it.
    // Relocks after a crash/restart and hot reloads skip the fade, so the
    // desktop never shows through a lock that was already up.
    property bool fadingIn: false
    // The lock surfaces are fully opaque (not fading in or out).
    readonly property bool covering: locked && !fadingIn && !unlocking

    signal failedAttempt()

    readonly property string lockFlag:
        (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/quickshell-flat/locked"

    function lock(fade) {
        if (persist.locked) return;
        reset();
        failCount = 0;
        fadingIn = fade === true;
        if (fadingIn) fadeInTimer.restart();
        persist.locked = true;
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")" && touch "$1"', "sh", lockFlag]);
    }

    // Re-lock after a restart/crash that happened while locked.
    property Process relockProbe: Process {
        running: true
        command: ["test", "-e", root.lockFlag]
        onExited: code => { if (code === 0) root.lock(); }
    }

    function reset() {
        buffer = "";
        checking = false;
        failed = false;
        message = "";
        unlocking = false;
    }

    function submit() {
        if (checking || unlocking || buffer.length === 0) return;
        checking = true;
        failed = false;
        message = "";
        if (!pam.start()) {
            checking = false;
            message = "Couldn't start authentication";
        }
    }

    // Keys from any lock surface.
    function key(event) {
        if (unlocking) { event.accepted = true; return; }
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            submit();
        } else if (event.key === Qt.Key_Backspace) {
            if (checking) return;
            buffer = (event.modifiers & Qt.ControlModifier) ? "" : buffer.slice(0, -1);
            failed = false;
        } else if (event.key === Qt.Key_Escape) {
            if (!checking) buffer = "";
            failed = false;
        } else if (event.text.length > 0 && event.text.charCodeAt(0) >= 32 && !checking) {
            buffer += event.text;
            failed = false;
        } else {
            return;
        }
        event.accepted = true;
    }

    property PamContext pam: PamContext {
        // Same stack hyprlock uses (/etc/pam.d/hyprlock includes login).
        config: "login"
        onPamMessage: {
            if (responseRequired) respond(root.buffer);
            else if (messageIsError) root.message = message;
        }
        onCompleted: result => {
            root.checking = false;
            if (result === PamResult.Success) {
                root.unlocking = true;
                unlockTimer.restart();
            } else {
                root.buffer = "";
                root.failed = true;
                root.failCount += 1;
                if (result === PamResult.MaxTries && root.message === "")
                    root.message = "Too many attempts";
                root.failedAttempt();
            }
        }
        onError: error => {
            root.checking = false;
            root.buffer = "";
            root.message = "Authentication error: " + PamError.toString(error);
        }
    }

    // Lets the content fade out before the surfaces go away.
    readonly property int fadeDuration: 450
    property Timer fadeInTimer: Timer {
        interval: root.fadeDuration + 30
        onTriggered: root.fadingIn = false
    }
    property Timer unlockTimer: Timer {
        interval: root.fadeDuration + 30
        onTriggered: {
            root.persist.locked = false;
            Quickshell.execDetached(["rm", "-f", root.lockFlag]);
            root.reset();
        }
    }
}
