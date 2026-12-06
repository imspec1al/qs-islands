import QtQuick
import Quickshell
import Quickshell.Io
import "../" as Root

// Circular audio visualizer: 64 bars radiating from `radius`, driven by
// `cava` (raw ASCII frames from scripts/cava-raw.conf).
//
// Performance notes:
//  - cava only runs while `active` (playing + page visible); it's stopped
//    otherwise, and the render loop sleeps once the bars have settled.
//  - frames update bar *geometry directly* from one FrameAnimation callback
//    (no per-bar property bindings re-evaluating 60 times a second).
//  - bars are plain Rectangles on the scene graph, rotated by their parent.
Item {
    id: root

    property bool active: false
    property real radius: 80            // where bars start
    property real maxBar: 40            // tallest a bar can grow
    property real barWidth: 4
    property color colorA: Root.Theme.accent
    property color colorB: Root.Theme.accent2

    // 0..1, smoothed bass-weighted loudness; handy for pulsing things.
    property real level: 0

    readonly property int bins: 32      // cava bars; mirrored left/right -> 64 drawn
    readonly property int count: bins * 2

    implicitWidth: (radius + maxBar) * 2 + 8
    implicitHeight: implicitWidth

    property var _target: []
    property var _cur: []
    property bool _settling: false

    Component.onCompleted: {
        var t = [], c = []
        for (var i = 0; i < bins; i++) { t.push(0); c.push(0) }
        _target = t; _cur = c
    }

    Process {
        id: cava
        running: root.active
        command: ["cava", "-p", Quickshell.shellPath("scripts/cava-raw.conf")]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function (line) {
                var p = line.split(";")
                var t = root._target
                for (var i = 0; i < root.bins; i++) t[i] = Math.max(0, Math.min(1, (parseInt(p[i]) || 0) / 100))
            }
        }
        onRunningChanged: if (!running) {
            var t = root._target
            for (var i = 0; i < root.bins; i++) t[i] = 0
        }
    }

    FrameAnimation {
        id: loop
        running: root.visible && (root.active || root._settling)
        onTriggered: {
            var t = root._target, c = root._cur
            var energy = 0, bass = 0
            for (var i = 0; i < root.bins; i++) {
                // quick attack, slower release: feels punchy but not jittery
                var d = t[i] - c[i]
                c[i] += d * (d > 0 ? 0.72 : 0.20)
                energy += c[i]
                if (i < 5) bass += c[i]
            }
            root._settling = energy > 0.02
            root.level += (bass / 5 - root.level) * 0.3

            var n = root.count
            for (var j = 0; j < n; j++) {
                var bin = j < root.bins ? j : n - 1 - j
                var it = rep.itemAt(j)
                if (!it) continue
                var v = c[bin]
                // soft-knee: loud peaks are compressed so bars stay inside the ring's visual budget
                it.h = 3 + Math.pow(v, 1.1) * root.maxBar
                it.v = v
            }
        }
    }

    // The whole ring swells with the bass, so beats are felt even when
    // individual bars are small. (One scale on a container: no per-bar cost.)
    Item {
        anchors.fill: parent
        scale: 1 + root.level * 0.09
        transformOrigin: Item.Center

    Repeater {
        id: rep
        model: root.count
        delegate: Item {
            id: bar
            required property int index
            property real h: 4
            property real v: 0
            readonly property int bin: index < root.bins ? index : root.count - 1 - index

            // pivot at the ring centre, bar drawn upward then rotated
            x: root.width / 2 - root.barWidth / 2
            y: root.height / 2
            width: root.barWidth
            height: 0
            rotation: 180 + index * 360 / root.count     // bass at the bottom
            transformOrigin: Item.Top

            Rectangle {
                width: root.barWidth
                height: bar.h
                y: -(root.radius + bar.h)
                radius: width / 2
                color: Qt.tint(root.colorA, Qt.alpha(root.colorB, bar.bin / (root.bins - 1)))
                opacity: 0.4 + 0.6 * bar.v
            }
        }
    }
    }
}
