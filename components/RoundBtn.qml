import QtQuick
import QtQuick.Layouts
import "../" as Root

// Round icon button with a "checked" (accent) state: shuffle, repeat, etc.
Rectangle {
    id: rb
    property string glyph: ""
    property bool checked: false
    property int size: 36
    property int iconSize: 17
    signal clicked()

    Layout.preferredWidth: size
    Layout.preferredHeight: size
    implicitWidth: size
    implicitHeight: size
    radius: size / 2
    color: checked ? Root.Theme.accentContainer : "transparent"
    opacity: enabled ? 1 : 0.35
    Behavior on color { CAnim {} }

    StateLayer { disabled: !rb.enabled; onClicked: rb.clicked() }
    Text {
        anchors.centerIn: parent
        text: rb.glyph
        font.family: Root.Theme.iconFontFamily
        font.pixelSize: rb.iconSize
        color: rb.checked ? Root.Theme.accent : Root.Theme.text
        Behavior on color { CAnim {} }
    }
}
