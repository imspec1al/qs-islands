import QtQuick
import QtQuick.Layouts
import "../" as Root

// One system metric: label, big value, detail, and a dial on the right.
Rectangle {
    id: root
    property string label: ""
    property string chip: ""
    property string value: ""
    property string detail: ""
    property real gauge: 0              // 0..100 for the dial
    property color accent: Root.Theme.accent
    property string glyph: ""

    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.minimumHeight: 108
    radius: Root.Theme.cornerRadius
    color: Root.Theme.surfaceRaised
    border.width: 1
    border.color: hover.hovered ? Qt.alpha(accent, 0.3) : Root.Theme.border
    scale: hover.hovered ? 1.015 : 1
    Behavior on border.color { CAnim {} }
    Behavior on scale { Anim { kind: "spatialFast" } }
    HoverHandler { id: hover }

    // soft wash of the card's accent colour from the corner
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.alpha(root.accent, 0.035) }
            GradientStop { position: 0.7; color: "transparent" }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: Root.Theme.spacingMd
        spacing: Root.Theme.spacingSm

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            RowLayout {
                spacing: 6
                Text {
                    visible: root.glyph !== ""
                    text: root.glyph
                    font.family: Root.Theme.iconFontFamily
                    font.pixelSize: 15
                    color: root.accent
                }
                Text {
                    text: root.label
                    color: root.accent
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: Root.Theme.fontSizeXs + 1
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.6
                }
            }
            Text {
                text: root.value
                color: Root.Theme.text
                font.family: Root.Theme.displayFamily
                font.pixelSize: 28
                font.weight: Font.Light
            }
            Text {
                text: root.detail
                visible: text !== ""
                color: Root.Theme.subtext
                font.family: Root.Theme.fontFamily
                font.pixelSize: Root.Theme.fontSizeSm
            }
            Text {
                text: root.chip
                Layout.fillWidth: true
                elide: Text.ElideRight
                color: Root.Theme.muted
                font.family: Root.Theme.fontFamily
                font.pixelSize: Root.Theme.fontSizeXs
            }
        }

        ArcGauge {
            Layout.preferredWidth: 78
            Layout.preferredHeight: 78
            Layout.alignment: Qt.AlignVCenter
            value: root.gauge
            color: root.accent
            thickness: 8
            labelSize: 16
        }
    }
}
