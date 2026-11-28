import QtQuick 2.12
Item {
    id: ai
    property bool running: false
    implicitWidth: units.gu(3.5); implicitHeight: units.gu(3.5)
    width: implicitWidth; height: implicitHeight
    Rectangle { anchors.fill: parent; radius: width/2; color: "transparent"; border.width: units.gu(0.4); border.color: "#e95420"
        RotationAnimation on rotation { from: 0; to: 360; loops: Animation.Infinite; running: ai.running; duration: 1000 } }
}
