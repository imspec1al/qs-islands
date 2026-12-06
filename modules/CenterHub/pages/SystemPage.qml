import QtQuick
import QtQuick.Layouts
import "../../../" as Root
import "../../../Services" as Services
import "../../../components"

Item {
    id: page
    readonly property int preferredWidth: 760
    readonly property int preferredHeight: 470

    // keep the stats pollers running only while this page is showing
    property bool _counted: false
    onVisibleChanged: {
        if (visible && !_counted) { Services.SystemStats.acquire(); _counted = true }
        else if (!visible && _counted) { Services.SystemStats.release(); _counted = false }
    }
    Component.onDestruction: if (_counted) Services.SystemStats.release()

    function bytes(value) {
        if (value >= 1024 * 1024 * 1024) return (value / (1024 * 1024 * 1024)).toFixed(1) + " GiB"
        return (value / (1024 * 1024)).toFixed(0) + " MiB"
    }
    function temp(value) { return isNaN(value) ? "" : Math.round(value) + "°C" }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Root.Theme.spacingLg
        spacing: Root.Theme.spacingMd

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "System"
                color: Root.Theme.text
                font.family: Root.Theme.displayFamily
                font.pixelSize: 22
                font.weight: Font.Light
            }
            Item { Layout.fillWidth: true }
            Text {
                text: "live"
                color: Root.Theme.muted
                font.family: Root.Theme.fontFamily
                font.pixelSize: Root.Theme.fontSizeXs
            }
            Rectangle {
                width: 8; height: 8; radius: 4
                color: Root.Theme.accent
                SequentialAnimation on opacity {
                    running: page.visible
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.25; duration: 900; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Root.Theme.spacingMd

            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 2
                columnSpacing: Root.Theme.spacingMd
                rowSpacing: Root.Theme.spacingMd

                MetricCard {
                    label: "CPU"; glyph: "󰻠"
                    chip: Services.SystemStats.cpuName
                    value: Math.round(Services.SystemStats.cpuPercent) + "%"
                    detail: page.temp(Services.SystemStats.cpuTempC) !== "" ? "󰔏 " + page.temp(Services.SystemStats.cpuTempC) : "Temperature unavailable"
                    gauge: Services.SystemStats.cpuPercent
                    accent: Root.Theme.accent
                }
                MetricCard {
                    label: "GPU"; glyph: "󰢮"
                    chip: Services.SystemStats.gpuName
                    value: Math.round(Services.SystemStats.gpuPercent) + "%"
                    detail: page.temp(Services.SystemStats.gpuTempC) !== "" ? "󰔏 " + page.temp(Services.SystemStats.gpuTempC) : "Temperature unavailable"
                    gauge: Services.SystemStats.gpuPercent
                    accent: Root.Theme.accent2
                }
                MetricCard {
                    label: "MEMORY"; glyph: "󰍛"
                    chip: "of " + page.bytes(Services.SystemStats.ramTotalBytes)
                    value: page.bytes(Services.SystemStats.ramUsedBytes)
                    detail: "in use"
                    gauge: Services.SystemStats.ramPercent
                    accent: Root.Theme.accent3
                }
                MetricCard {
                    label: "STORAGE"; glyph: "󰋊"
                    chip: "of " + page.bytes(Services.SystemStats.storageTotalBytes)
                    value: page.bytes(Services.SystemStats.storageUsedBytes)
                    detail: "Home filesystem"
                    gauge: Services.SystemStats.storagePercent
                    accent: Root.Theme.accent4
                }
            }

            // battery: big, on the far right
            Rectangle {
                visible: Services.SystemStats.hasBattery
                Layout.preferredWidth: 176
                Layout.fillHeight: true
                radius: Root.Theme.cornerRadius
                color: Root.Theme.surfaceRaised
                border.width: 1
                border.color: Root.Theme.border

                BatteryBig {
                    anchors.fill: parent
                    anchors.margins: Root.Theme.spacingMd
                }
            }
        }
    }
}
