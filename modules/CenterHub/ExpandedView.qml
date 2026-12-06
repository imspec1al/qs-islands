import QtQuick
import QtQuick.Layouts
import "../../" as Root
import "../../components"
import "pages"

FocusScope {
    id: root

    property PageController controller

    signal closeRequested()

    readonly property Item currentPage: {
        switch (controller.current) {
        case "dashboard": return dashboardPage
        case "notifications": return notificationsPage
        case "media": return mediaPage
        case "system": return systemPage
        case "wallpaper": return wallpaperPage
        case "calendar": return calendarPage
        case "search": return searchPage
        default: return dashboardPage
        }
    }

    readonly property bool pageAllowsNarrow: currentPage ? (currentPage.allowNarrow === true) : false
    readonly property int pagePreferredWidth: currentPage ? (currentPage.preferredWidth || 340) : 340
    readonly property int pagePreferredHeight: currentPage ? (currentPage.preferredHeight || 200) : 200

    function focusActivePage() {
        if (currentPage && currentPage.focusInput)
            currentPage.focusInput()
        else
            root.forceActiveFocus()
    }

    onVisibleChanged: if (visible) focusActivePage()

    // Re-focus whenever the *page* changes too, not just when the hub
    // first opens - previously navigating to the search page (by scroll,
    // arrow keys, or the dot indicator) after the hub was already open
    // left focus wherever it was, so you still had to click into the
    // search box before typing worked.
    Connections {
        target: controller
        function onCurrentChanged() { if (root.visible) root.focusActivePage() }
    }

    Keys.onLeftPressed: {  controller.prev() }
    Keys.onRightPressed: { controller.next() }
    Keys.onEscapePressed: { root.closeRequested() }

    // Page flips are instant for the page you leave (no fading ghost of it)
    // and a quick slide-in for the page you arrive at.
    readonly property var pageItems: ({
        dashboard: dashboardPage, notifications: notificationsPage, media: mediaPage,
        system: systemPage, wallpaper: wallpaperPage, calendar: calendarPage, search: searchPage
    })
    NumberAnimation { id: enterAnim; property: "appear"; from: 0; to: 1; duration: 190; easing.type: Easing.OutCubic }
    function syncPages() {
        enterAnim.stop()
        var cur = controller.current
        for (var k in pageItems) if (k !== cur) pageItems[k].appear = 0
        var page = pageItems[cur]
        if (!page) return
        if (!root.visible) { page.appear = 1; return }
        enterAnim.target = page
        enterAnim.restart()
    }
    Connections {
        target: controller
        function onCurrentChanged() { root.syncPages() }
    }

    // Wheel page switching for pages with nothing of their own to scroll (the
    // scrollable ones carry a SmartWheel that decides between scrolling and
    // switching). A mouse wheel switches on every notch; a touchpad needs a
    // deliberate push and gives one page per gesture, so momentum can't
    // fling past the page you wanted.
    property double _wLast: 0
    property double _wSwitch: 0
    property real _wAccum: 0
    property bool _wDone: false

    WheelHandler {
        target: root
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function (event) {
            var ad = event.angleDelta.y
            var phase = event.phase
            var touch = phase !== Qt.NoScrollPhase || !(ad !== 0 && Math.abs(ad) % 120 === 0)
            var dy = touch ? (event.pixelDelta.y !== 0 ? event.pixelDelta.y : ad / 6) : ad
            if (dy === 0) return
            var dir = dy > 0 ? -1 : 1
            var now = Date.now()
            if (touch && controller.touchBlocked(now)) return
            if (touch && now - root._wLast > 220) { root._wAccum = 0; root._wDone = false }
            root._wLast = now

            if (touch) {
                if (root._wDone || phase === Qt.ScrollMomentum) return
                if ((root._wAccum > 0) !== (dir > 0)) root._wAccum = 0
                root._wAccum += Math.abs(dy) * dir
                if (Math.abs(root._wAccum) < 70) return
                if (now - root._wSwitch < 450) return
                root._wDone = true
                root._wAccum = 0
            } else if (now - root._wSwitch < 60) {
                return
            }
            root._wSwitch = now
            if (dir > 0) controller.next(); else controller.prev()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            DashboardPage {
                id: dashboardPage
                anchors.fill: parent
                property real appear: 1
                opacity: appear
                visible: appear > 0
                transform: Translate { x: (1 - dashboardPage.appear) * root.controller.direction * 28 }
            }

            NotificationsPage {
                id: notificationsPage
                anchors.fill: parent
                controller: root.controller
                property real appear: 0
                opacity: appear
                visible: appear > 0
                transform: Translate { x: (1 - notificationsPage.appear) * root.controller.direction * 28 }
            }

            MediaPage {
                id: mediaPage
                anchors.fill: parent
                property real appear: 0
                opacity: appear
                visible: appear > 0
                transform: Translate { x: (1 - mediaPage.appear) * root.controller.direction * 28 }
            }

            SystemPage {
                id: systemPage
                anchors.fill: parent
                property real appear: 0
                opacity: appear
                visible: appear > 0
                transform: Translate { x: (1 - systemPage.appear) * root.controller.direction * 28 }
            }

            WallpaperPage {
                id: wallpaperPage
                anchors.fill: parent
                controller: root.controller
                property real appear: 0
                opacity: appear
                visible: appear > 0
                transform: Translate { x: (1 - wallpaperPage.appear) * root.controller.direction * 28 }
            }

            CalendarPage {
                id: calendarPage
                anchors.fill: parent
                controller: root.controller
                property real appear: 0
                opacity: appear
                visible: appear > 0
                transform: Translate { x: (1 - calendarPage.appear) * root.controller.direction * 28 }
            }

            SearchPage {
                id: searchPage
                anchors.fill: parent
                controller: root.controller
                focusScope: root
                onRequestClose: root.closeRequested()
                property real appear: 0
                opacity: appear
                visible: appear > 0
                transform: Translate { x: (1 - searchPage.appear) * root.controller.direction * 28 }
            }
        }

        // Browser-style tab strip: just icons. Dashboard sits at the left,
        // the app launcher at the right; the active tab is a raised pill that
        // slides between them.
        Item {
            id: tabStrip
            Layout.alignment: Qt.AlignHCenter
            Layout.bottomMargin: 8
            readonly property int tabW: 42
            readonly property int tabH: 30
            readonly property int gap: 4
            implicitWidth: controller.pages.length * tabW + (controller.pages.length - 1) * gap
            implicitHeight: tabH

            Rectangle {
                id: activeTab
                width: tabStrip.tabW; height: tabStrip.tabH
                radius: Root.Theme.innerRadius
                color: Root.Theme.accentContainer
                border.width: 1
                border.color: Qt.alpha(Root.Theme.accent, 0.35)
                x: Math.max(0, controller.indexOf(controller.current)) * (tabStrip.tabW + tabStrip.gap)
                Behavior on x { Anim { kind: "spatialFast" } }
            }

            Row {
                spacing: tabStrip.gap
                Repeater {
                    model: controller.pages
                    delegate: Item {
                        required property string modelData
                        readonly property bool on: modelData === controller.current
                        width: tabStrip.tabW; height: tabStrip.tabH

                        Rectangle {
                            anchors.fill: parent
                            radius: Root.Theme.innerRadius
                            color: Root.Theme.text
                            opacity: tabMouse.containsMouse && !parent.on ? 0.07 : 0
                            Behavior on opacity { Anim { kind: "effects"; duration: 140 } }
                        }
                        Text {
                            anchors.centerIn: parent
                            text: controller.icons[modelData]
                            font.family: Root.Theme.iconFontFamily
                            font.pixelSize: 17
                            color: parent.on ? Root.Theme.accent : (tabMouse.containsMouse ? Root.Theme.text : Root.Theme.muted)
                            Behavior on color { CAnim {} }
                        }
                        MouseArea {
                            id: tabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: controller.goTo(modelData)
                        }
                    }
                }
            }
        }
    }
}
