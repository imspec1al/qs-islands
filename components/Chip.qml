import QtQuick
import "../" as Root

// Small pill-shaped text button ("Disconnect", "Scan", "Forget"…).
Rectangle {
    id: root
    property string text: ""
    property string icon: ""
    property bool danger: false
    property bool primary: false
    property bool disabled: false
    signal clicked()

    readonly property color fg: disabled ? Root.Theme.muted
        : primary ? Root.Theme.textOnAccent
        : danger ? Root.Theme.bad : Root.Theme.text

    implicitHeight: 24
    implicitWidth: label.implicitWidth + (icon !== "" ? 16 : 0) + 20
    radius: height / 2
    color: primary ? Root.Theme.accent : (danger ? Qt.alpha(Root.Theme.bad, 0.14) : Root.Theme.surfaceHigh)
    opacity: disabled ? 0.55 : 1
    Behavior on color { CAnim {} }
    Behavior on opacity { Anim { kind: "effects" } }

    StateLayer {
        disabled: root.disabled
        tint: root.primary ? Root.Theme.textOnAccent : (root.danger ? Root.Theme.bad : Root.Theme.text)
        onClicked: root.clicked()
    }

    Row {
        anchors.centerIn: parent
        spacing: 4
        Text {
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            font.family: Root.Theme.iconFontFamily
            font.pixelSize: 13
            color: root.fg
        }
        Text {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            font.family: Root.Theme.fontFamily
            font.pixelSize: Root.Theme.fontSizeXs + 1
            font.weight: Font.Medium
            color: root.fg
        }
    }
}
