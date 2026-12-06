import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell.Widgets
import "../../../" as Root
import "../../../Services" as Services
import "../../../components"

Item {
    id: page
    readonly property bool allowNarrow: true
    readonly property int preferredWidth: 520
    readonly property int preferredHeight: 470

    readonly property var media: Services.MediaService

    // Position only needs ticking while this page is on screen.
    property bool _tracking: false
    onVisibleChanged: {
        if (visible && !_tracking) { media.acquirePosition(); _tracking = true }
        else if (!visible && _tracking) { media.releasePosition(); _tracking = false }
    }
    Component.onDestruction: if (_tracking) media.releasePosition()

    // ---- ambient glow behind everything, breathing with the bass ----
    Shape {
        id: glow
        anchors.horizontalCenter: parent.horizontalCenter
        y: 20
        width: 280; height: 280
        opacity: page.media.isPlaying ? 0.85 : 0.35
        scale: 0.92 + ring.level * 0.22
        Behavior on opacity { Anim { kind: "effects" } }
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: 140; centerY: 140; centerRadius: 140
                focalX: 140; focalY: 140
                GradientStop { position: 0.0; color: Qt.alpha(Root.Theme.accent, 0.13) }
                GradientStop { position: 0.55; color: Qt.alpha(Root.Theme.tertiary, 0.04) }
                GradientStop { position: 1.0; color: "transparent" }
            }
            startX: 0; startY: 0
            PathLine { x: 280; y: 0 }
            PathLine { x: 280; y: 280 }
            PathLine { x: 0; y: 280 }
            PathLine { x: 0; y: 0 }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Root.Theme.spacingLg
        anchors.topMargin: Root.Theme.spacingMd
        spacing: 6

        // ---- visualizer + art ----
        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: ring.width
            Layout.preferredHeight: ring.height

            RingVisualizer {
                id: ring
                anchors.centerIn: parent
                radius: 66
                maxBar: 28
                active: page.visible && page.media.isPlaying
            }

            // Album art: static circle that gently pulses with the bass.
            ClippingRectangle {
                id: disc
                anchors.centerIn: parent
                width: 118; height: 118
                radius: width / 2
                color: Root.Theme.surfaceRaised
                border.width: 2
                border.color: Qt.alpha(Root.Theme.accent, 0.5)
                scale: 1 + ring.level * 0.05
                Behavior on border.color { CAnim {} }

                Image {
                    anchors.fill: parent
                    source: page.media.artUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: 300
                    sourceSize.height: 300
                    visible: page.media.artUrl !== "" && status === Image.Ready
                }
                Text {
                    anchors.centerIn: parent
                    text: page.media.iconGlyph
                    font.family: Root.Theme.iconFontFamily
                    font.pixelSize: 42
                    color: Root.Theme.accent
                    visible: page.media.artUrl === ""
                }
            }
        }

        // ---- track info ----
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 6
            Text {
                text: page.media.iconGlyph
                font.family: Root.Theme.iconFontFamily
                font.pixelSize: 14
                color: Root.Theme.accent
            }
            Text {
                text: page.media.hasPlayer ? (page.media.activePlayer.identity || "Media player") : "No player"
                font.family: Root.Theme.fontFamily
                font.pixelSize: Root.Theme.fontSizeXs + 1
                color: Root.Theme.muted
            }
        }
        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: page.media.hasPlayer ? page.media.title : "Nothing playing"
            font.family: Root.Theme.displayFamily
            font.pixelSize: 22
            font.weight: Font.Light
            color: Root.Theme.text
            elide: Text.ElideRight
        }
        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            visible: page.media.hasPlayer
            text: page.media.album !== "" ? page.media.artist + "  ·  " + page.media.album : page.media.artist
            font.family: Root.Theme.fontFamily
            font.pixelSize: Root.Theme.fontSizeSm
            color: Root.Theme.subtext
            elide: Text.ElideRight
        }

        // ---- seek ----
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            spacing: 10
            opacity: page.media.hasPlayer && page.media.length > 0 ? 1 : 0.35
            Behavior on opacity { Anim { kind: "effects" } }

            Text {
                text: page.media.fmt(seek.pressed ? seek.value : page.media.position)
                font.family: Root.Theme.fontFamily
                font.pixelSize: Root.Theme.fontSizeXs
                color: Root.Theme.subtext
                Layout.preferredWidth: 38
                horizontalAlignment: Text.AlignRight
            }
            ThemedSlider {
                id: seek
                Layout.fillWidth: true
                enabled: page.media.canSeek && page.media.length > 0
                from: 0
                to: Math.max(1, page.media.length)
                Binding on value { value: page.media.position; when: !seek.pressed }
                // commit once on release instead of spamming the player
                onPressedChanged: if (!pressed) page.media.seekTo(value)
                fillColor: Root.Theme.accent
            }
            Text {
                text: page.media.fmt(page.media.length)
                font.family: Root.Theme.fontFamily
                font.pixelSize: Root.Theme.fontSizeXs
                color: Root.Theme.subtext
                Layout.preferredWidth: 38
            }
        }

        // ---- transport ----
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 10

            RoundBtn {
                glyph: "󰒟"
                checked: page.media.shuffle
                enabled: page.media.shuffleSupported
                onClicked: page.media.toggleShuffle()
            }
            RoundBtn { glyph: "󰒮"; size: 42; iconSize: 20; onClicked: page.media.previous() }

            // big play/pause with a soft ring that pulses while playing
            Item {
                Layout.preferredWidth: 64; Layout.preferredHeight: 64
                Rectangle {
                    anchors.centerIn: parent
                    width: 64; height: 64; radius: 32
                    color: "transparent"
                    border.width: 2
                    border.color: Root.Theme.accent
                    opacity: 0
                    scale: 1
                    SequentialAnimation on opacity {
                        running: page.visible && page.media.isPlaying
                        loops: Animation.Infinite
                        NumberAnimation { from: 0.5; to: 0; duration: 1500; easing.type: Easing.OutCubic }
                        PauseAnimation { duration: 300 }
                    }
                    SequentialAnimation on scale {
                        running: page.visible && page.media.isPlaying
                        loops: Animation.Infinite
                        NumberAnimation { from: 1; to: 1.4; duration: 1500; easing.type: Easing.OutCubic }
                        PauseAnimation { duration: 300 }
                    }
                }
                Rectangle {
                    id: playBtn
                    anchors.centerIn: parent
                    width: 56; height: 56; radius: 28
                    color: Root.Theme.accent
                    StateLayer {
                        tint: Root.Theme.textOnAccent
                        onClicked: page.media.playPause()
                    }
                    Text {
                        id: playGlyph
                        anchors.centerIn: parent
                        text: page.media.isPlaying ? "󰏤" : "󰐊"
                        font.family: Root.Theme.iconFontFamily
                        font.pixelSize: 26
                        color: Root.Theme.textOnAccent
                        onTextChanged: playPop.restart()
                        Anim { id: playPop; kind: "spatialFast"; target: playGlyph; property: "scale"; from: 0.6; to: 1 }
                    }
                }
            }

            RoundBtn { glyph: "󰒭"; size: 42; iconSize: 20; onClicked: page.media.next() }
            RoundBtn {
                glyph: page.media.loopMode === 1 ? "󰑘" : "󰑖"
                checked: page.media.loopMode !== 0
                enabled: page.media.loopAvailable
                onClicked: page.media.cycleLoop()
            }
        }

        // ---- bottom: player volume + player switcher ----
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            spacing: 10

            Text {
                visible: page.media.volumeSupported
                text: page.media.playerVolume < 0.01 ? "󰖁" : (page.media.playerVolume < 0.5 ? "󰖀" : "󰕾")
                font.family: Root.Theme.iconFontFamily
                font.pixelSize: 16
                color: Root.Theme.subtext
            }
            ThemedSlider {
                id: pvol
                visible: page.media.volumeSupported
                Layout.preferredWidth: 120
                from: 0; to: 1
                Binding on value { value: page.media.playerVolume; when: !pvol.pressed }
                onMoved: page.media.setPlayerVolume(value)
                fillColor: Root.Theme.accent
            }
            Item { Layout.fillWidth: true }

            // switch between players when several are running
            Row {
                spacing: 6
                visible: page.media.players.length > 1
                Repeater {
                    model: page.media.players
                    delegate: Rectangle {
                        id: pchip
                        required property var modelData
                        readonly property bool current: modelData === page.media.activePlayer
                        width: 32; height: 32; radius: 16
                        color: current ? Root.Theme.accentContainer : Root.Theme.surfaceRaised
                        border.width: 1
                        border.color: current ? Root.Theme.accent : Root.Theme.border
                        Behavior on color { CAnim {} }
                        Behavior on border.color { CAnim {} }
                        StateLayer { onClicked: page.media.chosenPlayer = pchip.modelData }
                        Text {
                            anchors.centerIn: parent
                            text: page.media.glyphFor(pchip.modelData.identity)
                            font.family: Root.Theme.iconFontFamily
                            font.pixelSize: 15
                            color: pchip.current ? Root.Theme.accent : Root.Theme.subtext
                        }
                    }
                }
            }
        }
    }
}
