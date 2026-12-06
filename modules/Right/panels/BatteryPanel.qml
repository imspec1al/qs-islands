import QtQuick
import QtQuick.Layouts
import "../../../" as Root
import "../../../Services" as Services
import "../../../components"

Item {
    id: root
    property int maxHeight: 520
    readonly property int preferredWidth: 300
    // Exactly as tall as what's in it: one segment per power profile that
    // actually exists.
    readonly property int preferredHeight: col.implicitHeight

    // wattage comes from the stats poller, which only runs while needed
    onVisibleChanged: { if (visible) Services.SystemStats.acquire(); else Services.SystemStats.release() }

    readonly property real pct: Math.round(Services.BatteryService.percent)
    readonly property bool charging: Services.BatteryService.charging

    ColumnLayout {
        id: col
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Root.Theme.spacingSm

        // status card: dial + state
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 96
            radius: Root.Theme.innerRadius + 2
            color: root.charging ? Qt.tint(Root.Theme.surfaceRaised, Qt.alpha(Root.Theme.accent, 0.12)) : Root.Theme.surfaceRaised
            Behavior on color { CAnim {} }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 14

                ArcGauge {
                    Layout.preferredWidth: 72; Layout.preferredHeight: 72
                    value: root.pct
                    color: root.pct <= 15 && !root.charging ? Root.Theme.bad : Root.Theme.accent
                    thickness: 8
                    labelSize: 16
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    RowLayout {
                        spacing: 6
                        Text {
                            visible: root.charging
                            text: "󱐋"
                            font.family: Root.Theme.iconFontFamily
                            font.pixelSize: 16
                            color: Root.Theme.accent
                        }
                        Text {
                            text: root.charging ? "Charging" : "On battery"
                            color: root.charging ? Root.Theme.accent : Root.Theme.text
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: Root.Theme.fontSizeMd
                            font.weight: Font.Bold
                        }
                    }
                    Text {
                        visible: !isNaN(Services.SystemStats.batteryPowerWatts)
                        text: (root.charging ? "+" : "−") + Services.SystemStats.batteryPowerWatts.toFixed(1) + " W"
                        color: Root.Theme.subtext
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: Root.Theme.fontSizeSm
                    }
                    Text {
                        visible: Services.BatteryService.timeText !== ""
                        text: (root.charging ? "Full in " : "Empty in ") + Services.BatteryService.timeText
                        color: Root.Theme.muted
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: Root.Theme.fontSizeXs
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.topMargin: 2
            height: 1
            color: Root.Theme.border
            visible: Services.PowerProfileService.available
        }

        // One row per profile the system actually reports, so extra profiles
        // simply appear (same as the original list).
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            visible: Services.PowerProfileService.available

            Text {
                text: "Power Plan"
                font.family: Root.Theme.fontFamily
                font.pixelSize: 14
                font.bold: true
                color: Root.Theme.muted
            }

            Repeater {
                model: Services.PowerProfileService.profiles
                delegate: Rectangle {
                    id: prow
                    required property string modelData
                    readonly property bool active: modelData === Services.PowerProfileService.active
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: Root.Theme.innerRadius
                    color: active ? Root.Theme.accentContainer : "transparent"
                    Behavior on color { CAnim {} }
                    StateLayer { onClicked: Services.PowerProfileService.setProfile(prow.modelData) }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8
                        Text {
                            text: Services.PowerProfileService.iconFor(prow.modelData)
                            font.family: Root.Theme.iconFontFamily
                            font.pixelSize: 16
                            color: prow.active ? Root.Theme.accent : Root.Theme.text
                        }
                        Text {
                            text: Services.PowerProfileService.labelFor(prow.modelData)
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: Root.Theme.fontSizeSm
                            color: Root.Theme.text
                            Layout.fillWidth: true
                        }
                        Text {
                            text: "󰄬"
                            font.family: Root.Theme.iconFontFamily
                            font.pixelSize: 15
                            color: Root.Theme.accent
                            scale: prow.active ? 1 : 0
                            Behavior on scale { Anim { kind: "spatialFast" } }
                        }
                    }
                }
            }
        }
    }
}
