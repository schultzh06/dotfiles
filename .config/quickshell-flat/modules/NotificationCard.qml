import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications
import "../"

// One notification, in the panel's flat style: mantle card, surface0 border,
// a 2px left edge in the accent (overlay0 for low urgency, red for
// critical), app icon + name + time, summary, body (StyledText: apps send
// <b>/<i>/<a>), optional progress bar (`value` hint), action buttons and an
// inline reply field.
//
// Used by the popups (`popup: true`: live Notification, hover pauses the
// timeout) and by the sidebar history (`entry`: a NotificationState
// snapshot; actions only while it's still live).
Item {
    id: root

    // Either a live notification...
    property var notif: null
    // ...or a history snapshot (NotificationState.history element).
    property var entry: null
    property bool popup: false
    property bool compact: false

    readonly property bool isLive: notif !== null
    readonly property string appName: isLive ? (notif.appName || "") : (entry ? entry.appName : "")
    readonly property string appIcon: isLive ? (notif.appIcon || "") : (entry ? entry.appIcon : "")
    readonly property string desktopEntry: isLive ? (notif.desktopEntry || "") : (entry ? (entry.desktopEntry || "") : "")
    readonly property string image: isLive ? (notif.image || "") : (entry ? entry.image : "")
    readonly property string summary: isLive ? (notif.summary || "") : (entry ? entry.summary : "")
    readonly property string body: isLive ? (notif.body || "") : (entry ? entry.body : "")
    readonly property string urgency: isLive ? NotificationState.urgencyName(notif.urgency) : (entry ? entry.urgency : "normal")
    readonly property var actions: isLive ? notif.actions.filter(a => a.identifier !== "default" && a.text) : []
    readonly property bool canReply: isLive && notif.hasInlineReply
    readonly property real progress: {
        if (!isLive || !notif.hints) return -1;
        var v = notif.hints.value;
        return v === undefined || v === null ? -1 : Math.max(0, Math.min(100, v)) / 100;
    }
    property double time: entry ? entry.time : Date.now()

    readonly property color edgeColor: urgency === "critical" ? Theme.red
        : urgency === "low" ? Theme.overlay0 : Theme.accent
    readonly property bool hovered: hover.hovered
    property bool replying: false

    signal closeRequested()
    signal activated()

    implicitWidth: 380
    implicitHeight: content.implicitHeight + 20

    // The app's icon: a path/URL as is, else a theme name (falling back to
    // the desktop entry's icon).
    function iconSource() {
        var s = appIcon;
        if (s.startsWith("/")) return "file://" + s;
        if (s.indexOf("://") >= 0) return s;
        if (s !== "") return Quickshell.iconPath(s, true);
        if (desktopEntry !== "") {
            var de = DesktopEntries.byId(desktopEntry);
            if (de && de.icon) return Quickshell.iconPath(de.icon, true);
        }
        return "";
    }
    function imageSource() {
        var s = image;
        if (s.startsWith("/")) return "file://" + s;
        return s;
    }
    function ago(t) {
        var s = Math.max(0, Math.round((clock.now - t) / 1000));
        if (s < 45) return "now";
        if (s < 3600) return Math.round(s / 60) + "m";
        if (s < 86400) return Math.round(s / 3600) + "h";
        return Math.round(s / 86400) + "d";
    }
    QtObject {
        id: clock
        property double now: Date.now()
    }
    Timer {
        interval: 30000
        repeat: true
        running: !root.popup
        onTriggered: clock.now = Date.now()
    }

    HoverHandler { id: hover }

    Rectangle {
        anchors.fill: parent
        radius: Theme.pillRadius
        color: root.popup ? Theme.alpha(Theme.mantle, 0.92) : Theme.alpha(Theme.surface0, root.hovered ? 0.8 : 0.55)
        border.width: root.popup ? 1 : 0
        border.color: Theme.surface0
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
    }
    Rectangle {
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
        width: 2
        color: root.edgeColor
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
    }

    // Body click: the default action (then the card closes), else just
    // close. Right click closes; middle click closes every popup.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: root.isLive ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: mouse => {
            if (mouse.button === Qt.MiddleButton && root.popup) NotificationState.dismissAllPopups();
            else if (mouse.button === Qt.RightButton) root.closeRequested();
            else root.activated();
        }
    }

    ColumnLayout {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10; leftMargin: 14 }
        spacing: 6

        // Header: icon, app name, time, ×
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            IconImage {
                id: appIconImage
                visible: source != "" && status !== Image.Error
                implicitSize: 14
                source: root.iconSource()
            }
            Text {
                Layout.fillWidth: true
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.weight: Font.DemiBold
                color: Theme.overlay1
                text: root.appName || "Notification"
                elide: Text.ElideRight
            }
            Text {
                font.family: Theme.fontFamily
                font.pixelSize: 10
                color: Theme.overlay0
                text: root.popup ? "" : root.ago(root.time)
                visible: text !== ""
            }
            Text {
                font.family: Theme.iconFontFamily
                font.pixelSize: 11
                color: closeMouse.containsMouse ? Theme.accent : Theme.overlay0
                text: ""
                MouseArea {
                    id: closeMouse
                    anchors.fill: parent
                    anchors.margins: -5
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.closeRequested()
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            // App-supplied image (avatar, album art, screenshot thumbnail).
            Image {
                id: thumb
                visible: root.image !== "" && status === Image.Ready
                Layout.preferredWidth: 44
                Layout.preferredHeight: 44
                Layout.alignment: Qt.AlignTop
                source: root.imageSource()
                sourceSize { width: 88; height: 88 }
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: root.urgency === "critical" ? Theme.red : Theme.text
                    text: root.summary
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    maximumLineCount: root.compact ? 1 : 2
                    wrapMode: Text.Wrap
                }
                Text {
                    Layout.fillWidth: true
                    visible: root.body !== ""
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: root.urgency === "low" ? Theme.subtext0 : Theme.subtext1
                    linkColor: Theme.accent
                    text: root.body.replace(/\n/g, "<br>")
                    textFormat: Text.StyledText
                    wrapMode: Text.Wrap
                    maximumLineCount: root.compact ? 3 : 5
                    elide: Text.ElideRight
                    onLinkActivated: link => Qt.openUrlExternally(link)
                    HoverHandler {
                        enabled: parent.hoveredLink !== ""
                        cursorShape: Qt.PointingHandCursor
                    }
                }
            }
        }

        // `value` hint (volume/brightness/progress notifications).
        Rectangle {
            visible: root.progress >= 0
            Layout.fillWidth: true
            implicitHeight: 4
            radius: 2
            color: Theme.surface1
            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                radius: 2
                width: parent.width * Math.max(0, root.progress)
                color: root.edgeColor
                Behavior on width { NumberAnimation { duration: Theme.animFast; easing.type: Theme.easeOutCubic } }
            }
        }

        // Action buttons (+ Reply) as small flat pills.
        Flow {
            visible: root.actions.length > 0 || root.canReply
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: root.actions
                delegate: ActionButton {
                    required property var modelData
                    label: modelData.text
                    onClicked: {
                        NotificationState.invoke(root.notif.id, modelData.identifier);
                        // Resident notifications stay up after an action.
                        if (root.notif && !root.notif.resident) root.closeRequested();
                    }
                }
            }
            ActionButton {
                visible: root.canReply && !root.replying
                label: "Reply"
                onClicked: { root.replying = true; replyField.forceActiveFocus(); }
            }
        }

        // Inline reply. The popup window takes keyboard focus while this is open.
        Rectangle {
            visible: root.replying
            Layout.fillWidth: true
            implicitHeight: 28
            radius: Theme.pillRadius
            color: Theme.surface0
            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: Theme.underlineHeight
                color: Theme.accent
            }
            TextInput {
                id: replyField
                anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                verticalAlignment: TextInput.AlignVCenter
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: Theme.text
                selectionColor: Theme.alpha(Theme.accent, 0.4)
                clip: true
                Text {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    visible: replyField.text === ""
                    font: replyField.font
                    color: Theme.overlay0
                    text: root.isLive && root.notif.inlineReplyPlaceholder ? root.notif.inlineReplyPlaceholder : "Reply…"
                }
                Keys.onReturnPressed: send()
                Keys.onEnterPressed: send()
                Keys.onEscapePressed: { text = ""; root.replying = false; }
                function send() {
                    if (text.trim() === "") return;
                    NotificationState.reply(root.notif.id, text);
                    text = "";
                    root.replying = false;
                    root.closeRequested();
                }
            }
        }
    }

    component ActionButton: Rectangle {
        id: btn
        property string label
        signal clicked()
        implicitHeight: 24
        implicitWidth: Math.max(56, btnText.implicitWidth + 18)
        radius: Theme.pillRadius
        color: btnMouse.containsMouse ? Theme.surface1 : Theme.surface0
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: Theme.underlineHeight
            color: btnMouse.containsMouse ? root.edgeColor : Theme.alpha(root.edgeColor, 0.4)
        }
        Text {
            id: btnText
            anchors.centerIn: parent
            font.family: Theme.fontFamily
            font.pixelSize: 11
            color: Theme.text
            text: btn.label
        }
        MouseArea {
            id: btnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }
}
