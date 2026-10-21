import QtQuick
import QtQuick.Layouts
import Quickshell.Hyprland
import "../"

// Shows the relevant focused-window title for one monitor: the globally
// active window if it's on this screen, otherwise the most recently
// activated window still open on this screen's active workspace, otherwise
// "Desktop". Reacts live to Hyprland's bindable properties -- no polling.
Pill {
    id: root
    required property string screenName
    interactive: false

    readonly property var hyprMonitor: {
        for (var i = 0; i < Hyprland.monitors.values.length; i++) {
            if (Hyprland.monitors.values[i].name === root.screenName) return Hyprland.monitors.values[i];
        }
        return null;
    }
    readonly property var activeWs: hyprMonitor ? hyprMonitor.activeWorkspace : null
    readonly property var wsToplevels: activeWs ? activeWs.toplevels.values : []
    readonly property var focusedHere: {
        for (var i = 0; i < wsToplevels.length; i++) {
            if (wsToplevels[i].activated) return wsToplevels[i];
        }
        return wsToplevels.length > 0 ? wsToplevels[wsToplevels.length - 1] : null;
    }
    readonly property string title: focusedHere ? focusedHere.title : "Desktop"

    // Strips the redundant " - AppName" / " — AppName" branding suffix
    // browsers and editors like to append, so the workspace/document name
    // is what's left to (potentially) get elided. Full, unshortened title
    // is still always available via the tooltip.
    readonly property var _brandingSuffix: /\s+[-—|]\s+(Mozilla Firefox|Firefox|Google Chrome|Chromium|Brave|Zen(?: Browser)?|Visual Studio Code|Code(?:\s*-\s*OSS)?)\s*$/i
    readonly property string displayTitle: root.title.replace(root._brandingSuffix, "")

    // Crossfade: the outgoing title fades out on top of the incoming one
    // fading in, both at once.
    property string _prevTitle: displayTitle
    onDisplayTitleChanged: {
        labelOld.text = root._prevTitle;
        root._prevTitle = root.displayTitle;
        fadeAnim.restart();
    }

    idleColor: Theme.alpha(Theme.surface0, 0.55)
    horizontalPadding: 10
    tooltipText: root.title

    Item {
        // Sized to the incoming title; clip keeps a longer outgoing title
        // inside the pill while its width animates.
        implicitWidth: Math.min(label.implicitWidth, 275)
        implicitHeight: label.implicitHeight
        Layout.maximumWidth: 275
        clip: true

        Text {
            id: label
            width: parent.width
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: Theme.subtext1
            text: root.displayTitle
            elide: Text.ElideRight
            maximumLineCount: 1
        }
        Text {
            id: labelOld
            width: Math.min(implicitWidth, 275)
            font: label.font
            color: label.color
            elide: Text.ElideRight
            maximumLineCount: 1
            opacity: 0
        }

        ParallelAnimation {
            id: fadeAnim
            NumberAnimation { target: labelOld; property: "opacity"; from: 1.0; to: 0.0; duration: Theme.animMed; easing.type: Theme.easeOutCubic }
            NumberAnimation { target: label; property: "opacity"; from: 0.0; to: 1.0; duration: Theme.animMed; easing.type: Theme.easeOutCubic }
        }
    }
}
