import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../" as Root
import "../../../Services" as Services
import "../../../components"

// One row of the launcher list. `kind` picks the look:
//   app     - an application (launch / hide / favourite / folder buttons)
//   folder  - a collapsible folder
//   cmd     - a command-palette result
//   header  - a small section label
//   picker  - the "move to folder" strip that opens under an app
Item {
    id: row

    property string rowKey: ""
    property string kind: "app"
    property string appId: ""
    property string name: ""
    property string description: ""
    property string iconName: ""
    property string glyph: ""
    property bool isFav: false
    property string folderId: ""
    property string folderName: ""
    property int depth: 0
    property bool expanded: false
    property int count: 0
    property bool highlighted: false
    property bool dim: false

    signal launch()
    signal hide()
    signal toggleFav()
    signal folderClicked()
    signal toggleExpand()
    signal deleteFolder()
    signal pickFolder(string fid)
    signal createFolder(string folderName)

    implicitHeight: loader.item ? loader.item.implicitHeight : 56
    height: implicitHeight

    Loader {
        id: loader
        anchors.left: parent.left
        anchors.right: parent.right
        sourceComponent: row.kind === "header" ? headerC
            : row.kind === "folder" ? folderC
            : row.kind === "picker" ? pickerC
            : appC           // app + cmd share the same look
    }

    // ------------------------------------------------------------------
    Component {
        id: headerC
        Item {
            implicitHeight: 30
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 4
                text: row.name.toUpperCase()
                color: Root.Theme.muted
                font.family: Root.Theme.fontFamily
                font.pixelSize: Root.Theme.fontSizeXs - 1
                font.weight: Font.Medium
                font.letterSpacing: 1.2
            }
        }
    }

    // ------------------------------------------------------------------
    Component {
        id: appC
        Rectangle {
            id: app
            implicitHeight: 56
            readonly property bool isCmd: row.kind === "cmd"
            radius: Root.Theme.compactRadius
            color: row.highlighted ? Root.Theme.accentContainer : "transparent"
            opacity: row.dim ? 0.6 : 1.0
            border.width: 1
            border.color: row.highlighted ? Qt.alpha(Root.Theme.accent, 0.4) : "transparent"
            Behavior on color { CAnim {} }
            Behavior on border.color { CAnim {} }
            Behavior on opacity { Anim { kind: "effects" } }

            StateLayer { onClicked: row.launch() }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8 + row.depth * 22
                anchors.rightMargin: 8
                anchors.topMargin: 8
                anchors.bottomMargin: 8
                spacing: 12
                Behavior on anchors.leftMargin { Anim { kind: "spatialFast" } }

                // icon / glyph tile
                Item {
                    Layout.preferredWidth: 36; Layout.preferredHeight: 36
                    Rectangle {
                        anchors.fill: parent
                        radius: 18
                        color: app.isCmd ? Root.Theme.surfaceHigh : Root.Theme.surfaceRaised
                        border.width: 1
                        border.color: Root.Theme.border
                        visible: icon.status !== Image.Ready
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: icon.status !== Image.Ready
                        text: app.isCmd ? row.glyph : row.name.charAt(0).toUpperCase()
                        font.family: app.isCmd ? Root.Theme.iconFontFamily : Root.Theme.displayFamily
                        font.pixelSize: 19
                        color: Root.Theme.accent
                    }
                    Image {
                        id: icon
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        smooth: true
                        sourceSize.width: 72
                        sourceSize.height: 72
                        visible: status === Image.Ready
                        source: row.iconName !== "" ? Services.AppsService.iconSource(row.iconName) : ""
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    RowLayout {
                        spacing: 8
                        Text {
                            text: row.name
                            Layout.maximumWidth: 360
                            elide: Text.ElideRight
                            font.family: Root.Theme.displayFamily
                            font.pixelSize: 16
                            font.weight: Font.Normal
                            color: Root.Theme.text
                        }
                        // small folder badge when searching
                        Rectangle {
                            visible: row.folderName !== "" && row.depth === 0 && !app.isCmd
                            implicitWidth: badge.implicitWidth + 12; implicitHeight: 16
                            radius: 8
                            color: Root.Theme.surfaceHigh
                            Text {
                                id: badge
                                anchors.centerIn: parent
                                text: "󰉋 " + row.folderName
                                font.family: Root.Theme.iconFontFamily
                                font.pixelSize: 10
                                color: Root.Theme.subtext
                            }
                        }
                    }
                    Text {
                        text: row.description
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: 13
                        color: Root.Theme.subtext
                    }
                }

                // action buttons (apps only)
                Rectangle {
                    visible: !app.isCmd
                    Layout.preferredWidth: 30; Layout.preferredHeight: 30
                    radius: 15
                    color: "transparent"
                    StateLayer { onClicked: row.folderClicked() }
                    Text {
                        anchors.centerIn: parent
                        text: "󰉋"
                        font.family: Root.Theme.iconFontFamily
                        font.pixelSize: 16
                        color: row.folderId !== "" ? Root.Theme.accent : Root.Theme.muted
                    }
                }
                Rectangle {
                    visible: !app.isCmd
                    Layout.preferredWidth: 30; Layout.preferredHeight: 30
                    radius: 15
                    color: "transparent"
                    StateLayer { onClicked: row.hide() }
                    Text {
                        anchors.centerIn: parent
                        text: row.dim ? "󰈈" : "󰈉"
                        font.family: Root.Theme.iconFontFamily
                        font.pixelSize: 16
                        color: Root.Theme.muted
                    }
                }
                Rectangle {
                    visible: !app.isCmd
                    Layout.preferredWidth: 30; Layout.preferredHeight: 30
                    radius: 15
                    color: "transparent"
                    StateLayer { onClicked: row.toggleFav() }
                    Text {
                        id: star
                        anchors.centerIn: parent
                        text: row.isFav ? "󰓎" : "󰓏"
                        font.family: Root.Theme.iconFontFamily
                        font.pixelSize: 18
                        color: row.isFav ? Root.Theme.accent : Root.Theme.muted
                        Behavior on color { CAnim {} }
                    }
                    Connections {
                        target: row
                        function onIsFavChanged() { if (row.isFav) starPop.restart() }
                    }
                    Anim { id: starPop; kind: "spatialFast"; target: star; property: "scale"; from: 0.4; to: 1 }
                }
            }
        }
    }

    // ------------------------------------------------------------------
    Component {
        id: folderC
        Rectangle {
            id: folder
            implicitHeight: 52
            radius: Root.Theme.compactRadius
            color: row.highlighted ? Root.Theme.accentContainer : Root.Theme.surfaceRaised
            Behavior on color { CAnim {} }
            border.width: 1
            border.color: row.highlighted ? Qt.alpha(Root.Theme.accent, 0.4) : "transparent"
            Behavior on border.color { CAnim {} }

            StateLayer { onClicked: row.toggleExpand() }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 34; Layout.preferredHeight: 34
                    radius: 12
                    color: Root.Theme.surface
                    Text {
                        anchors.centerIn: parent
                        text: row.expanded ? "󰝰" : "󰉋"
                        font.family: Root.Theme.iconFontFamily
                        font.pixelSize: 18
                        color: Root.Theme.accent
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                        text: row.name
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        font.family: Root.Theme.displayFamily
                        font.pixelSize: 16
                        color: Root.Theme.text
                    }
                    Text {
                        text: row.count === 0 ? "Empty - add apps with the folder button" : row.count + (row.count === 1 ? " app" : " apps")
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: 12
                        color: Root.Theme.muted
                    }
                }
                Rectangle {
                    Layout.preferredWidth: 30; Layout.preferredHeight: 30
                    radius: 15
                    color: "transparent"
                    StateLayer { tint: Root.Theme.bad; onClicked: row.deleteFolder() }
                    Text {
                        anchors.centerIn: parent
                        text: "󰆴"
                        font.family: Root.Theme.iconFontFamily
                        font.pixelSize: 15
                        color: Root.Theme.muted
                    }
                }
                Text {
                    text: "󰅂"
                    font.family: Root.Theme.iconFontFamily
                    font.pixelSize: 16
                    color: Root.Theme.subtext
                    rotation: row.expanded ? 90 : 0
                    Behavior on rotation { Anim { kind: "spatialFast" } }
                }
            }
        }
    }

    // ------------------------------------------------------------------
    Component {
        id: pickerC
        Rectangle {
            id: picker
            implicitHeight: pcol.implicitHeight + 20
            radius: Root.Theme.innerRadius + 2
            color: Root.Theme.surfaceRaised
            property bool creating: false

            ColumnLayout {
                id: pcol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: 10
                anchors.leftMargin: 18
                spacing: 8

                Text {
                    text: "Move " + row.name + " to a folder"
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: Root.Theme.fontSizeXs
                    color: Root.Theme.subtext
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: Services.AppsService.folders
                        delegate: Chip {
                            required property var modelData
                            text: modelData.name
                            icon: "󰉋"
                            primary: modelData.id === row.folderId
                            onClicked: row.pickFolder(modelData.id === row.folderId ? "" : modelData.id)
                        }
                    }
                    Chip {
                        visible: row.folderId !== ""
                        text: "Remove from folder"
                        danger: true
                        onClicked: row.pickFolder("")
                    }
                    Chip {
                        visible: !picker.creating
                        text: "New folder"
                        icon: "󰐕"
                        onClicked: { picker.creating = true; newField.forceActiveFocus() }
                    }
                }
                StyledField {
                    id: newField
                    Layout.fillWidth: true
                    visible: picker.creating
                    placeholderText: "Folder name, then Enter"
                    onAccepted: { if (text.trim() !== "") row.createFolder(text.trim()) }
                    Keys.onEscapePressed: { picker.creating = false; text = "" }
                }
            }
        }
    }
}
