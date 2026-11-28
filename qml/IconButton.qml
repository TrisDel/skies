import QtQuick 2.12
import Lomiri.Components 1.3

// Round, borderless icon button with a soft pressed state.
AbstractButton {
    id: btn

    property url iconSource: ""
    property real iconSize: units.gu(2.6)
    property color tint: Qt.rgba(1, 1, 1, 0.16)

    width: units.gu(5.5)
    height: units.gu(5.5)

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: btn.tint
        opacity: btn.pressed ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }

    Image {
        anchors.centerIn: parent
        source: btn.iconSource
        width: btn.iconSize; height: btn.iconSize
        sourceSize.width: width * 2; sourceSize.height: height * 2
    }
}
