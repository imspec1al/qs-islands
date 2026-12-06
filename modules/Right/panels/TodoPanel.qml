import QtQuick
import QtQuick.Layouts
import "../../../" as Root
import "../../../Services" as Services
import "../../../components"

Item {
    id: root

    property int maxHeight: 520
    readonly property int preferredWidth: 360
    readonly property int preferredHeight: col.implicitHeight

    // The bar window only takes keyboard focus while this says it wants it.
    // It used to be "whenever visible", which also blocked the dropdown's
    // auto-close forever - so it got stuck open. Now: only while the pointer
    // is over the panel, or there is half-typed text / an open scheduler to
    // protect. Escape clears the field and lets it close normally.
    HoverHandler { id: panelHover }
    readonly property bool wantsKeyboard: root.visible && (panelHover.hovered || newField.text !== "" || scheduling)
    onVisibleChanged: if (visible) focusRetry.restart()
    onWantsKeyboardChanged: if (wantsKeyboard) focusRetry.restart()
    Timer {
        id: focusRetry
        interval: 70; repeat: true
        property int tries: 0
        onTriggered: {
            newField.forceActiveFocus()
            if (newField.activeFocus || ++tries > 12) { stop(); tries = 0 }
        }
    }

    property bool scheduling: false

    function submit() {
        var text = newField.text.trim()
        if (text === "") return
        if (scheduling) {
            Services.TodoService.add(text, { dueAt: sched.effectiveAt, repeat: sched.repeatDays,
                                             hour: sched.hour24, minute: sched.minute })
        } else {
            Services.TodoService.add(text, 0)
        }
        newField.text = ""
        scheduling = false
        sched.reset()
    }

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
                text: "Reminders"
                color: Root.Theme.text
                font.family: Root.Theme.displayFamily
                font.pixelSize: Root.Theme.fontSizeMd
                font.weight: Font.Normal
                Layout.fillWidth: true
            }
            Chip {
                visible: Services.TodoService.items.some(function (i) { return i.done })
                text: "Clear done"
                icon: "󰆴"
                onClicked: Services.TodoService.clearCompleted()
            }
            Rectangle {
                implicitHeight: 22
                implicitWidth: countText.implicitWidth + 16
                radius: 11
                color: Services.TodoService.pendingCount > 0 ? Root.Theme.accentContainer : Root.Theme.surfaceRaised
                Behavior on color { CAnim {} }
                Text {
                    id: countText
                    anchors.centerIn: parent
                    text: Services.TodoService.pendingCount + " left"
                    color: Services.TodoService.pendingCount > 0 ? Root.Theme.accent : Root.Theme.subtext
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: Root.Theme.fontSizeXs
                    font.weight: Font.Medium
                }
            }
        }

        // ---- new reminder ----
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            StyledField {
                id: newField
                Layout.fillWidth: true
                placeholderText: "Remind me to…"
                onAccepted: root.submit()
                Keys.onEscapePressed: { root.scheduling = false; newField.text = ""; newField.focus = false }
            }
            // Clock: opens the scheduler.
            Rectangle {
                Layout.preferredWidth: 32; Layout.preferredHeight: 32
                radius: 16
                color: root.scheduling ? Root.Theme.accentContainer : Root.Theme.surfaceRaised
                Behavior on color { CAnim {} }
                StateLayer { onClicked: root.scheduling = !root.scheduling }
                Text {
                    anchors.centerIn: parent
                    text: "󰥔"
                    font.family: Root.Theme.iconFontFamily
                    font.pixelSize: 16
                    color: root.scheduling ? Root.Theme.accent : Root.Theme.subtext
                }
            }
            Rectangle {
                Layout.preferredWidth: 32; Layout.preferredHeight: 32
                radius: 16
                color: newField.text.trim() !== "" ? Root.Theme.accent : Root.Theme.track
                Behavior on color { CAnim {} }
                StateLayer {
                    tint: Root.Theme.textOnAccent
                    disabled: newField.text.trim() === ""
                    onClicked: root.submit()
                }
                Text {
                    anchors.centerIn: parent
                    text: "󰐕"
                    font.family: Root.Theme.iconFontFamily
                    font.pixelSize: 17
                    color: newField.text.trim() !== "" ? Root.Theme.textOnAccent : Root.Theme.muted
                }
            }
        }

        // ---- scheduler ----
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: root.scheduling ? sched.implicitHeight : 0
            clip: true
            opacity: root.scheduling ? 1 : 0
            visible: Layout.preferredHeight > 0.5
            Behavior on Layout.preferredHeight { Anim { kind: "spatial" } }
            Behavior on opacity { Anim { kind: "effects" } }

            ReminderScheduler {
                id: sched
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
            }
        }

        // ---- list ----
        Text {
            visible: Services.TodoService.items.length === 0
            Layout.fillWidth: true
            Layout.topMargin: 8; Layout.bottomMargin: 8
            horizontalAlignment: Text.AlignHCenter
            text: "Nothing on your list"
            font.family: Root.Theme.fontFamily
            font.pixelSize: Root.Theme.fontSizeSm
            color: Root.Theme.muted
        }

        ListView {
            id: todoList
            Layout.fillWidth: true
            Layout.preferredHeight: contentHeight
            visible: count > 0
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            spacing: 3
            model: Services.TodoService.items

            displaced: Transition { Anim { property: "y"; kind: "spatialFast" } }
            add: Transition {
                ParallelAnimation {
                    Anim { property: "opacity"; from: 0; to: 1; kind: "effects" }
                    Anim { property: "scale"; from: 0.92; to: 1; kind: "spatialFast" }
                }
            }
            remove: Transition { Anim { property: "opacity"; to: 0; kind: "effects" } }

            delegate: Rectangle {
                id: rowRoot
                required property var modelData
                readonly property var item: modelData
                readonly property bool overdue: !item.done && item.dueAt && item.dueAt < Date.now()
                width: ListView.view.width
                height: 46
                radius: Root.Theme.innerRadius
                color: "transparent"

                StateLayer { onClicked: Services.TodoService.toggle(rowRoot.item.id) }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 4
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 20; Layout.preferredHeight: 20
                        radius: 10
                        color: rowRoot.item.done ? Root.Theme.accent : "transparent"
                        border.width: 2
                        border.color: rowRoot.item.done ? Root.Theme.accent : Root.Theme.muted
                        Behavior on color { CAnim {} }
                        Behavior on border.color { CAnim {} }
                        Text {
                            anchors.centerIn: parent
                            text: "󰄬"
                            font.family: Root.Theme.iconFontFamily
                            font.pixelSize: 13
                            color: Root.Theme.textOnAccent
                            scale: rowRoot.item.done ? 1 : 0
                            Behavior on scale { Anim { kind: "spatialFast" } }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            Layout.fillWidth: true
                            text: rowRoot.item.text
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: Root.Theme.fontSizeSm
                            color: rowRoot.item.done ? Root.Theme.muted : Root.Theme.text
                            font.strikeout: rowRoot.item.done
                            elide: Text.ElideRight
                        }
                        RowLayout {
                            visible: !!rowRoot.item.dueAt
                            spacing: 5
                            Text {
                                visible: !!(rowRoot.item.repeat && rowRoot.item.repeat.length)
                                text: "󰑖"
                                font.family: Root.Theme.iconFontFamily
                                font.pixelSize: 12
                                color: Root.Theme.accent
                            }
                            Text {
                                text: {
                                    if (!rowRoot.item.dueAt) return ""
                                    var t = Qt.formatDateTime(new Date(rowRoot.item.dueAt), "h:mm AP")
                                    var rep = rowRoot.item.repeat && rowRoot.item.repeat.length
                                    return rep ? Services.TodoService.repeatLabel(rowRoot.item.repeat) + " · " + t
                                               : Qt.formatDateTime(new Date(rowRoot.item.dueAt), "ddd d MMM · h:mm AP")
                                }
                                font.family: Root.Theme.fontFamily
                                font.pixelSize: Root.Theme.fontSizeXs
                                color: rowRoot.overdue ? Root.Theme.bad : Root.Theme.muted
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 30; Layout.preferredHeight: 30
                        radius: 15
                        color: "transparent"
                        StateLayer { tint: Root.Theme.bad; onClicked: Services.TodoService.remove(rowRoot.item.id) }
                        Text {
                            anchors.centerIn: parent
                            text: "󰅖"
                            font.family: Root.Theme.iconFontFamily
                            font.pixelSize: 15
                            color: Root.Theme.muted
                        }
                    }
                }
            }
        }
    }
}
