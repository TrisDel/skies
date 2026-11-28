import QtQuick 2.12

// Translucent card used for every forecast section.
// A darkened glass reads well on both bright (clear day) and dark (night,
// storm) backgrounds, which a white tint did not.
Rectangle {
    id: card

    property string title: ""
    property url iconSource: ""
    property real padding: units.gu(1.75)
    // Height of the content placed in the card; set by the user of the card.
    property real contentHeight: 0
    default property alias content: body.data

    readonly property real headerHeight: title.length ? units.gu(4.4) : units.gu(1.5)

    implicitHeight: headerHeight + contentHeight + padding
    radius: units.gu(2)
    color: Qt.rgba(0.03, 0.08, 0.16, 0.20)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.10)

    Row {
        x: card.padding
        y: units.gu(1.4)
        spacing: units.gu(0.7)
        visible: card.title.length > 0

        Image {
            source: card.iconSource
            visible: card.iconSource != ""
            width: units.gu(1.7); height: width
            sourceSize.width: width * 2; sourceSize.height: height * 2
            opacity: 0.6
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            text: card.title.toUpperCase()
            color: Qt.rgba(1, 1, 1, 0.62)
            font.pixelSize: units.gu(1.4)
            font.weight: Font.DemiBold
            font.letterSpacing: units.gu(0.06)
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    Rectangle {
        visible: card.title.length > 0
        x: card.padding
        y: card.headerHeight - units.gu(0.6)
        width: card.width - card.padding * 2
        height: 1
        color: Qt.rgba(1, 1, 1, 0.16)
    }

    Item {
        id: body
        x: card.padding
        y: card.headerHeight
        width: card.width - card.padding * 2
        height: card.contentHeight
    }
}
