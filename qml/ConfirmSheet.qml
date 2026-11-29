import QtQuick 2.12
import Lomiri.Components 1.3

// Centered confirmation card over a dimmed screen.
// Replaces the Qt Quick Controls Dialog, which opened in the top-left corner
// with white message text on its white background.
Item {
    id: sheet

    property string title: ""
    property string message: ""
    property string confirmText: "Remove"
    property bool destructive: true
    property bool shown: false

    signal confirmed()

    anchors.fill: parent
    visible: opacity > 0
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 160 } }

    function open() { shown = true }
    function close() { shown = false }

    // Keyboard: Escape cancels, Enter confirms.
    Shortcut { sequence: "Escape"; enabled: sheet.shown; onActivated: sheet.close() }
    Shortcut { sequences: ["Return", "Enter"]; enabled: sheet.shown; onActivated: sheet.confirmed() }

    // Dim background; tapping it cancels.
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.55)
        MouseArea { anchors.fill: parent; onClicked: sheet.close() }
    }

    Rectangle {
        id: panel
        anchors.centerIn: parent
        width: Math.min(parent.width - units.gu(6), units.gu(40))
        height: content.height + units.gu(5)
        radius: units.gu(2.2)
        color: "#1e2838"
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)
        scale: sheet.shown ? 1 : 0.94
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

        // Swallow taps so they do not reach the dimmer.
        MouseArea { anchors.fill: parent }

        Column {
            id: content
            x: units.gu(2.5)
            y: units.gu(2.5)
            width: parent.width - units.gu(5)
            spacing: units.gu(1)

            Text {
                width: parent.width
                text: sheet.title
                color: "white"
                font.pixelSize: units.gu(2.3)
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
            }
            Text {
                width: parent.width
                text: sheet.message
                color: Qt.rgba(1, 1, 1, 0.72)
                font.pixelSize: units.gu(1.8)
                wrapMode: Text.Wrap
                lineHeight: 1.15
            }
            Item { width: 1; height: units.gu(1.2) }
            Row {
                width: parent.width
                spacing: units.gu(1.2)

                AbstractButton {
                    id: cancelButton
                    width: (parent.width - parent.spacing) / 2
                    height: units.gu(5)
                    onClicked: sheet.close()
                    Rectangle {
                        anchors.fill: parent; radius: units.gu(1.2)
                        color: Qt.rgba(1, 1, 1, cancelButton.pressed ? 0.2 : 0.11)
                    }
                    Text {
                        anchors.centerIn: parent; text: "Cancel"; color: "white"
                        font.pixelSize: units.gu(1.9); font.weight: Font.Medium
                    }
                }
                AbstractButton {
                    id: confirmButton
                    width: (parent.width - parent.spacing) / 2
                    height: units.gu(5)
                    onClicked: sheet.confirmed()
                    Rectangle {
                        anchors.fill: parent; radius: units.gu(1.2)
                        color: sheet.destructive ? "#e5484d" : "#3b82f6"
                        opacity: confirmButton.pressed ? 0.8 : 1
                    }
                    Text {
                        anchors.centerIn: parent; text: sheet.confirmText; color: "white"
                        font.pixelSize: units.gu(1.9); font.weight: Font.DemiBold
                    }
                }
            }
        }
    }
}
