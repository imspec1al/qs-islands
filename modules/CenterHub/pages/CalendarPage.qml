import QtQuick
import ".." // for PageController
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../../../" as Root
import "../../../components"
import "../../../Services" as Services

Item {
    id: page
    readonly property int preferredWidth: 800
    readonly property int preferredHeight: 460

    property PageController controller

    // Re-evaluated at every midnight (and when the machine wakes up) so
    // "today" never goes stale while the shell keeps running.
    property date today: new Date()
    Timer {
        id: dayTimer
        repeat: false
        running: true
        function arm() {
            var n = new Date()
            interval = Math.max(1000, new Date(n.getFullYear(), n.getMonth(), n.getDate() + 1, 0, 0, 1) - n)
            restart()
        }
        Component.onCompleted: arm()
        onTriggered: {
            var old = page.today
            var fresh = new Date()
            if (fresh.toDateString() !== old.toDateString()) {
                // Follow along only if the view was sitting on the old today.
                var followView = page.viewYear === old.getFullYear() && page.viewMonth === old.getMonth()
                var followSel = page.selectedDate.toDateString() === old.toDateString()
                page.today = fresh
                if (followView) { page.viewYear = fresh.getFullYear(); page.viewMonth = fresh.getMonth() }
                if (followSel) page.selectedDate = fresh
            }
            arm()
        }
    }
    // A suspended laptop can sleep through the timer: re-check when shown.
    onVisibleChanged: if (visible) {
        var fresh = new Date()
        if (fresh.toDateString() !== today.toDateString()) dayTimer.interval = 1, dayTimer.restart()
    }

    property int viewYear: today.getFullYear()
    property int viewMonth: today.getMonth() // 0-11
    
    // Track selected date from calendar
    property date selectedDate: new Date()

    readonly property var monthNames: ["January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December"]

    function goPrevMonth() {
        if (viewMonth === 0) { viewMonth = 11; viewYear -= 1 }
        else viewMonth -= 1
    }
    function goNextMonth() {
        if (viewMonth === 11) { viewMonth = 0; viewYear += 1 }
        else viewMonth += 1
    }
    function goToday() {
        viewYear = today.getFullYear()
        viewMonth = today.getMonth()
        selectedDate = new Date()
    }

    readonly property var gridDays: {
        var firstOfMonth = new Date(viewYear, viewMonth, 1)
        var startOffset = firstOfMonth.getDay() // 0 = Sunday
        var start = new Date(viewYear, viewMonth, 1 - startOffset)
        var days = []
        for (var i = 0; i < 42; i++) {
            var d = new Date(start.getFullYear(), start.getMonth(), start.getDate() + i)
            
            var hasEvents = Services.TodoService.items.some(function(item) {
                if (!item.dueAt) return false
                var itemDate = new Date(item.dueAt)
                return itemDate.toDateString() === d.toDateString()
            })

            days.push({
                date: d,
                day: d.getDate(),
                inMonth: d.getMonth() === viewMonth,
                isToday: d.toDateString() === today.toDateString(),
                isSelected: d.toDateString() === page.selectedDate.toDateString(),
                hasEvents: hasEvents
            })
        }
        return days
    }

    // Chronologically sorted model
    readonly property var sortedTodoList: {
        var itemsCopy = Services.TodoService.items.slice()
        return itemsCopy.sort(function(a, b) {
            // Put items with a set due date first, sorted by time
            if (a.dueAt && b.dueAt) {
                return a.dueAt - b.dueAt
            }
            if (a.dueAt && !b.dueAt) return -1
            if (!a.dueAt && b.dueAt) return 1
            return 0
        })
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: Root.Theme.spacingLg * 1.2
        spacing: Root.Theme.spacingLg

        // ---- Calendar Grid ----
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 1          // equal share with the reminders column
            spacing: Root.Theme.spacingMd

            RowLayout {
                Layout.fillWidth: true
                Text {
                    font.family: Root.Theme.displayFamily
                    text: page.monthNames[page.viewMonth] + " " + page.viewYear
                    font.pixelSize: 22
                    font.weight: Font.Light
                    color: Root.Theme.text
                    Layout.fillWidth: true
                }
                RowLayout {
                    spacing: 14
                    Text {
                        text: "󰅁"
                        font.family: Root.Theme.iconFontFamily
                        font.pixelSize: 19
                        color: prevHover.hovered ? Root.Theme.text : Root.Theme.muted
                        Behavior on color { ColorAnimation { duration: Root.Theme.microDuration } }
                        HoverHandler { id: prevHover }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: page.goPrevMonth() }
                    }
                    Text {
                        font.family: Root.Theme.fontFamily
                        text: "Today"
                        font.pixelSize: 15
                        color: todayHover.hovered ? Root.Theme.accent : Root.Theme.subtext
                        Behavior on color { ColorAnimation { duration: Root.Theme.microDuration } }
                        HoverHandler { id: todayHover }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: page.goToday() }
                    }
                    Text {
                        text: "󰅂"
                        font.family: Root.Theme.iconFontFamily
                        font.pixelSize: 19
                        color: nextHover.hovered ? Root.Theme.text : Root.Theme.muted
                        Behavior on color { ColorAnimation { duration: Root.Theme.microDuration } }
                        HoverHandler { id: nextHover }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: page.goNextMonth() }
                    }
                }
            }

            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 7
                columnSpacing: 4
                rowSpacing: 4

                Repeater {
                    model: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
                    Text {
                        font.family: Root.Theme.fontFamily
                        text: modelData
                        font.pixelSize: 15
                        font.bold: true
                        color: Root.Theme.muted
                        horizontalAlignment: Text.AlignHCenter
                        Layout.fillWidth: true
                    }
                }

                Repeater {
                    model: page.gridDays
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Root.Theme.compactRadius
                        
                        color: modelData.isSelected ? Root.Theme.accent
                            : (modelData.isToday ? Root.Theme.overlay
                            : (dayHover.hovered && modelData.inMonth ? Root.Theme.overlay : "transparent"))
                        
                        border.width: modelData.isToday && !modelData.isSelected ? 1.5 : 0
                        border.color: Root.Theme.accent
                        opacity: modelData.inMonth ? 1 : 0.35
                        Behavior on color { ColorAnimation { duration: Root.Theme.microDuration } }

                        Text {
                            font.family: Root.Theme.fontFamily
                            anchors.centerIn: parent
                            text: modelData.day.toString()
                            font.pixelSize: 16
                            font.bold: modelData.isSelected || modelData.isToday
                            color: modelData.isSelected ? Root.Theme.surface : Root.Theme.text
                        }

                        Rectangle {
                            visible: modelData.hasEvents
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 4
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 4
                            height: 4
                            radius: 2
                            color: modelData.isSelected ? Root.Theme.surface : Root.Theme.accent
                        }

                        HoverHandler { id: dayHover }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { 
                            onTapped: {
                                page.selectedDate = modelData.date
                                if (!modelData.inMonth) {
                                    page.viewMonth = modelData.date.getMonth()
                                    page.viewYear = modelData.date.getFullYear()
                                }
                            }
                        }
                    }
                }
            }
        }

        Rectangle { Layout.fillHeight: true; Layout.preferredWidth: 1; color: Root.Theme.border }

        // ---- Reminders / Checklist ----
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 1          // equal share with the calendar column
            spacing: Root.Theme.spacingSm

            RowLayout {
                Layout.fillWidth: true
                Text {
                    font.family: Root.Theme.displayFamily
                    text: "Reminders"
                    font.pixelSize: 17
                    font.weight: Font.Normal
                    color: Root.Theme.text
                    Layout.fillWidth: true
                }
                
                // Add / Submit Button
                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 6
                    color: Root.Theme.accent
                    
                    Text {
                        anchors.centerIn: parent
                        text: "󰐕"
                        font.family: Root.Theme.iconFontFamily
                        font.pixelSize: 16
                        color: Root.Theme.surface
                    }

                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            if (newTodoField.text.trim() !== "") {
                                page.submitTodo()
                            } else {
                                dueRowContainer.expanded = !dueRowContainer.expanded
                            }
                        }
                    }
                }
            }

            // Text Input Box
            TextField {
                id: newTodoField
                Layout.fillWidth: true
                placeholderText: "Add a reminder..."
                placeholderTextColor: Root.Theme.muted
                font.pixelSize: Root.Theme.fontSizeSm
                color: Root.Theme.text
                padding: 8
                
                background: Rectangle {
                    color: Root.Theme.surface
                    radius: Root.Theme.compactRadius
                    border.width: newTodoField.activeFocus ? 1.5 : 1
                    border.color: newTodoField.activeFocus ? Root.Theme.accent : Root.Theme.border
                    Behavior on border.color { ColorAnimation { duration: Root.Theme.microDuration } }
                }
                onAccepted: page.submitTodo()
            }

            // Options Container: same scheduler as the right-pill panel, but
            // dated from the day selected in the calendar grid.
            Item {
                id: dueRowContainer
                Layout.fillWidth: true
                Layout.preferredHeight: dueRowContainer.expanded ? Math.min(scheduler.implicitHeight, 300) : 0
                clip: true
                visible: Layout.preferredHeight > 0.5
                property bool expanded: false
                Behavior on Layout.preferredHeight { Anim { kind: "spatial" } }

                Flickable {
                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: scheduler.implicitHeight
                    interactive: contentHeight > height
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true
                    ReminderScheduler {
                        id: scheduler
                        width: parent.width
                        useFixedDate: true
                        fixedDate: page.selectedDate
                    }
                }
            }

            // Reminders List
            ListView {
                id: reminderList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 4
                model: page.sortedTodoList

                SmartWheel { flick: reminderList; controller: page.controller }

                add: Transition { NumberAnimation { properties: "opacity"; from: 0; to: 1; duration: Root.Theme.normalDuration } }
                remove: Transition { NumberAnimation { properties: "opacity"; to: 0; duration: Root.Theme.fastDuration } }
                displaced: Transition { NumberAnimation { property: "y"; duration: Root.Theme.normalDuration; easing.type: Root.Theme.standardEasing } }

                delegate: RowLayout {
                    id: rowRoot
                    required property var modelData
                    width: ListView.view.width
                    spacing: 8

                    Item {
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 24

                        Rectangle {
                            anchors.centerIn: parent
                            width: 18; height: 18; radius: 5
                            color: rowRoot.modelData.done ? Root.Theme.accent : "transparent"
                            border.width: 1.5
                            border.color: rowRoot.modelData.done ? Root.Theme.accent : Root.Theme.muted
                            Behavior on color { ColorAnimation { duration: Root.Theme.microDuration } }

                            Text {
                                anchors.centerIn: parent
                                visible: rowRoot.modelData.done
                                text: "󰄬"
                                font.family: Root.Theme.iconFontFamily
                                font.pixelSize: 14
                                color: Root.Theme.surface
                            }
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: Services.TodoService.toggle(rowRoot.modelData.id) }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            font.family: Root.Theme.fontFamily
                            Layout.fillWidth: true
                            text: rowRoot.modelData.text
                            font.pixelSize: Root.Theme.fontSizeSm
                            color: rowRoot.modelData.done ? Root.Theme.muted : Root.Theme.text
                            font.strikeout: rowRoot.modelData.done
                            elide: Text.ElideRight
                        }
                        Text {
                            font.family: Root.Theme.fontFamily
                            visible: !!rowRoot.modelData.dueAt
                            text: {
                                if (!rowRoot.modelData.dueAt) return ""
                                var str = Qt.formatDateTime(new Date(rowRoot.modelData.dueAt), "ddd, MMM d • h:mm AP")
                                if (rowRoot.modelData.repeat && rowRoot.modelData.repeat.length > 0)
                                    str += " ↻ " + Services.TodoService.repeatLabel(rowRoot.modelData.repeat)
                                return str
                            }
                            font.pixelSize: 11
                            color: (!rowRoot.modelData.done && rowRoot.modelData.dueAt && rowRoot.modelData.dueAt < Date.now()) ? Root.Theme.bad : Root.Theme.muted
                        }
                    }

                    // Remove/Delete (X) Button
                    Item {
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 24
                        Text {
                            anchors.centerIn: parent
                            text: "󰅖"
                            font.family: Root.Theme.iconFontFamily
                            font.pixelSize: 15
                            color: removeHover.hovered ? Root.Theme.bad : Root.Theme.muted
                            Behavior on color { ColorAnimation { duration: Root.Theme.microDuration } }
                            HoverHandler { id: removeHover }
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: Services.TodoService.remove(rowRoot.modelData.id) }
                    }
                }

                Text {
                    font.family: Root.Theme.fontFamily
                    anchors.centerIn: parent
                    visible: page.sortedTodoList.length === 0
                    text: "Nothing on your list"
                    font.pixelSize: Root.Theme.fontSizeSm
                    color: Root.Theme.muted
                }
            }
        }
    }

    function submitTodo() {
        var text = newTodoField.text.trim()
        if (text === "") return
        if (dueRowContainer.expanded) {
            Services.TodoService.add(text, { dueAt: scheduler.effectiveAt, repeat: scheduler.repeatDays,
                                             hour: scheduler.hour24, minute: scheduler.minute })
        } else {
            Services.TodoService.add(text, 0)
        }
        newTodoField.text = ""
        dueRowContainer.expanded = false
        scheduler.reset()
    }
}
