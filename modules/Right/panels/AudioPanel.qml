import QtQuick
import QtQuick.Layouts
import "../../../" as Root
import "../../../Services" as Services
import "../../../components"

Item {
    id: root

    property int maxHeight: 520
    readonly property int preferredWidth: 330
    readonly property int preferredHeight: col.implicitHeight

    readonly property var audio: Services.AudioService

    ColumnLayout {
        id: col
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Root.Theme.spacingSm

        // ---- output ----
        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "Sound"
                color: Root.Theme.text
                font.family: Root.Theme.displayFamily
                font.pixelSize: Root.Theme.fontSizeMd
                font.weight: Font.Normal
                Layout.fillWidth: true
            }
            Text {
                text: Math.round(root.audio.volume * 100) + "%"
                color: root.audio.volume > 1 ? Root.Theme.warn : Root.Theme.subtext
                font.family: Root.Theme.fontFamily
                font.pixelSize: Root.Theme.fontSizeSm
                font.weight: Font.Medium
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 34; Layout.preferredHeight: 34
                radius: 17
                color: root.audio.muted ? Qt.alpha(Root.Theme.bad, 0.16) : Root.Theme.surfaceRaised
                Behavior on color { CAnim {} }
                StateLayer { tint: root.audio.muted ? Root.Theme.bad : Root.Theme.text; onClicked: root.audio.toggleMute() }
                Text {
                    anchors.centerIn: parent
                    text: root.audio.muted ? "󰝟" : (root.audio.volume >= 0.6 ? "󰕾" : (root.audio.volume >= 0.25 ? "󰖀" : "󰕿"))
                    font.family: Root.Theme.iconFontFamily
                    font.pixelSize: 17
                    color: root.audio.muted ? Root.Theme.bad : Root.Theme.text
                }
            }

            ThemedSlider {
                id: volSlider
                Layout.fillWidth: true
                from: 0; to: 1.5
                // Re-apply the service's value whenever the user isn't
                // dragging (a plain binding gets overwritten by the first
                // drag and stops following the real volume).
                Binding on value { value: root.audio.volume; when: !volSlider.pressed }
                onMoved: root.audio.setVolume(value)
                fillColor: root.audio.muted ? Root.Theme.muted : Root.Theme.accent
            }
        }

        DeviceSelect {
            Layout.fillWidth: true
            title: "Output"
            devices: root.audio.sinks
            fallbackIcon: "󰓃"
            onPicked: function (id) { root.audio.setDefaultSink(id) }
        }

        Rectangle { Layout.fillWidth: true; Layout.topMargin: 2; Layout.bottomMargin: 2; height: 1; color: Root.Theme.border }

        // ---- input ----
        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "Microphone"
                color: Root.Theme.text
                font.family: Root.Theme.fontFamily
                font.pixelSize: Root.Theme.fontSizeSm
                font.bold: true
                Layout.fillWidth: true
            }
            Text {
                text: Math.round(root.audio.micVolume * 100) + "%"
                color: Root.Theme.subtext
                font.family: Root.Theme.fontFamily
                font.pixelSize: Root.Theme.fontSizeSm
                font.weight: Font.Medium
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 34; Layout.preferredHeight: 34
                radius: 17
                color: root.audio.micMuted ? Qt.alpha(Root.Theme.bad, 0.16) : Root.Theme.surfaceRaised
                Behavior on color { CAnim {} }
                StateLayer { tint: root.audio.micMuted ? Root.Theme.bad : Root.Theme.text; onClicked: root.audio.toggleMicMute() }
                Text {
                    anchors.centerIn: parent
                    text: root.audio.micMuted ? "󰍭" : "󰍬"
                    font.family: Root.Theme.iconFontFamily
                    font.pixelSize: 17
                    color: root.audio.micMuted ? Root.Theme.bad : Root.Theme.text
                }
            }
            ThemedSlider {
                id: micSlider
                Layout.fillWidth: true
                from: 0; to: 1.5
                Binding on value { value: root.audio.micVolume; when: !micSlider.pressed }
                onMoved: root.audio.setMicVolume(value)
                fillColor: root.audio.micMuted ? Root.Theme.muted : Root.Theme.accent2
            }
        }

        DeviceSelect {
            Layout.fillWidth: true
            title: "Input"
            devices: root.audio.sources
            fallbackIcon: "󰍬"
            onPicked: function (id) { root.audio.setDefaultSource(id) }
        }
    }
}
