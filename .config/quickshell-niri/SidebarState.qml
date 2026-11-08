pragma Singleton
import QtQuick

// Which screen's sidebar is open ("" = none). Toggled by the bar's Arch
// tile (and `ipc call sidebar toggle`); closed by the outside-click
// catcher, Escape, or anything in the sidebar that launches something.
QtObject {
    id: root
    property string openOn: ""

    function toggle(screenName) {
        root.openOn = root.openOn === screenName ? "" : screenName;
    }
    function close() {
        root.openOn = "";
    }
}
