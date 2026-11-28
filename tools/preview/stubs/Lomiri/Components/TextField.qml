// Approximates Lomiri's TextField: white rounded box, dark text.
import QtQuick 2.12
FocusScope {
    id: tf
    property alias text: input.text
    property string placeholderText: ""
    property alias font: input.font
    property alias inputMethodHints: input.inputMethodHints
    property alias color: input.color
    property bool hasClearButton: true
    property Component primaryItem: null
    signal accepted()
    implicitHeight: units.gu(4); implicitWidth: units.gu(25)
    Rectangle { anchors.fill: parent; radius: units.gu(0.6); color: "white"; border.color: "#cdcdcd" }
    TextInput {
        id: input
        anchors.fill: parent; anchors.leftMargin: units.gu(1); anchors.rightMargin: units.gu(1)
        verticalAlignment: TextInput.AlignVCenter
        focus: true; color: "#111111"; clip: true
        onAccepted: tf.accepted()
    }
    Text { anchors.fill: input; verticalAlignment: Text.AlignVCenter; text: tf.placeholderText; color: "#888888"; font: input.font; visible: !input.text.length }
}
