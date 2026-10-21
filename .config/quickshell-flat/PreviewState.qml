pragma Singleton
import QtQuick

// Taskbar hover preview (modules/TaskPreview, drawn in its own Overlay
// window in shell.qml): which app's window cards are showing, on which
// screen, centred over which x. Hovering an icon shows it after a short
// settle so sweeping across the taskbar doesn't flash a preview per icon;
// once one is up, moving to another icon switches straight over. Leaving
// starts a grace period so the cursor can cross from the icon up onto the
// cards (two separate surfaces) without the preview closing under it.
QtObject {
    id: root
    property var entry: null
    property string screenName: ""
    property real anchorX: 0

    property var _pending: null
    property string _pendingScreen: ""
    property real _pendingX: 0
    property bool _iconHovered: false
    // Counted, not a bool: the card background and each card's own
    // MouseArea overlap, and their enter/exit events arrive in no fixed
    // order when moving between them.
    property int _popupHoverCount: 0

    function hover(entry, screenName, anchorX) {
        root._iconHovered = true;
        root._hideTimer.stop();
        root._pending = entry;
        root._pendingScreen = screenName;
        root._pendingX = anchorX;
        if (root.entry !== null) root._commit();
        else root._showTimer.restart();
    }

    function unhover() {
        root._iconHovered = false;
        root._showTimer.stop();
        if (root._popupHoverCount === 0) root._hideTimer.restart();
    }

    function notePopupHover(hovered) {
        root._popupHoverCount = Math.max(0, root._popupHoverCount + (hovered ? 1 : -1));
        if (root._popupHoverCount > 0) root._hideTimer.stop();
        else if (!root._iconHovered) root._hideTimer.restart();
    }

    function close() {
        root._showTimer.stop();
        root._hideTimer.stop();
        root._pending = null;
        root._popupHoverCount = 0;
        root.entry = null;
        root.screenName = "";
    }

    function _commit() {
        root.entry = root._pending;
        root.screenName = root._pendingScreen;
        root.anchorX = root._pendingX;
    }

    property Timer _showTimer: Timer {
        interval: 450
        onTriggered: root._commit()
    }
    property Timer _hideTimer: Timer {
        interval: 300
        onTriggered: root.close()
    }
}
