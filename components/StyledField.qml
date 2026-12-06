import QtQuick
import QtQuick.Controls.Basic
import "../" as Root

TextField {
    id: root
    implicitHeight: 32
    leftPadding: 12
    rightPadding: 12
    font.family: Root.Theme.fontFamily
    font.pixelSize: Root.Theme.fontSizeSm
    color: Root.Theme.text
    placeholderTextColor: Root.Theme.muted
    selectionColor: Root.Theme.accentDim
    selectedTextColor: Root.Theme.text
    verticalAlignment: TextInput.AlignVCenter

    background: Rectangle {
        radius: height / 2
        color: Root.Theme.surfaceRaised
        border.width: 1
        border.color: root.activeFocus ? Root.Theme.accent : Root.Theme.border
        Behavior on border.color { CAnim {} }
    }
}
