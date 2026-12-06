pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: theme

    // ---- palette ----
    // Defaults below are the original purple look. When the wallpaper script
    // has run, scripts/island-theme.py writes colors.json and every colour
    // here is replaced by the matching entry and *crossfades* to it (see the
    // Behaviors at the bottom), so changing wallpaper recolours the shell
    // live. Missing keys / missing file just keep the defaults.
    property var pal: ({})
    function pick(key, fallback) { return pal[key] !== undefined ? pal[key] : fallback }

    property color base: pick("base", "#15151f")
    property color surface: pick("surface", "#0e0e16")                  // pills, hub, panels
    property color surfaceRaised: pick("surfaceRaised", "#1a1a26")      // cards / rows resting on a surface
    property color surfaceHigh: pick("surfaceHigh", "#252536")          // pressed / hovered cards
    // ARGB (alpha first). The old value was "#33334533", which Qt reads as
    // alpha=33 r=33 g=45 b=33, i.e. a green tint on every hover.
    readonly property color overlay: "#1affffff"
    property color track: pick("track", "#2b2b3d")                      // slider / switch troughs
    readonly property color stateHover: "#14ffffff"
    readonly property color statePress: "#2effffff"

    property color text: pick("text", "#e4e1f0")
    property color subtext: pick("subtext", "#9a97ad")
    property color muted: pick("muted", "#6f6c82")

    property color accent: pick("accent", "#b3a1ff")
    // More distinct hues pulled from the wallpaper, used to tell things apart
    // (each status icon, workspace states, gauges...) instead of one colour.
    property color accent2: pick("accent2", "#7cc4f5")
    property color accent3: pick("accent3", "#f0a8d8")
    property color accent4: pick("accent4", "#f2c48d")
    property color pillBorder: pick("pillBorder", "#2f2f45")        // resting pill outline (tinted by the accent)
    property color secondary: pick("secondary", "#c9bff0")
    property color tertiary: pick("tertiary", "#f0a8d8")
    property color accentDim: pick("accentDim", "#6f63a8")
    property color accentContainer: pick("accentContainer", "#2c2650")
    property color textOnAccent: pick("textOnAccent", "#1a1330")
    property color good: pick("good", "#8fdba0")
    property color warn: pick("warn", "#f2c48d")
    property color bad: pick("bad", "#f28fa3")

    property color border: pick("border", "#2b2b3c")
    property color borderLit: pick("borderLit", "#363650")              // pills' top highlight
    readonly property color shadow: "#00000066"

    // Live palette file written by the wallpaper script.
    property FileView _paletteFile: FileView {
        path: Quickshell.env("HOME") + "/.local/state/quickshell/island/colors.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { theme.pal = JSON.parse(text()) } catch (e) {}
        }
    }

    // The theme script replaces colors.json atomically (temp file + rename),
    // which drops a plain file watch after the first change - so also watch
    // the directory and reload whenever the file lands.
    property Timer _reloadSoon: Timer { interval: 60; onTriggered: theme._paletteFile.reload() }
    property Timer _rewatch: Timer { interval: 2000; onTriggered: theme._dirWatch.running = true }
    property Process _dirWatch: Process {
        running: true
        command: ["inotifywait", "-m", "-q", "-e", "close_write,moved_to,create", "--format", "%f",
                  Quickshell.env("HOME") + "/.local/state/quickshell/island"]
        stdout: SplitParser {
            onRead: function (line) { if (line === "colors.json") theme._reloadSoon.restart() }
        }
        onExited: theme._rewatch.restart()
    }

    // Smooth crossfade whenever the palette changes.
    Behavior on base { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on surface { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on surfaceRaised { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on surfaceHigh { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on track { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on text { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on subtext { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on muted { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on accent2 { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on accent3 { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on accent4 { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on pillBorder { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on accent { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on secondary { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on tertiary { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on accentDim { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on accentContainer { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on textOnAccent { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on good { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on warn { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on bad { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on border { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on borderLit { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }

    readonly property int barHeight: 34
    readonly property int barMargin: 8
    readonly property int cornerRadius: 22
    readonly property int compactRadius: 17
    readonly property int innerRadius: 12               // rows / buttons inside a panel
    readonly property int smallRadius: 9
    readonly property int borderWidth: 1

    readonly property int spacingXs: 4
    readonly property int spacingSm: 8
    readonly property int spacingMd: 14
    readonly property int spacingLg: 22

    readonly property string fontFamily: "Rubik"
    // Big numerals / headings: a clean, minimal face at light weights
    // (instead of a heavy bold display style).
    readonly property string displayFamily: "Adwaita Sans"
    readonly property string iconFontFamily: "Symbols Nerd Font"
    // Bumped up a couple points across the board - the previous sizes read
    // as noticeably too small in the bar/panels/hub at normal viewing
    // distance/scale.
    readonly property int fontSizeXs: 12
    readonly property int fontSizeSm: 14
    readonly property int fontSizeMd: 16
    readonly property int fontSizeLg: 19

    readonly property int expandDuration: 380
    readonly property int contractDuration: 340
    readonly property int contentDelay: 45
    readonly property int contentDuration: 280
    readonly property var expandEasing: Easing.OutCubic
    readonly property var contractEasing: Easing.OutCubic

    readonly property int eventTimeoutShort: 2600
    readonly property int eventTimeoutLong: 4200

    // ---- shared micro-interaction constants ----
    // Used anywhere a small UI element (icon, popover, toggle, slider,
    // hover-state, list item) needs to animate. Keeping these centralized
    // means every fade/scale/color/size change across the shell moves at
    // the same "feel" instead of a patchwork of ad-hoc durations.
    readonly property int microDuration: 140
    readonly property int fastDuration: 190
    readonly property int normalDuration: 260
    readonly property int slowDuration: 380
    // Spatial motion is deliberately slower and springier than fades. This
    // mirrors the reference shell's "surface glides into place" feel.
    readonly property int pageMotionDuration: 420

    readonly property var microEasing: Easing.OutCubic
    readonly property var emphasizedEasing: Easing.OutBack
    readonly property var standardEasing: Easing.InOutQuad
    readonly property var pageMotionEasing: Easing.OutBack

    // ---- spring-ish curves (Material "expressive" spatial/effects set) ----
    // Used through components/Anim.qml. Spatial curves overshoot a little so
    // panels settle into place instead of just stopping; effects curves
    // never overshoot (they drive opacity/colour).
    readonly property var curveSpatial: [0.25, 1.02, 0.30, 1.00, 1, 1]
    readonly property var curveSpatialFast: [0.30, 1.10, 0.30, 1.00, 1, 1]
    readonly property var curveSpatialSlow: [0.20, 1.00, 0.24, 1.00, 1, 1]
    readonly property var curveEffects: [0.34, 0.80, 0.34, 1.00, 1, 1]
    readonly property var curveEmphasized: [0.05, 0.70, 0.10, 1.00, 1, 1]
    readonly property int spatialDuration: 540
    readonly property int spatialFastDuration: 400
    readonly property int spatialSlowDuration: 720
    readonly property int effectsDuration: 280
}

