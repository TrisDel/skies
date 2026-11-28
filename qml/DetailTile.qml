import QtQuick 2.12

// Square-ish tile in the details grid: caption, a large value and a short
// explanation, in the same glass style as the forecast cards.
GlassCard {
    id: tile

    property string label: ""
    property string value: ""
    property string note: ""
    property url icon: ""
    // Optional extra visual below the value (e.g. the UV scale).
    property alias accessory: accessorySlot.data

    title: label
    iconSource: icon
    padding: units.gu(1.5)
    contentHeight: units.gu(10)

    Text {
        id: valueText
        width: parent.width
        text: tile.value
        color: "white"
        font.pixelSize: units.gu(3.4)
        font.weight: Font.Normal
        elide: Text.ElideRight
    }

    Item {
        id: accessorySlot
        anchors.top: valueText.bottom
        anchors.topMargin: units.gu(0.5)
        width: parent.width
        height: childrenRect.height
    }

    Text {
        anchors.bottom: parent.bottom
        width: parent.width
        text: tile.note
        color: Qt.rgba(1, 1, 1, 0.78)
        font.pixelSize: units.gu(1.45)
        wrapMode: Text.Wrap
        maximumLineCount: 3
        elide: Text.ElideRight
        lineHeight: 1.1
    }
}
