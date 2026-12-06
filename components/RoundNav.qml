import QtQuick
import "../" as Root

// Small round icon button (used for the ‹ › day stepper).
Rectangle {
    id: nb
    property string glyph: ""
    signal clicked()
    implicitWidth: 30
    implicitHeight: 30
    radius: 15
    color: Root.Theme.surface
    opacity: enabled ? 1 : 0.35
    Behavior on opacity { Anim { kind: "effects" } }
    StateLayer { disabled: !nb.enabled; onClicked: nb.clicked() }
    Text { anchors.centerIn: parent; text: nb.glyph; font.family: Root.Theme.iconFontFamily; font.pixelSize: 15; color: Root.Theme.text }
}
