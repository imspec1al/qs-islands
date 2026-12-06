import QtQuick
import QtQuick.Layouts
import "../../../" as Root
import "../../../Services" as Services
import "../../../components"

// One display's brightness: icon, name, big percentage, slider.
Rectangle {
    id: card
    required property string monitorName
    property bool synced: false

    readonly property var info: Services.BrightnessService.monitorInfo(monitorName)
    readonly property bool controllable: info.kind !== "none" && (info.kind === "backlight" || info.ready)
    readonly property bool loading: info.kind === "ddc" && !info.ready

    Layout.fillWidth: true
    implicitHeight: inner.implicitHeight + 24
    radius: Root.Theme.innerRadius + 2
    color: Root.Theme.surfaceRaised
    border.width: 1
    border.color: hover.hovered && controllable ? Qt.alpha(Root.Theme.accent, 0.5) : "transparent"
    Behavior on border.color { CAnim {} }
    HoverHandler { id: hover }

    ColumnLayout {
        id: inner
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 34; Layout.preferredHeight: 34
                radius: 17
                color: Root.Theme.surface
                Text {
                    anchors.centerIn: parent
                    text: card.info.kind === "backlight" ? "󰌢" : "󰍹"
                    font.family: Root.Theme.iconFontFamily
                    font.pixelSize: 17
                    color: card.controllable ? Root.Theme.accent : Root.Theme.muted
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Text {
                    Layout.fillWidth: true
                    text: card.info.label
                    elide: Text.ElideRight
                    color: Root.Theme.text
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: Root.Theme.fontSizeSm
                    font.weight: Font.DemiBold
                }
                Text {
                    text: card.monitorName + (card.info.kind === "none" ? " · no brightness control" : "")
                    color: Root.Theme.muted
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: Root.Theme.fontSizeXs
                }
            }
            Text {
                visible: card.controllable
                text: Math.round(slider.value * 100)
                color: Root.Theme.text
                font.family: Root.Theme.displayFamily
                font.pixelSize: 26
                font.weight: Font.Light
                Text {
                    anchors.left: parent.right
                    anchors.leftMargin: 2
                    anchors.baseline: parent.baseline
                    text: "%"
                    color: Root.Theme.subtext
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: Root.Theme.fontSizeXs
                }
            }
            BusyDot { visible: card.loading }
        }

        ThemedSlider {
            id: slider
            Layout.fillWidth: true
            enabled: card.controllable
            opacity: enabled ? 1 : 0.35
            from: 0; to: 1
            Binding on value { value: card.info.percent; when: !slider.pressed }
            onMoved: {
                if (card.synced) Services.BrightnessService.setAll(value)
                else Services.BrightnessService.setMonitor(card.monitorName, value)
            }
            fillColor: Root.Theme.accent
        }
    }
}
