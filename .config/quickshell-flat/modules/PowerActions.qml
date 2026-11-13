import QtQuick
import QtQuick.Layouts
import Quickshell
import "../"

// Lock / suspend / log out / reboot / shut down / reboot into Windows. The
// last four need a second click within 3s (the button turns red and asks)
// so a stray click can't end the session.
RowLayout {
    id: root
    Layout.fillWidth: true
    spacing: 6
    signal acted()

    property string armed: ""
    Timer {
        id: disarm
        interval: 3000
        onTriggered: root.armed = ""
    }

    Repeater {
        model: [
            { key: "lock", glyph: "", label: "Lock", cmd: ["loginctl", "lock-session"], confirm: false },
            { key: "suspend", glyph: "", label: "Sleep", cmd: [Quickshell.env("HOME") + "/.config/quickshell-flat/scripts/suspend.sh"], confirm: false },
            { key: "logout", glyph: "", label: "Log out", cmd: ["pkill", "-x", "wayfire"], confirm: true },
            { key: "reboot", glyph: "", label: "Reboot", cmd: ["systemctl", "reboot"], confirm: true },
            { key: "poweroff", glyph: "", label: "Power off", cmd: ["systemctl", "poweroff"], confirm: true },
            // Firmware BootNext straight to Windows Boot Manager (no systemd-boot
            // BitLocker bounce); passwordless via /etc/sudoers.d/reboot-windows
            { key: "windows", glyph: "", label: "Windows", cmd: ["sudo", "-n", "/usr/local/bin/reboot-windows"], confirm: true }
        ]
        delegate: Rectangle {
            id: btn
            required property var modelData
            readonly property bool isArmed: root.armed === modelData.key
            Layout.fillWidth: true
            implicitHeight: 52
            color: isArmed ? Theme.alpha(Theme.red, 0.25) : (mouse.containsMouse ? Theme.surface0 : Theme.alpha(Theme.surface0, 0.55))
            Behavior on color { ColorAnimation { duration: Theme.animFast } }
            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: Theme.underlineHeight
                color: btn.isArmed ? Theme.red : (mouse.containsMouse ? Theme.accent : "transparent")
            }

            Column {
                anchors.centerIn: parent
                spacing: 4
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    font.family: Theme.iconFontFamily
                    font.pixelSize: 15
                    color: btn.isArmed ? Theme.red : Theme.text
                    text: btn.modelData.glyph
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    color: btn.isArmed ? Theme.red : Theme.subtext1
                    text: btn.isArmed ? "Sure?" : btn.modelData.label
                }
            }

            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (btn.modelData.confirm && !btn.isArmed) {
                        root.armed = btn.modelData.key;
                        disarm.restart();
                        return;
                    }
                    root.armed = "";
                    root.acted();
                    Quickshell.execDetached(btn.modelData.cmd);
                }
            }
        }
    }
}
