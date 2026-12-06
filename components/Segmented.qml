import QtQuick
import QtQuick.Layouts
import "../" as Root

// Segmented control with a sliding highlight (same feel as the AM/PM switch).
Rectangle {
    id: root
    property var model: []                  // [{ key, label, icon }]
    property string current: ""
    signal picked(string key)

    implicitHeight: 44
    radius: Root.Theme.innerRadius + 2
    color: Root.Theme.surface

    readonly property int count: Math.max(1, model.length)
    readonly property int idx: {
        for (var i = 0; i < model.length; i++) if (model[i].key === current) return i
        return -1
    }

    Rectangle {
        visible: root.idx >= 0
        y: 4
        height: parent.height - 8
        width: (parent.width - 8) / root.count
        x: 4 + Math.max(0, root.idx) * width
        radius: Root.Theme.innerRadius
        color: Root.Theme.accent
        Behavior on x { Anim { kind: "spatialFast" } }
    }

    Row {
        anchors.fill: parent
        anchors.margins: 4
        Repeater {
            model: root.model
            delegate: Item {
                id: seg
                required property var modelData
                required property int index
                readonly property bool on: index === root.idx
                width: (root.width - 8) / root.count
                height: root.height - 8

                StateLayer {
                    pressScale: false
                    radius: Root.Theme.innerRadius
                    tint: seg.on ? Root.Theme.textOnAccent : Root.Theme.text
                    onClicked: root.picked(seg.modelData.key)
                }
                Column {
                    anchors.centerIn: parent
                    spacing: 1
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: seg.modelData.icon || ""
                        visible: text !== ""
                        font.family: Root.Theme.iconFontFamily
                        font.pixelSize: 17
                        color: seg.on ? Root.Theme.textOnAccent : Root.Theme.subtext
                        Behavior on color { CAnim {} }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: seg.modelData.label
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: Root.Theme.fontSizeXs
                        font.weight: Font.DemiBold
                        color: seg.on ? Root.Theme.textOnAccent : Root.Theme.subtext
                        Behavior on color { CAnim {} }
                    }
                }
            }
        }
    }
}
