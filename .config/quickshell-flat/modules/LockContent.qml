import QtQuick
import QtQuick.Layouts
import Quickshell
import "../"

// Lock screen content for LockState.mainScreen (LockScreen.qml): big clock
// and date, the password field (dots for the shared LockState.buffer; shakes
// and turns red on failure), a now-playing card with controls and a cava
// spectrum, and suspend/reboot/power-off (reboot and power-off need a
// second click within 3s). Fades in on lock and out on unlock.
Item {
    id: root

    // Fade + slight settle in on lock; slower, symmetric fade out on unlock
    // (LockState.unlockTimer waits for it before dropping the lock).
    opacity: 0
    scale: 0.98
    Component.onCompleted: { opacity = 1; scale = 1; }
    states: State {
        when: LockState.unlocking
        PropertyChanges { root.opacity: 0; root.scale: 1.01 }
    }
    Behavior on opacity { NumberAnimation { duration: LockState.fadeDuration; easing.type: Easing.InOutCubic } }
    Behavior on scale { NumberAnimation { duration: LockState.fadeDuration; easing.type: Easing.OutCubic } }

    SystemClock { id: clock; precision: SystemClock.Seconds }

    // ── Clock + date ────────────────────────────────────────────────
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: field.top
        anchors.bottomMargin: 70
        spacing: 2

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            font.family: Theme.fontFamily
            font.pixelSize: 132
            font.weight: Font.Light
            font.letterSpacing: -4
            font.features: ({ "tnum": 1 })
            color: Theme.text
            text: Qt.formatDateTime(clock.date, "HH:mm")
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            font.family: Theme.fontFamily
            font.pixelSize: 20
            color: Theme.subtext0
            text: Qt.formatDateTime(clock.date, "dddd, MMMM d")
        }
    }

    // ── Password field ──────────────────────────────────────────────
    Item {
        id: field
        width: 360
        height: 48
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 40

        readonly property color lineColor: LockState.failed ? Theme.red
            : (LockState.checking ? Theme.yellow : Theme.accent)

        SequentialAnimation {
            id: shake
            property real d: 10
            NumberAnimation { target: field; property: "anchors.horizontalCenterOffset"; to: -shake.d; duration: 45 }
            NumberAnimation { target: field; property: "anchors.horizontalCenterOffset"; to: shake.d; duration: 70 }
            NumberAnimation { target: field; property: "anchors.horizontalCenterOffset"; to: -shake.d * 0.6; duration: 70 }
            NumberAnimation { target: field; property: "anchors.horizontalCenterOffset"; to: shake.d * 0.3; duration: 60 }
            NumberAnimation { target: field; property: "anchors.horizontalCenterOffset"; to: 0; duration: 50 }
        }
        Connections {
            target: LockState
            function onFailedAttempt() { shake.restart(); }
        }

        Rectangle {
            anchors.fill: parent
            radius: Theme.pillRadius
            color: Theme.alpha(Theme.surface0, 0.75)
        }
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: Theme.underlineHeight
            radius: 1
            color: field.lineColor
            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }

        Text {
            id: lockGlyph
            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
            font.family: Theme.iconFontFamily
            font.pixelSize: 15
            color: LockState.failed ? Theme.red : Theme.subtext1
            text: "" // lock
        }

        // Placeholder / status text while there's nothing typed.
        Text {
            anchors.centerIn: parent
            visible: LockState.buffer.length === 0
            font.family: Theme.fontFamily
            font.pixelSize: 14
            color: LockState.failed ? Theme.red : Theme.overlay1
            text: LockState.checking ? "Checking…"
                : LockState.failed ? (LockState.failCount > 1 ? "Wrong password (" + LockState.failCount + ")" : "Wrong password")
                : "Enter password"
        }

        // One dot per character (capped so it never overflows the field).
        // A ListModel grown/shrunk at the end, not an integer model: changing
        // an integer model rebuilds every delegate, so all dots would fade.
        ListModel { id: dotModel }
        function syncDots() {
            var n = Math.min(LockState.buffer.length, 18);
            if (n === 0) { dotModel.clear(); return; }
            while (dotModel.count < n) dotModel.append({});
            while (dotModel.count > n) dotModel.remove(dotModel.count - 1);
        }
        Connections {
            target: LockState
            function onBufferChanged() { field.syncDots(); }
        }
        Component.onCompleted: syncDots()

        // Centered by x (not anchors) so the row glides to its new center
        // as dots are added/removed instead of jumping half a dot.
        Row {
            id: dotRow
            x: (parent.width - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Repeater {
                model: dotModel
                Rectangle {
                    width: 11
                    height: 11
                    radius: 5.5
                    color: LockState.checking ? Theme.yellow : Theme.text
                    // Each new dot fades and grows in.
                    opacity: 0
                    scale: 0.4
                    Component.onCompleted: { opacity = 1; scale = 1; }
                    Behavior on opacity { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
                }
            }
        }

        // Submit arrow / spinner.
        Text {
            id: action
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            font.family: Theme.iconFontFamily
            font.pixelSize: 15
            color: LockState.checking ? Theme.yellow : Theme.accent
            text: LockState.checking ? "" : "" // spinner / arrow-right
            opacity: LockState.checking || LockState.buffer.length > 0 ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
            RotationAnimation on rotation {
                running: LockState.checking
                from: 0; to: 360; duration: 1000; loops: Animation.Infinite
                onRunningChanged: if (!running) action.rotation = 0
            }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -8
                cursorShape: Qt.PointingHandCursor
                onClicked: LockState.submit()
            }
        }
    }

    // PAM's own error (faillock lockout etc.), under the field.
    Text {
        anchors { top: field.bottom; topMargin: 12; horizontalCenter: parent.horizontalCenter }
        width: 480
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        visible: LockState.message.length > 0
        font.family: Theme.fontFamily
        font.pixelSize: 13
        color: Theme.red
        text: LockState.message
    }

    // ── Now playing ─────────────────────────────────────────────────
    Item {
        id: media
        visible: MediaState.hasMedia
        width: 460
        height: 84
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 72

        Rectangle {
            anchors.fill: parent
            radius: Theme.pillRadius
            color: Theme.alpha(Theme.surface0, 0.7)
        }
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: Theme.underlineHeight
            radius: 1
            color: Theme.accent
        }

        RowLayout {
            anchors { fill: parent; leftMargin: 12; rightMargin: 16; topMargin: 12; bottomMargin: 12 }
            spacing: 14

            Item {
                Layout.preferredWidth: 58
                Layout.preferredHeight: 58
                Rectangle { anchors.fill: parent; color: Theme.surface1; visible: art.status !== Image.Ready }
                Text {
                    anchors.centerIn: parent
                    visible: art.status !== Image.Ready
                    font.family: Theme.iconFontFamily
                    font.pixelSize: 22
                    color: Theme.overlay1
                    text: ""
                }
                Image {
                    id: art
                    anchors.fill: parent
                    source: MediaState.trackArtUrl
                    sourceSize.width: 116
                    sourceSize.height: 116
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                    mipmap: true
                    visible: status === Image.Ready
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                Text {
                    Layout.fillWidth: true
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Theme.text
                    elide: Text.ElideRight
                    text: MediaState.trackTitle || "Unknown title"
                }
                Text {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    color: Theme.subtext0
                    elide: Text.ElideRight
                    text: MediaState.trackArtist
                }
                RowLayout {
                    spacing: 16
                    Layout.topMargin: 2
                    Repeater {
                        model: [
                            { glyph: "", act: "prev" },
                            { glyph: MediaState.isPlaying ? "" : "", act: "toggle" },
                            { glyph: "", act: "next" }
                        ]
                        Text {
                            required property var modelData
                            font.family: Theme.iconFontFamily
                            font.pixelSize: 13
                            color: ctl.containsMouse ? Theme.accent : Theme.subtext1
                            text: modelData.glyph
                            MouseArea {
                                id: ctl
                                anchors.fill: parent
                                anchors.margins: -6
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    var p = MediaState.activePlayer;
                                    if (!p) return;
                                    if (modelData.act === "prev") p.previous();
                                    else if (modelData.act === "next") p.next();
                                    else p.togglePlaying();
                                }
                            }
                        }
                    }
                }
            }

            Visualizer {
                Layout.alignment: Qt.AlignVCenter
                bars: 12
                barWidth: 3
                barSpacing: 3
                maxHeight: 34
            }
        }
    }

    // ── User + sign out (bottom left, mirroring the power buttons) ──
    Row {
        id: account
        anchors { left: parent.left; bottom: parent.bottom; leftMargin: 28; bottomMargin: 24 }
        spacing: 10

        property bool armed: false
        Timer { id: accountDisarm; interval: 3000; onTriggered: account.armed = false }

        // Avatar (~/.face if there is one, else a default glyph) + username,
        // sized to fit.
        Item {
            width: userRow.implicitWidth + 7 + 12
            height: 40
            Rectangle {
                anchors.fill: parent
                radius: Theme.pillRadius
                color: Theme.alpha(Theme.surface0, 0.5)
            }
            Row {
                id: userRow
                anchors { left: parent.left; leftMargin: 7; verticalCenter: parent.verticalCenter }
                spacing: 7

                Rectangle {
                    width: 26
                    height: 26
                    radius: 13
                    color: Theme.surface1
                    clip: true
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: 1
                        visible: face.status !== Image.Ready
                        font.family: Theme.iconFontFamily
                        font.pixelSize: 14
                        color: Theme.accent
                        text: "" // user
                    }
                    Image {
                        id: face
                        anchors.fill: parent
                        visible: status === Image.Ready
                        source: "file://" + Quickshell.env("HOME") + "/.face"
                        sourceSize.width: 52
                        sourceSize.height: 52
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: Theme.text
                    text: Quickshell.env("USER")
                }
            }
        }

        // Sign out: same 40px glyph button as the power row (ends the Wayfire
        // session; second click within 3s).
        Item {
            id: signOutButton
            width: 40
            height: 40
            Rectangle {
                anchors.fill: parent
                radius: Theme.pillRadius
                color: account.armed ? Theme.alpha(Theme.red, 0.25)
                    : (signOut.containsMouse ? Theme.surface0 : Theme.alpha(Theme.surface0, 0.5))
                Behavior on color { ColorAnimation { duration: Theme.animFast } }
            }
            Text {
                anchors.centerIn: parent
                font.family: Theme.iconFontFamily
                font.pixelSize: 15
                color: account.armed ? Theme.red : (signOut.containsMouse ? Theme.text : Theme.subtext0)
                text: "\uf2f5" // sign-out
            }
            // Label above while hovered / armed, like the power buttons.
            Text {
                anchors { bottom: parent.top; bottomMargin: 6; horizontalCenter: parent.horizontalCenter }
                visible: signOut.containsMouse || account.armed
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: account.armed ? Theme.red : Theme.subtext1
                text: account.armed ? "Click again" : "Sign out"
            }
            MouseArea {
                id: signOut
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (!account.armed) {
                        account.armed = true;
                        accountDisarm.restart();
                        return;
                    }
                    account.armed = false;
                    // Same as the sidebar's Log out (PowerActions.qml).
                    Quickshell.execDetached(["pkill", "-x", "wayfire"]);
                }
            }
        }
    }

    // ── Power ───────────────────────────────────────────────────────
    Row {
        id: power
        anchors { right: parent.right; bottom: parent.bottom; rightMargin: 28; bottomMargin: 24 }
        spacing: 10

        property string armed: ""
        Timer { id: disarm; interval: 3000; onTriggered: power.armed = "" }

        Repeater {
            model: [
                { key: "suspend", glyph: "", label: "Suspend", cmd: [Quickshell.env("HOME") + "/.config/quickshell-flat/scripts/suspend.sh"], confirm: false },
                { key: "reboot", glyph: "", label: "Reboot", cmd: ["systemctl", "reboot"], confirm: true },
                { key: "poweroff", glyph: "", label: "Power off", cmd: ["systemctl", "poweroff"], confirm: true }
            ]
            Item {
                required property var modelData
                readonly property bool isArmed: power.armed === modelData.key
                width: 40
                height: 40

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.pillRadius
                    color: parent.isArmed ? Theme.alpha(Theme.red, 0.25)
                        : (btn.containsMouse ? Theme.surface0 : Theme.alpha(Theme.surface0, 0.5))
                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                }
                Text {
                    anchors.centerIn: parent
                    font.family: Theme.iconFontFamily
                    font.pixelSize: 15
                    color: parent.isArmed ? Theme.red : (btn.containsMouse ? Theme.text : Theme.subtext0)
                    text: modelData.glyph
                }
                // Label above while hovered / armed.
                Text {
                    anchors { bottom: parent.top; bottomMargin: 6; horizontalCenter: parent.horizontalCenter }
                    visible: btn.containsMouse || parent.isArmed
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: parent.isArmed ? Theme.red : Theme.subtext1
                    text: parent.isArmed ? "Click again" : modelData.label
                }
                MouseArea {
                    id: btn
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (modelData.confirm && power.armed !== modelData.key) {
                            power.armed = modelData.key;
                            disarm.restart();
                            return;
                        }
                        power.armed = "";
                        Quickshell.execDetached(modelData.cmd);
                    }
                }
            }
        }
    }
}
