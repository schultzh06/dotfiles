pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

// Volume OSD state: watches the default sink and, on any volume/mute change
// (media keys via wpctl, the panel's scroll, pavucontrol...), shows the OSD
// on the screen with the focused window for `hideDelay` ms. Changes right
// after the default sink appears or switches are ignored, so startup and
// plugging in headphones don't flash it.
QtObject {
    id: root

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool ready: sink !== null && sink.audio !== null
    readonly property real volume: ready ? sink.audio.volume : 0
    readonly property bool muted: ready && sink.audio.muted
    readonly property int pct: Math.round(volume * 100)
    readonly property bool isBluetooth: ready && (sink.name || "").startsWith("bluez_output")

    // Screen name the OSD is showing on, "" when hidden.
    property string screenName: ""
    readonly property int hideDelay: 1500

    property PwObjectTracker tracker: PwObjectTracker { objects: [root.sink] }

    property bool _armed: false
    onSinkChanged: { _armed = false; armTimer.restart(); }
    property Timer armTimer: Timer {
        interval: 800
        running: true
        onTriggered: root._armed = true
    }

    onVolumeChanged: show()
    onMutedChanged: show()

    function show() {
        if (!_armed || !ready) return;
        var focused = Wayfire.views.find(v => v.activated);
        screenName = focused ? focused.output
            : (Quickshell.screens.length ? Quickshell.screens[0].name : "");
        hideTimer.restart();
    }

    property Timer hideTimer: Timer {
        interval: root.hideDelay
        onTriggered: root.screenName = ""
    }
}
