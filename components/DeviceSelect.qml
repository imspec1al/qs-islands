import QtQuick
import QtQuick.Layouts
import "../" as Root

// Collapsed: shows the current device. Click to fan out the list; picking
// one switches and folds it back up. With a single device it's just a label.
Item {
    id: root
    property string title: "Output"
    property var devices: []            // [{ id, name, isDefault }]
    property string fallbackIcon: "󰓃"
    property bool expanded: false
    signal picked(string id)

    readonly property var current: devices.filter(function (d) { return d.isDefault })[0] || null
    readonly property bool multiple: devices.length > 1

    function tidy(name) {
        // wpctl names are often "Family 17h/19h HD Audio Controller Analog Stereo"
        return (name || "").replace(/\s*\[.*?\]\s*/g, " ").replace(/Audio Controller\s*/i, "").trim()
    }
    function iconFor(name) {
        var n = (name || "").toLowerCase()
        if (/hdmi|displayport|display port|\bdp\b|tv|monitor/.test(n)) return "󰡁"
        if (/head(phone|set)|bluez|bluetooth|buds|airpod|wh-|wf-/.test(n)) return "󰋋"
        if (/webcam|camera/.test(n)) return "󰖠"
        if (/usb/.test(n)) return "󱊟"
        if (/mic|input|capture/.test(n) && root.fallbackIcon === "󰍬") return "󰍬"
        return root.fallbackIcon
    }

    implicitHeight: header.height + (expanded && multiple ? listWrap.height + 4 : 0)
    clip: true
    Behavior on implicitHeight { Anim { kind: "spatial" } }

    onMultipleChanged: if (!multiple) expanded = false

    Rectangle {
        id: header
        width: parent.width
        height: 42
        radius: Root.Theme.innerRadius
        color: root.expanded ? Root.Theme.accentContainer : Root.Theme.surfaceRaised
        Behavior on color { CAnim {} }

        StateLayer {
            disabled: !root.multiple
            onClicked: root.expanded = !root.expanded
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                radius: 14
                color: Root.Theme.surface
                Text {
                    anchors.centerIn: parent
                    text: root.iconFor(root.current ? root.current.name : "")
                    font.family: Root.Theme.iconFontFamily
                    font.pixelSize: 15
                    color: Root.Theme.accent
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Text {
                    text: root.title
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: Root.Theme.fontSizeXs - 1
                    color: Root.Theme.muted
                }
                Text {
                    Layout.fillWidth: true
                    text: root.current ? root.tidy(root.current.name) : "No device"
                    elide: Text.ElideRight
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: Root.Theme.fontSizeSm
                    color: Root.Theme.text
                }
            }
            Text {
                visible: root.multiple
                text: "󰅀"
                font.family: Root.Theme.iconFontFamily
                font.pixelSize: 16
                color: Root.Theme.subtext
                rotation: root.expanded ? 180 : 0
                Behavior on rotation { Anim { kind: "spatialFast" } }
            }
        }
    }

    Item {
        id: listWrap
        anchors.top: header.bottom
        anchors.topMargin: 4
        width: parent.width
        height: listCol.implicitHeight
        opacity: root.expanded ? 1 : 0
        Behavior on opacity { Anim { kind: "effects" } }

        Column {
            id: listCol
            width: parent.width
            spacing: 2
            Repeater {
                model: root.devices
                delegate: Rectangle {
                    id: drow
                    required property var modelData
                    width: listCol.width
                    height: 36
                    radius: Root.Theme.innerRadius
                    color: "transparent"

                    StateLayer { onClicked: { root.picked(drow.modelData.id); root.expanded = false } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10
                        Text {
                            text: root.iconFor(drow.modelData.name)
                            font.family: Root.Theme.iconFontFamily
                            font.pixelSize: 15
                            color: drow.modelData.isDefault ? Root.Theme.accent : Root.Theme.subtext
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.tidy(drow.modelData.name)
                            elide: Text.ElideRight
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: Root.Theme.fontSizeSm
                            font.weight: drow.modelData.isDefault ? Font.DemiBold : Font.Normal
                            color: drow.modelData.isDefault ? Root.Theme.accent : Root.Theme.text
                        }
                        Text {
                            text: "󰄬"
                            font.family: Root.Theme.iconFontFamily
                            font.pixelSize: 15
                            color: Root.Theme.accent
                            scale: drow.modelData.isDefault ? 1 : 0
                            Behavior on scale { Anim { kind: "spatialFast" } }
                        }
                    }
                }
            }
        }
    }
}
