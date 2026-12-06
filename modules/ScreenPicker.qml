pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../" as Root
import "../Services" as Services
import "../components"

Scope {
    id: rootScope

    Connections {
        target: Services.RecorderService
        function onWantRegion() { rootScope.openPicker(false, false, true); }
    }

    component Picker: MouseArea {
        id: root

        required property LazyLoader loader
        required property ShellScreen screen
        readonly property var recorder: Services.RecorderService

        property bool onClient
        property real clientBorder: 1
        property real clientRounding: 0
        property real realBorderWidth: onClient ? clientBorder : 2
        property real realRounding: onClient ? clientRounding : 0

        property real ssx
        property real ssy
        property real sx: 0
        property real sy: 0
        property real ex: screen.width
        property real ey: screen.height

        property real rsx: Math.min(sx, ex)
        property real rsy: Math.min(sy, ey)
        property real sw: Math.abs(sx - ex)
        property real sh: Math.abs(sy - ey)

        property list<var> clients: {
            const mon = Hyprland.monitorFor(screen);
            if (!mon || !mon.lastIpcObject)
                return [];

            const special = mon.lastIpcObject.specialWorkspace;
            const wsId = (special && special.name) ? special.id : mon.activeWorkspace?.id;
            if (wsId === undefined)
                return [];

            return Hyprland.toplevels.values.filter(c => c && c.lastIpcObject && c.lastIpcObject.workspace && c.lastIpcObject.workspace.id === wsId).sort((a, b) => {
                const ac = a.lastIpcObject;
                const bc = b.lastIpcObject;
                return (bc.pinned - ac.pinned) || ((bc.fullscreen !== 0) - (ac.fullscreen !== 0)) || (bc.floating - ac.floating);
            });
        }

        function checkClientRects(x: real, y: real): void {
            for (const client of clients) {
                if (!client || !client.lastIpcObject || !client.lastIpcObject.at || !client.lastIpcObject.size)
                    continue;

                const ipc = client.lastIpcObject;
                const cx = ipc.at[0] - screen.x;
                const cy = ipc.at[1] - screen.y;
                const cw = ipc.size[0];
                const ch = ipc.size[1];
                if (cx <= x && cy <= y && cx + cw >= x && cy + ch >= y) {
                    onClient = true;
                    sx = cx;
                    sy = cy;
                    ex = cx + cw;
                    ey = cy + ch;
                    break;
                }
            }
        }

        function finish(path: string): void {
            if (root.loader.clipboardOnly) {
                Quickshell.execDetached(["sh", "-c", `wl-copy --type image/png < "${path}" && rm -f "${path}"`]);
                Quickshell.execDetached(["notify-send", "-a", "screenshot-tool", "-i", path, "Screenshot taken", "Screenshot copied to clipboard"]);
            } else {
                const cmd = `mkdir -p "$HOME/Pictures/Screenshots"; tensaku -f "${path}" && rm -f "${path}"`;
                Quickshell.execDetached(["sh", "-c", cmd]);
            }
            closeAnim.start();
        }

        property rect picked: Qt.rect(0, 0, 0, 0)

        function save(wholeScreen: bool): void {
            picked = Qt.rect(Math.ceil(rsx), Math.ceil(rsy), Math.max(1, Math.floor(sw)), Math.max(1, Math.floor(sh)));

            if (root.loader.recording) {
                const d = screen.devicePixelRatio;
                startRec.region = wholeScreen ? "" : `${Math.round(picked.width * d)}x${Math.round(picked.height * d)}+${Math.round((picked.x + screen.x) * d)}+${Math.round((picked.y + screen.y) * d)}`;
                startRec.output = screen.name;
                root.loader.recording = false;
                closeAnim.start();
                startRec.start();
                return;
            }

            if (root.loader.freeze) {
                grab();
            } else {
                overlay.visible = border.visible = false;
                copyLoader.visible = false;
                preCapture.start();
            }
        }

        Timer {
            id: startRec
            property string region: ""
            property string output: ""
            interval: 450
            onTriggered: root.recorder.begin(region, output)
        }

        Timer {
            id: preCapture
            interval: 90
            onTriggered: copyLoader.active = true
        }

        // safety net: never leave an invisible fullscreen window if capture stalls
        Timer {
            id: revealFallback
            interval: 600
            onTriggered: if (!closeAnim.running) root.opacity = 1
        }

        property bool grabbing: false
        function grab(): void {
            grabbing = true;
        }

        Loader {
            id: cropLoader
            active: root.grabbing && copyLoader.item && copyLoader.item.hasContent
            x: -root.width - 4096
            y: -root.height - 4096
            sourceComponent: ShaderEffectSource {
                sourceItem: copyLoader.item
                sourceRect: root.picked
                width: root.picked.width
                height: root.picked.height
                live: true
                textureSize: Qt.size(root.picked.width * root.screen.devicePixelRatio, root.picked.height * root.screen.devicePixelRatio)
            }
            onLoaded: grabTimer.start()
        }

        Timer {
            id: grabTimer
            interval: 80
            onTriggered: {
                const tmp = `/tmp/picker-${Quickshell.processId}-${Date.now()}.png`;
                const dpr = root.screen.devicePixelRatio;
                const size = Qt.size(Math.round(root.picked.width * dpr), Math.round(root.picked.height * dpr));
                cropLoader.item.grabToImage(result => {
                    root.grabbing = false;
                    if (result && result.saveToFile(tmp)) {
                        root.finish(tmp);
                    } else {
                        root.recorder.notify("Screenshot failed", "Could not capture the selected area", "dialog-error");
                        closeAnim.start();
                    }
                }, size);
            }
        }

        property bool pointerSeen: false
        property real px: -1
        property real py: -1
        onClientsChanged: {
            if (pressed) return;
            if (pointerSeen) checkClientRects(mouseX, mouseY);
            else if (px >= 0) checkClientRects(px, py);
        }

        anchors.fill: parent
        opacity: 0
        hoverEnabled: true
        cursorShape: Qt.CrossCursor

        Component.onCompleted: {
            Hyprland.refreshToplevels();
            Hyprland.refreshMonitors();
            optProc.running = true;

            if (loader.freeze)
                clients = clients;

            if (!loader.freeze) opacity = 1;
            else revealFallback.start();

            const c = clients[0];
            if (c && c.lastIpcObject && c.lastIpcObject.at && c.lastIpcObject.size) {
                const cx = c.lastIpcObject.at[0] - screen.x;
                const cy = c.lastIpcObject.at[1] - screen.y;
                onClient = true;
                sx = cx;
                sy = cy;
                ex = cx + c.lastIpcObject.size[0];
                ey = cy + c.lastIpcObject.size[1];
            } else {
                sx = screen.width / 2 - 100;
                sy = screen.height / 2 - 100;
                ex = screen.width / 2 + 100;
                ey = screen.height / 2 + 100;
            }
        }

        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onPressed: event => {
            ssx = event.x;
            ssy = event.y;
        }

        onReleased: event => {
            if (closeAnim.running || root.grabbing || preCapture.running)
                return;
            if (event.button === Qt.RightButton) {
                onClient = false;
                sx = 0; sy = 0; ex = screen.width; ey = screen.height;
                save(true);
                return;
            }
            save(false);
        }

        onPositionChanged: event => {
            const x = event.x;
            const y = event.y;
            pointerSeen = true;

            if (pressed && pressedButtons === Qt.LeftButton) {
                onClient = false;
                sx = ssx;
                sy = ssy;
                ex = x;
                ey = y;
            } else {
                checkClientRects(x, y);
            }
        }

        focus: true
        Keys.onEscapePressed: {
            root.loader.recording = false;
            closeAnim.start();
        }

        SequentialAnimation {
            id: closeAnim

            PropertyAction {
                target: root.loader
                property: "closing"
                value: true
            }
            ParallelAnimation {
                PickAnim {
                    target: root
                    property: "opacity"
                    to: 0
                    large: true
                }
                PickAnim {
                    target: root
                    properties: "rsx,rsy"
                    to: 0
                }
                PickAnim {
                    target: root
                    property: "sw"
                    to: root.screen.width
                }
                PickAnim {
                    target: root
                    property: "sh"
                    to: root.screen.height
                }
            }
            PropertyAction {
                target: root.loader
                property: "activeAsync"
                value: false
            }
        }

        Process {
            id: optProc
            command: ["sh", "-c", "hyprctl getoption general:border_size -j; hyprctl getoption decoration:rounding -j"]
            stdout: StdioCollector {
                onStreamFinished: {
                    const m = text.match(/"int":\s*(-?\d+)/g) || [];
                    if (m.length >= 2) {
                        root.clientBorder = parseInt(m[0].replace(/\D/g, "")) || 1;
                        root.clientRounding = parseInt(m[1].replace(/\D/g, "")) || 0;
                    }
                }
            }
        }

        Process {
            running: true
            command: ["hyprctl", "cursorpos", "-j"]
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        const pos = JSON.parse(text);
                        root.px = pos.x - root.screen.x;
                        root.py = pos.y - root.screen.y;
                        if (!root.pointerSeen) root.checkClientRects(root.px, root.py);
                    } catch (e) {}
                }
            }
        }

        Loader {
            id: copyLoader
            anchors.fill: parent
            active: root.loader.freeze

            sourceComponent: ScreencopyView {
                captureSource: root.screen
                onHasContentChanged: {
                    if (!hasContent) return;
                    if (root.loader.freeze) root.opacity = 1;
                    else root.grab();
                }
            }
        }

        Rectangle {
            id: overlay
            anchors.fill: parent
            color: Root.Theme.accentContainer
            opacity: 0.3

            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: selectionWrapper
                maskInverted: true
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }
        }

        Item {
            id: selectionWrapper
            anchors.fill: parent
            layer.enabled: true
            visible: false

            Rectangle {
                id: selectionRect
                radius: root.realRounding
                x: root.rsx
                y: root.rsy
                implicitWidth: root.sw
                implicitHeight: root.sh
            }
        }

        Rectangle {
            id: border
            color: "transparent"
            radius: root.realRounding > 0 ? root.realRounding + root.realBorderWidth : 0
            border.width: root.realBorderWidth
            border.color: Root.Theme.accent

            x: selectionRect.x - root.realBorderWidth
            y: selectionRect.y - root.realBorderWidth
            implicitWidth: selectionRect.implicitWidth + root.realBorderWidth * 2
            implicitHeight: selectionRect.implicitHeight + root.realBorderWidth * 2

            Behavior on border.color {
                ColorAnimation { duration: 400; easing.type: Easing.OutCubic }
            }
        }

        Rectangle {
            id: bar
            visible: root.loader.recording
            z: 10
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height - height - 56 + (1 - root.opacity) * 24
            width: barRow.implicitWidth + 24
            height: 64
            radius: 32
            color: Root.Theme.surface
            border.width: 1
            border.color: Root.Theme.pillBorder

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.AllButtons
                cursorShape: Qt.ArrowCursor
                onPressed: event => event.accepted = true
                onReleased: event => event.accepted = true
            }

            Row {
                id: barRow
                anchors.centerIn: parent
                spacing: 8

                Rectangle {
                    width: 44; height: 44; radius: 22
                    color: "transparent"
                    anchors.verticalCenter: parent.verticalCenter
                    StateLayer {
                        onClicked: {
                            root.loader.recording = false;
                            closeAnim.start();
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "󰅖"
                        font.family: Root.Theme.iconFontFamily
                        font.pixelSize: 18
                        color: Root.Theme.subtext
                    }
                }

                Rectangle { width: 1; height: 32; color: Root.Theme.border; anchors.verticalCenter: parent.verticalCenter }

                Repeater {
                    model: [
                        { key: "sound", icon: "󰕾", label: "System sound" },
                        { key: "mic", icon: "󰍬", label: "Microphone" }
                    ]
                    delegate: Rectangle {
                        id: tog
                        required property var modelData
                        readonly property bool on: modelData.key === "sound" ? root.recorder.sound : root.recorder.mic
                        width: 150; height: 44; radius: 22
                        anchors.verticalCenter: parent.verticalCenter
                        color: on ? Root.Theme.accentContainer : "transparent"
                        border.width: 1
                        border.color: on ? Qt.alpha(Root.Theme.accent, 0.5) : Root.Theme.border
                        Behavior on color { ColorAnimation { duration: 200 } }
                        Behavior on border.color { ColorAnimation { duration: 200 } }
                        StateLayer {
                            onClicked: {
                                if (tog.modelData.key === "sound") root.recorder.sound = !root.recorder.sound;
                                else root.recorder.mic = !root.recorder.mic;
                            }
                        }
                        Row {
                            anchors.centerIn: parent
                            spacing: 8
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: tog.on ? tog.modelData.icon : (tog.modelData.key === "sound" ? "󰝟" : "󰍭")
                                font.family: Root.Theme.iconFontFamily
                                font.pixelSize: 18
                                color: tog.on ? Root.Theme.accent : Root.Theme.subtext
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: tog.modelData.label
                                font.family: Root.Theme.fontFamily
                                font.pixelSize: 14
                                color: tog.on ? Root.Theme.text : Root.Theme.subtext
                            }
                        }
                    }
                }

                Rectangle { width: 1; height: 32; color: Root.Theme.border; anchors.verticalCenter: parent.verticalCenter }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: 4
                    rightPadding: 8
                    text: "Drag an area  ·  click a window  ·  right-click for the whole screen"
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: 12
                    color: Root.Theme.muted
                }
            }
        }

        Behavior on opacity { enabled: !root.loader.freeze; PickAnim { large: true } }
        Behavior on rsx { enabled: !root.pressed; PickAnim {} }
        Behavior on rsy { enabled: !root.pressed; PickAnim {} }
        Behavior on sw { enabled: !root.pressed; PickAnim {} }
        Behavior on sh { enabled: !root.pressed; PickAnim {} }
    }

    LazyLoader {
        id: loaderRoot

        property bool freeze
        property bool closing
        property bool clipboardOnly
        property bool recording

        Variants {
            model: Quickshell.screens

            PanelWindow {
                id: win

                required property ShellScreen modelData

                screen: modelData
                color: "transparent"
                WlrLayershell.namespace: "area-picker"
                WlrLayershell.exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: loaderRoot.closing ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
                mask: loaderRoot.closing ? empty : null

                anchors.top: true
                anchors.bottom: true
                anchors.left: true
                anchors.right: true

                Region { id: empty }

                Picker {
                    loader: loaderRoot
                    screen: win.modelData
                }
            }
        }
    }

    function openPicker(freeze: bool, clip: bool, record: bool): void {
        loaderRoot.freeze = freeze;
        loaderRoot.closing = false;
        loaderRoot.clipboardOnly = clip;
        loaderRoot.recording = record;

        loaderRoot.activeAsync = true;
    }

    IpcHandler {
        function open(): void { rootScope.openPicker(false, false, false); }
        function openFreeze(): void { rootScope.openPicker(true, false, false); }
        function openClip(): void { rootScope.openPicker(false, true, false); }
        function openFreezeClip(): void { rootScope.openPicker(true, true, false); }
        function openRecord(): void { rootScope.openPicker(false, false, true); }
        function openRecordSound(): void { Services.RecorderService.sound = true; rootScope.openPicker(false, false, true); }
        target: "picker"
    }
}
