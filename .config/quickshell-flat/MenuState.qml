pragma Singleton
import QtQuick

// The panel's one open menu: either the taskbar's window/pin menu (`entry`)
// or a pill's dropdown (`dropdown`, the pill Item; see BarDropdown). Both
// are their own Overlay-layer windows, and `screenName` drives the shared
// outside-click catcher in shell.qml, which closes whichever is open.
QtObject {
    id: root
    property var entry: null
    property var dropdown: null
    property string screenName: ""
    property real anchorX: 0
    readonly property bool isOpen: entry !== null || dropdown !== null

    // Clicks inside the sidebar never reach the catcher (it's under the
    // sidebar), so the sidebar closes dropdowns on press itself. Remember
    // what that just closed, so the click that follows the press on the
    // same toggle doesn't immediately reopen it.
    property var _lastClosed: null
    property real _lastClosedAt: 0

    function open(entry, screenName, anchorX) {
        SidebarState.close();
        root.dropdown = null;
        root.entry = entry;
        root.screenName = screenName;
        root.anchorX = anchorX;
    }

    function toggleDropdown(owner, screenName) {
        if (root.dropdown === owner) {
            root.close();
            return;
        }
        if (owner === root._lastClosed && Date.now() - root._lastClosedAt < 400) return;
        root.entry = null;
        root.dropdown = owner;
        root.screenName = screenName;
    }

    function close() {
        if (root.dropdown) {
            root._lastClosed = root.dropdown;
            root._lastClosedAt = Date.now();
        }
        root.entry = null;
        root.dropdown = null;
        root.screenName = "";
    }
}
