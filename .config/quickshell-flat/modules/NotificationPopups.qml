import QtQuick
import Quickshell.Services.Notifications
import "../"

// The popup column (window in shell.qml, top-right): one NotificationCard per
// NotificationState.popups entry, newest on top. Cards grow in and slide in
// from the right, and collapse + slide out when they close, so the window
// (sized to this column) resizes smoothly. The timeout pauses while hovered
// or while a reply is being typed; a replacement (same id, `gen` bumped)
// restarts it.
Column {
    id: root
    width: 380
    readonly property bool replying: {
        for (var i = 0; i < children.length; i++)
            if (children[i].replying) return true;
        return false;
    }

    Repeater {
        model: NotificationState.popups
        delegate: Item {
            id: slot
            required property int nid
            required property int gen
            readonly property bool replying: card.replying

            width: root.width
            height: (card.implicitHeight + 8) * shown
            clip: true
            property real shown: 0
            property real slide: 1
            property bool closing: false

            Component.onCompleted: {
                card.notif = NotificationState.live[nid] || null;
                enter.start();
            }
            onGenChanged: if (!closing) timeout.restart()

            ParallelAnimation {
                id: enter
                NumberAnimation { target: slot; property: "shown"; to: 1; duration: Theme.animMed; easing.type: Theme.easeOutCubic }
                NumberAnimation { target: slot; property: "slide"; to: 0; duration: Theme.animSlow; easing.type: Theme.easeOutExpo }
            }
            SequentialAnimation {
                id: exit
                NumberAnimation { target: slot; property: "slide"; to: 1; duration: Theme.animMed; easing.type: Easing.InCubic }
                NumberAnimation { target: slot; property: "shown"; to: 0; duration: Theme.animFast; easing.type: Easing.InOutCubic }
                ScriptAction { script: NotificationState.removePopup(slot.nid) }
            }

            // expired: timed out / pushed out (vs. dismissed by the user).
            function close(expired) {
                if (closing) return;
                closing = true;
                timeout.stop();
                // Freeze the content: the Notification object goes away
                // once it's closed, mid-animation.
                if (card.notif) card.entry = NotificationState.snapshot(card.notif);
                var n = card.notif;
                card.notif = null;
                if (n) NotificationState.closePopup(slot.nid, expired);
                enter.stop();
                exit.start();
            }

            Timer {
                id: timeout
                interval: card.notif ? NotificationState.timeoutFor(card.notif) : 0
                running: interval > 0 && !slot.closing && !card.hovered && !card.replying
                onTriggered: slot.close(true)
            }
            Connections {
                target: NotificationState
                function onPopupClosing(id) { if (id === slot.nid) slot.close(false); }
                function onPopupOverflow(id) { if (id === slot.nid) slot.close(true); }
            }

            NotificationCard {
                id: card
                popup: true
                width: parent.width
                x: slot.slide * (parent.width + 16)
                opacity: 1 - slot.slide * 0.6
                onCloseRequested: slot.close(false)
                onActivated: {
                    if (card.notif) NotificationState.activate(slot.nid);
                    slot.close(false);
                }
            }
        }
    }
}
