import QtQuick
import QtQuick.Layouts
import Quickshell.Wayland
import "../../../" as Root
import "../../../Services" as Services
import "../../../components"

Item {
    id: page
    readonly property int preferredWidth: 580
    readonly property int preferredHeight: 470

    readonly property var activeToplevel: ToplevelManager.activeToplevel
    readonly property var media: Services.MediaService

    // ---- ref-counted services: only run while this page is on screen ----
    property bool _counted: false
    onVisibleChanged: {
        if (visible && !_counted) {
            media.acquirePosition(); _counted = true
            clockTimer.sync()
            reveal.restart()
        } else if (!visible && _counted) {
            media.releasePosition(); _counted = false
            clockTimer.stop()
            reveal.stop()
        }
    }
    Component.onDestruction: if (_counted) media.releasePosition()

    // ---- clock: wakes once a minute, on the minute ----
    property date now: new Date()
    Timer {
        id: clockTimer
        repeat: false
        function sync() {
            page.now = new Date()
            interval = 60000 - (page.now.getSeconds() * 1000 + page.now.getMilliseconds()) + 40
            restart()
        }
        onTriggered: sync()
    }
    readonly property string hourText: Qt.formatDateTime(now, "h AP").split(" ")[0]
    readonly property string minuteText: Qt.formatDateTime(now, "mm")
    readonly property string ampmText: Qt.formatDateTime(now, "AP")
    readonly property string dateText: Qt.formatDateTime(now, "dddd, MMMM d")
    readonly property string greeting: {
        var h = now.getHours()
        return h < 5 ? "Still up" : h < 12 ? "Good morning" : h < 17 ? "Good afternoon" : h < 21 ? "Good evening" : "Good night"
    }

    // slow heartbeat for the clock colon
    property bool beat: true
    Timer { interval: 1000; repeat: true; running: page.visible; onTriggered: page.beat = !page.beat }

    // ---- staggered entrance (tiles settle in one after another) ----
    property real revealed: 1
    NumberAnimation { id: reveal; target: page; property: "revealed"; from: 0; to: 1; duration: 620; easing.type: Easing.OutCubic }
    function stage(i) { return Math.max(0, Math.min(1, (revealed - i * 0.13) / 0.55)) }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Root.Theme.spacingLg
        spacing: 12

        // Header: greeting + whatever window is focused
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                text: page.greeting
                font.family: Root.Theme.displayFamily
                font.pixelSize: 22
                font.weight: Font.Light
                color: Root.Theme.text
            }
            Text {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: 2
                text: page.activeToplevel ? (page.activeToplevel.title || page.activeToplevel.appId || "") : ""
                font.family: Root.Theme.fontFamily
                font.pixelSize: 13
                color: Root.Theme.muted
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignRight
            }
        }

        // Clock + weather
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 128
            spacing: 12

            DashTile {
                progress: page.stage(0)
                Layout.preferredWidth: 236
                Layout.fillHeight: true
                clip: true

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: Root.Theme.compactRadius - 1
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Qt.alpha(Root.Theme.accent, 0.10) }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 2
                    Row {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 0
                        Text {
                            text: page.hourText
                            font.family: Root.Theme.displayFamily
                            font.pixelSize: 58
                            font.weight: Font.Light
                            color: Root.Theme.text
                        }
                        Text {
                            id: colon
                            text: ":"
                            font.family: Root.Theme.displayFamily
                            font.pixelSize: 58
                            font.weight: Font.Light
                            color: Root.Theme.accent
                            // 1 Hz tick with a short fade: frames are only drawn during
                            // the fade, not continuously.
                            opacity: page.beat ? 1 : 0.3
                            Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.InOutSine } }
                        }
                        Text {
                            text: page.minuteText
                            font.family: Root.Theme.displayFamily
                            font.pixelSize: 58
                            font.weight: Font.Light
                            color: Root.Theme.text
                        }
                        Text {
                            anchors.baseline: undefined
                            y: 14
                            leftPadding: 6
                            text: page.ampmText
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: 14
                            font.weight: Font.Medium
                            color: Root.Theme.accent
                        }
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: page.dateText
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: 14
                        color: Root.Theme.subtext
                    }
                }
            }

            DashTile {
                progress: page.stage(1)
                Layout.fillWidth: true
                Layout.fillHeight: true
                opacity: progress * (Services.WeatherService.ready ? 1 : 0.55)

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 14
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            text: Services.WeatherService.ready ? Math.round(Services.WeatherService.tempF) + "°" : "--°"
                            font.family: Root.Theme.displayFamily
                            font.pixelSize: 46
                            font.weight: Font.Light
                            color: Root.Theme.text
                        }
                        Text {
                            Layout.fillWidth: true
                            text: Services.WeatherService.ready ? Services.WeatherService.condition : "Loading…"
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: 15
                            color: Root.Theme.subtext
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: Services.WeatherService.cityName !== ""
                            text: "󰍎 " + Services.WeatherService.cityName
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: 13
                            color: Root.Theme.muted
                            elide: Text.ElideRight
                        }
                    }
                    Text {
                        id: wIcon
                        text: Services.WeatherService.ready ? Services.WeatherService.iconGlyph : "󰑐"
                        font.family: Root.Theme.iconFontFamily
                        font.pixelSize: 54
                        color: Root.Theme.warn
                        // settles in with the tile instead of bobbing forever
                        scale: 0.8 + 0.2 * page.stage(2)
                        rotation: (1 - page.stage(2)) * -12
                    }
                }
            }
        }

        // Now playing
        DashTile {
            progress: page.stage(2)
            Layout.fillWidth: true
            Layout.preferredHeight: 96
            clip: true

            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: Root.Theme.compactRadius - 1
                opacity: page.media.isPlaying ? 1 : 0
                Behavior on opacity { Anim { kind: "effects" } }
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.alpha(Root.Theme.accent, 0.12) }
                    GradientStop { position: 0.7; color: "transparent" }
                }
            }
            RowLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 14

                Rectangle {
                    Layout.preferredWidth: 68; Layout.preferredHeight: 68
                    radius: 12
                    color: Root.Theme.overlay
                    clip: true
                    scale: page.media.isPlaying ? 1 : 0.94
                    Behavior on scale { Anim { kind: "spatial" } }
                    Image {
                        anchors.fill: parent
                        source: page.media.artUrl
                        sourceSize.width: 136; sourceSize.height: 136
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        visible: page.media.artUrl !== "" && status === Image.Ready
                    }
                    Text {
                        anchors.centerIn: parent
                        text: page.media.hasPlayer ? page.media.iconGlyph : "󰝛"
                        font.family: Root.Theme.iconFontFamily
                        font.pixelSize: 28
                        color: Root.Theme.accent
                        visible: page.media.artUrl === ""
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        text: page.media.hasPlayer ? page.media.title : "Nothing playing"
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: 16
                        font.weight: Font.Medium
                        color: Root.Theme.text
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        text: page.media.hasPlayer ? page.media.artist : "Play something and it shows up here"
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: 13
                        color: Root.Theme.subtext
                        elide: Text.ElideRight
                    }
                    Item { Layout.preferredHeight: 4 }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 4
                        radius: 2
                        color: Root.Theme.track
                        visible: page.media.hasPlayer && page.media.length > 0
                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(1, page.media.position / Math.max(1, page.media.length)))
                            height: parent.height
                            radius: 2
                            color: Root.Theme.accent
                        }
                    }
                }

                RowLayout {
                    spacing: 6
                    RoundBtn { glyph: "󰒮"; size: 34; iconSize: 17; onClicked: page.media.previous() }
                    Rectangle {
                        Layout.preferredWidth: 42; Layout.preferredHeight: 42
                        radius: page.media.isPlaying ? 14 : 21
                        color: Root.Theme.accent
                        Behavior on radius { Anim { kind: "spatialFast" } }
                        StateLayer { tint: Root.Theme.textOnAccent; onClicked: page.media.playPause() }
                        Text {
                            anchors.centerIn: parent
                            text: page.media.isPlaying ? "󰏤" : "󰐊"
                            font.family: Root.Theme.iconFontFamily; font.pixelSize: 20
                            color: Root.Theme.textOnAccent
                        }
                    }
                    RoundBtn { glyph: "󰒭"; size: 34; iconSize: 17; onClicked: page.media.next() }
                }
            }
        }

        Item { Layout.fillHeight: true }

        // This week at a glance: today is lifted, days with reminders get a dot.
        DashTile {
            progress: page.stage(3)
            Layout.fillWidth: true
            Layout.preferredHeight: 104

            RowLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 6

                Repeater {
                    model: 7
                    delegate: Item {
                        id: day
                        required property int index
                        readonly property date d: new Date(page.now.getFullYear(), page.now.getMonth(),
                                                          page.now.getDate() - page.now.getDay() + index)
                        readonly property bool today: index === page.now.getDay()
                        readonly property int due: {
                            var n = 0, items = Services.TodoService.items
                            for (var i = 0; i < items.length; i++) {
                                if (!items[i].dueAt || items[i].done) continue
                                if (new Date(items[i].dueAt).toDateString() === d.toDateString()) n++
                            }
                            return n
                        }
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Rectangle {
                            anchors.fill: parent
                            radius: Root.Theme.innerRadius
                            color: day.today ? Root.Theme.accentContainer : (dayMouse.containsMouse ? Root.Theme.overlay : "transparent")
                            border.width: day.today ? 1 : 0
                            border.color: Qt.alpha(Root.Theme.accent, 0.4)
                            Behavior on color { CAnim {} }
                        }
                        Column {
                            anchors.centerIn: parent
                            spacing: 5
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Qt.formatDate(day.d, "ddd").toUpperCase()
                                font.family: Root.Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                font.letterSpacing: 1
                                color: day.today ? Root.Theme.accent : Root.Theme.muted
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: day.d.getDate()
                                font.family: Root.Theme.displayFamily
                                font.pixelSize: 24
                                font.weight: Font.Light
                                color: day.today ? Root.Theme.text : Root.Theme.subtext
                            }
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                height: 6
                                spacing: 3
                                Repeater {
                                    model: Math.min(3, day.due)
                                    delegate: Rectangle { width: 6; height: 6; radius: 3; color: Root.Theme.accent }
                                }
                            }
                        }
                        MouseArea { id: dayMouse; anchors.fill: parent; hoverEnabled: true }
                    }
                }
            }
        }
    }
}
