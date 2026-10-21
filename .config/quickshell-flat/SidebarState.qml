pragma Singleton
import QtQuick

// Which screen's sidebar is open ("" = none). Toggled by the panel's Arch
// tile and stats pill; closed by the sidebar's outside-click catcher.
QtObject {
    id: root
    property string openOn: ""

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
