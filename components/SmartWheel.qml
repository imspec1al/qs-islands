import QtQuick
import "../" as Root

// Smooth, device-aware wheel handling for a Flickable.
//
//   ListView { id: list; ... }
//   SmartWheel { flick: list }                           // smooth scrolling only
//   SmartWheel { flick: list; controller: page.controller }   // + page switching
//   SmartWheel { flick: innerList; fallback: outerFlick }     // nested lists
//
// Scrolling:
//   mouse wheel  - each notch animates the view toward a target (no stepping)
//   touchpad     - follows the fingers 1:1, momentum is left to the touchpad
//
// Page switching (only when a `controller` is given): the content always
// scrolls first, in whichever direction it still can. Only a scroll that
// pushes *against* an edge it is already at switches pages. So arriving at
// the top of a list while scrolling down scrolls that list; scrolling up
// there switches back.
//   mouse wheel  - every notch at the edge switches (tiny debounce only)
//   touchpad     - one page per gesture, needs a little deliberate travel,
//                  so momentum can't fling you past the page you wanted
//
// The overlay re-parents itself onto the Flickable (not its content item),
// so it covers the visible viewport and doesn't scroll away with the content.
Item {
    id: root
    property Flickable flick: null
    property Flickable fallback: null
    property var controller: null

    parent: flick ? flick : null
    anchors.fill: parent
    z: 1000

    // touchpad tuning
    property real edgeTravel: 70          // px of push at an edge before a page switch
    property int gestureGapMs: 220        // quiet time that ends a touchpad gesture
    property int touchSwitchGapMs: 450    // min time between touchpad page switches
    // mouse tuning
    property int mouseDebounceMs: 60
    property real mouseStep: 1.0          // scroll distance multiplier per notch

    property double _lastEvent: 0
    property double _lastSwitch: 0
    property real _edgeAccum: 0
    property bool _gestureSwitched: false

    function _minY(f) { return f.originY - f.topMargin }
    function _maxY(f) { return Math.max(_minY(f), f.originY + f.contentHeight - f.height + f.bottomMargin) }
    function _curY(f) { return (anim.running && anim.target === f) ? anim.to : f.contentY }
    function _canScroll(f, dir) {
        if (!f) return false
        var y = _curY(f)
        return dir > 0 ? y < _maxY(f) - 0.5 : y > _minY(f) + 0.5
    }
    function _scroll(f, dy, touch) {
        var lo = _minY(f), hi = _maxY(f)
        if (touch) {
            anim.stop()
            f.contentY = Math.max(lo, Math.min(hi, f.contentY - dy))
        } else {
            var next = Math.max(lo, Math.min(hi, _curY(f) - dy * mouseStep))
            if (anim.target !== f) anim.stop()
            anim.target = f
            anim.from = f.contentY
            anim.to = next
            anim.restart()
        }
    }

    function _switchPage(dir) {
        if (!controller) return
        if (dir > 0) controller.next(); else controller.prev()
    }

    function handle(e) {
        // Mouse wheels report whole 120-unit notches; touchpads report small
        // continuous deltas (usually with pixelDelta as well).
        // pixelDelta can be non-zero for plain mouse wheels on Wayland, so it
        // can't be used to tell devices apart: a wheel is whole 120-unit steps.
        var ad = e.angleDelta.y
        // Touchpads (and their momentum) carry a scroll phase; a mouse wheel
        // doesn't. Without phase info fall back to "whole 120 notches".
        var phase = e.phase
        var momentum = phase === Qt.ScrollMomentum
        var touch = phase !== Qt.NoScrollPhase || !(ad !== 0 && Math.abs(ad) % 120 === 0)
        var dy = touch ? (e.pixelDelta.y !== 0 ? e.pixelDelta.y : ad / 6) : ad   // + = fingers/wheel up
        if (dy === 0) return
        var dir = dy > 0 ? -1 : 1                               // +1 = scrolling down
        var now = Date.now()
        var idle = now - _lastEvent
        _lastEvent = now
        if (touch && controller && controller.touchBlocked(now)) return
        if (touch && idle > gestureGapMs) { _edgeAccum = 0; _gestureSwitched = false }

        if (_canScroll(flick, dir)) { _scroll(flick, dy, touch); return }
        if (_canScroll(fallback, dir)) { _scroll(fallback, dy, touch); return }
        if (!controller) return

        if (touch) {
            if (_gestureSwitched || momentum) return
            if ((_edgeAccum > 0) !== (dir > 0)) _edgeAccum = 0
            _edgeAccum += Math.abs(dy) * dir
            if (Math.abs(_edgeAccum) < edgeTravel) return
            if (now - _lastSwitch < touchSwitchGapMs) return
            _gestureSwitched = true
            _edgeAccum = 0
        } else {
            if (now - _lastSwitch < mouseDebounceMs) return
        }
        _lastSwitch = now
        _switchPage(dir)
    }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function (event) { root.handle(event) }
    }

    NumberAnimation {
        id: anim
        property: "contentY"
        duration: 190
        easing.type: Easing.OutCubic
    }
}
