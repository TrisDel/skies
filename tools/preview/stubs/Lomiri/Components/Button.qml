// Approximates Lomiri's default Button: light-grey pill, dark label.
import QtQuick 2.12
MouseArea {
    id: b
    property string text: ""
    property color color: "#cdcdcd"
    property color strokeColor: "transparent"
    property font font
    implicitWidth: Math.max(units.gu(10), label.implicitWidth + units.gu(4))
    implicitHeight: units.gu(4)
    width: implicitWidth; height: implicitHeight
    Rectangle { anchors.fill: parent; radius: units.gu(0.6); color: b.color; border.color: b.strokeColor; opacity: b.pressed ? 0.8 : 1 }
    Text { id: label; anchors.centerIn: parent; text: b.text; color: "#111111"; font.pixelSize: units.gu(1.75) }
}
