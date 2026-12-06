import QtQuick
import "../" as Root

// Round-rect icon button used across both pills. Hover tint, press ripple +
// squish, a little pop whenever the glyph changes, and an "active" state
// (its panel is open) that fills with the accent container colour.
Item {
    id: root
    property string glyph: ""
    property int pixelSize: 17
    property bool active: false
    property bool pinned: false           // panel locked open by a click
    property bool pulsing: false          // slow breathing, e.g. while connecting
    property color idleColor: Root.Theme.subtext
    property color activeColor: Root.Theme.accent
    property color glyphColor: active ? activeColor : (hover.hovered ? Root.Theme.text : idleColor)
    readonly property alias hovered: hover.hovered

    signal entered()
    signal exited()
    signal tapped()

    implicitWidth: 30
    implicitHeight: 28

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: Root.Theme.smallRadius + 1
        color: root.active ? Root.Theme.accentContainer : "transparent"
        Behavior on color { CAnim {} }

        StateLayer { onClicked: root.tapped() }
    }

    Text {
        id: icon
        anchors.centerIn: parent
        anchors.verticalCenterOffset: hover.hovered && !root.active ? -1 : 0
        text: root.glyph
        font.family: Root.Theme.iconFontFamily
        font.pixelSize: root.pixelSize
        color: root.glyphColor
        Behavior on color { CAnim {} }
        Behavior on anchors.verticalCenterOffset { Anim { kind: "spatialFast" } }
    }

    // Small accent dot under the icon while its panel is pinned open.
    Rectangle {
        width: root.pinned ? 4 : 0; height: width; radius: width / 2
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 1
        color: Root.Theme.accent
        opacity: root.pinned ? 1 : 0
        Behavior on width { Anim { kind: "spatialFast" } }
        Behavior on opacity { Anim { kind: "effects" } }
    }

    onGlyphChanged: pop.restart()
    Anim { id: pop; kind: "spatialFast"; target: icon; property: "scale"; from: 0.65; to: 1 }

    SequentialAnimation {
        running: root.pulsing
        loops: Animation.Infinite
        onRunningChanged: if (!running) icon.opacity = 1
        NumberAnimation { target: icon; property: "opacity"; to: 0.35; duration: 600; easing.type: Easing.InOutSine }
        NumberAnimation { target: icon; property: "opacity"; to: 1; duration: 600; easing.type: Easing.InOutSine }
    }

    HoverHandler {
        id: hover
        onHoveredChanged: hover.hovered ? root.entered() : root.exited()
    }
}
