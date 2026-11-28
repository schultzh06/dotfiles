pragma Singleton
import QtQuick

// Which screen's sidebar is open ("" = none). Toggled by the panel's Arch
// tile and stats pill; closed by the sidebar's outside-click catcher.
QtObject {
    id: root
    property string openOn: ""
    // Height of the open sidebar's window (set by shell.qml), so the
    // Top-layer catcher can cut it out of its input region.
    property int height: 0

    function toggle(screenName) {
        MenuState.close();
        root.openOn = root.openOn === screenName ? "" : screenName;
    }
    function close() {
        // A dropdown opened from one of the sidebar's tiles would otherwise
        // stay up with nothing under it.
        MenuState.close();
        root.openOn = "";
    }
}
