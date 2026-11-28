import QtQuick 2.12
MouseArea {
    signal triggered()
    property string text: ""
    property string iconName: ""
    onClicked: triggered()
}
