import QtQuick
import ".." // for PageController
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../../" as Root
import "../../../components"

Item {
    id: page
    readonly property int preferredWidth: 640
    readonly property int preferredHeight: 480

    property var wallpapers: []
    property string currentPath: ""
    property PageController controller

    function refresh() { listProc.running = true }
    Component.onCompleted: refresh()

    // Lists ~/Pictures/Wallpapers via a real shell command instead of
    // Qt.labs.folderlistmodel's FolderListModel. FolderListModel needs a
    // "file://" + Quickshell.env("HOME") URL to build correctly, but this
    // file never imported the `Quickshell` module (only `Quickshell.Io`),
    // so `Quickshell.env` was undefined and the folder URL silently
    // resolved to nothing - the grid was always empty. `find` sidesteps
    // that entirely and also lets us sort by filename.
    property Process listProc: Process {
        command: ["sh", "-c", "find \"$HOME/Pictures/Wallpapers\" -maxdepth 1 -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \\) 2>/dev/null | sort"]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = text.trim().length > 0 ? text.trim().split("\n") : []
                page.wallpapers = lines
            }
        }
    }

    // ~/.local/bin/wallpaper was being passed straight to Process as the
    // command itself. Process execs argv directly - it never goes through a
    // shell, so "~" is just a literal character to it, not an expansion.
    // Routing through `sh -c` lets the shell expand ~ and $HOME properly.
    property Process setWallProc: Process {}
    function applyWallpaper(path) {
        page.currentPath = path
        setWallProc.command = ["sh", "-c", "\"$HOME/.local/bin/wallpaper\" \"$1\"", "--", path]
        setWallProc.running = true
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Root.Theme.spacingLg
        spacing: Root.Theme.spacingMd

        Text { font.family: Root.Theme.displayFamily; text: "Wallpapers"; font.pixelSize: 22; font.weight: Font.Light; color: Root.Theme.text }

        Text {
            font.family: Root.Theme.fontFamily
            visible: page.wallpapers.length === 0
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 40
            text: "No wallpapers found in ~/Pictures/Wallpapers"
            color: Root.Theme.muted
            font.pixelSize: 16
        }

        GridView {
            id: wallGrid
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: page.wallpapers.length > 0
            cellWidth: 148
            cellHeight: 106
            clip: true
            model: page.wallpapers

            SmartWheel { flick: wallGrid; controller: page.controller }

            delegate: Item {
                width: 148; height: 106

                Rectangle {
                    id: card
                    anchors.fill: parent
                    anchors.margins: 6
                    radius: Root.Theme.compactRadius
                    color: Root.Theme.surface
                    clip: true
                    scale: wallHover.hovered ? 1.05 : 1.0
                    border.width: (page.currentPath === modelData) ? 2 : (wallHover.hovered ? 2 : 0)
                    border.color: (page.currentPath === modelData) ? Root.Theme.accent : Root.Theme.borderLit

                    Behavior on scale { Anim { kind: "spatialFast" } }
                    Behavior on border.width { Anim { kind: "effects" } }
                    Behavior on border.color { CAnim {} }

                    Image {
                        anchors.fill: parent
                        source: "file://" + modelData
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        // decode at thumbnail size: full-resolution wallpapers
                        // were being decoded (and kept) in memory
                        sourceSize.width: 360
                        sourceSize.height: 240
                        opacity: status === Image.Ready ? 1 : 0
                        Behavior on opacity { Anim { kind: "effects" } }
                    }

                    Rectangle {
                        visible: page.currentPath === modelData
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: 6
                        width: 20; height: 20; radius: 10
                        color: Root.Theme.accent
                        Text {
                            font.family: Root.Theme.fontFamily
                            anchors.centerIn: parent
                            text: "\u2713"
                            font.pixelSize: 15
                            font.bold: true
                            color: Root.Theme.textOnAccent
                        }
                    }

                    HoverHandler { id: wallHover }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: page.applyWallpaper(modelData) }
                }
            }
        }
    }
}

