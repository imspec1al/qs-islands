import QtQuick
import QtQuick.Layouts
import "../../../" as Root
import "../../../Services" as Services
import "../../../components"

Item {
    id: root
    property int maxHeight: 520
    readonly property int preferredWidth: 340
    property bool synced: false

    // Looking at brightness is when we refresh the (slow) DDC readings.
    onVisibleChanged: Services.BrightnessService.setPanelVisible(visible)
    readonly property int preferredHeight: col.implicitHeight

    ColumnLayout {
        id: col
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Root.Theme.spacingSm

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text {
                text: "Display"
                color: Root.Theme.text
                font.family: Root.Theme.displayFamily
                font.pixelSize: Root.Theme.fontSizeMd
                font.weight: Font.Normal
                Layout.fillWidth: true
            }
            // With several monitors: drag one slider, move them all.
            Chip {
                visible: Services.BrightnessService.monitorKeys.length > 1
                text: root.synced ? "Linked" : "Link all"
                icon: root.synced ? "󰌷" : "󰌸"
                primary: root.synced
                onClicked: root.synced = !root.synced
            }
        }

        Repeater {
            model: Services.BrightnessService.monitorKeys
            delegate: MonitorCard {
                required property string modelData
                monitorName: modelData
                synced: root.synced
            }
        }

        Rectangle {
            Layout.fillWidth: true
            visible: Services.WarmthService.available
            implicitHeight: warmCol.implicitHeight + 24
            radius: Root.Theme.innerRadius + 2
            color: Root.Theme.surfaceRaised

          ColumnLayout {
            id: warmCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.margins: 12
            spacing: Root.Theme.spacingSm

            RowLayout {
                Layout.fillWidth: true
                Text {
                    font.family: Root.Theme.fontFamily
                    text: "Warmth"
                    color: Root.Theme.text
                    font.pixelSize: Root.Theme.fontSizeMd
                    font.bold: true
                    Layout.fillWidth: true
                }
                Text {
                    font.family: Root.Theme.fontFamily
                    text: Services.WarmthService.temperature + "K"
                    color: Root.Theme.subtext
                    font.pixelSize: Root.Theme.fontSizeSm
                }
            }

            ThemedSlider {
                id: warmthSlider
                Layout.fillWidth: true
                // 0 = filter off (neutral/maxK), 1 = warmest (minK) - so
                // dragging right increases warmth, matching how the
                // brightness/volume sliders above read left-to-right.
                from: 0; to: 1

                Binding on value {
                    value: (Services.WarmthService.maxK - Services.WarmthService.temperature)
                        / (Services.WarmthService.maxK - Services.WarmthService.minK)
                    when: !warmthSlider.pressed
                }
                onMoved: Services.WarmthService.setTemperature(
                    Services.WarmthService.maxK - value * (Services.WarmthService.maxK - Services.WarmthService.minK))
            

                fillColor: Root.Theme.accent2

            }
          }
        }

    }
}
