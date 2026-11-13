import QtQuick
import Quickshell
import Quickshell.Io
import "../"

// SliderRow bound to a brightnessctl device ("" = the first backlight-class device).
// Polls while visible (sysfs has no change notifications); hidden if the
// device doesn't exist. Devices with only a few levels (the keyboard
// backlight's max is 2) snap to them instead of sliding freely.
SliderRow {
    id: root
    property string device: ""
    property bool found: false
    visible: found

    readonly property var deviceArgs: device ? ["-d", device] : ["-c", "backlight"]

    onMoved: (v) => {
        root.value = v;
        Quickshell.execDetached(["brightnessctl", "-q"].concat(root.deviceArgs, ["set", Math.round(v * 100) + "%"]));
    }

    Process {
        id: probe
        command: ["brightnessctl", "-m"].concat(root.deviceArgs)
        stdout: SplitParser {
            // device,class,current,percent%,max
            onRead: data => {
                var f = data.trim().split(",");
                if (f.length < 5) return;
                root.found = true;
                var max = parseInt(f[4]);
                if (max > 0) root.value = parseInt(f[2]) / max;
                root.steps = max > 0 && max <= 10 ? max : 0;
            }
        }
    }
    Timer {
        interval: 2000
        repeat: true
        triggeredOnStart: true
        running: root.QsWindow.window ? root.QsWindow.window.visible : false
        onTriggered: probe.running = true
    }
}
