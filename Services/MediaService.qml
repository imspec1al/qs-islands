pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import "../" as Root

QtObject {
    id: media

    readonly property var players: Mpris.players.values

    // Which player the user picked in the media page (null = automatic:
    // whichever is playing, else the first one).
    property var chosenPlayer: null

    readonly property var autoPlayer: {
        var list = Mpris.players.values
        if (list.length === 0) return null
        for (var i = 0; i < list.length; i++) {
            if (list[i].playbackState === MprisPlaybackState.Playing)
                return list[i]
        }
        return list[0]
    }
    property MprisPlayer activePlayer: {
        var list = Mpris.players.values
        if (chosenPlayer && list.indexOf(chosenPlayer) !== -1) return chosenPlayer
        return autoPlayer
    }

    readonly property bool hasPlayer: activePlayer !== null
    // A player with a loaded track (playing or paused) - e.g. a browser tab
    // that is open but paused. Stopped/idle players don't count.
    readonly property bool hasMedia: !!activePlayer && activePlayer.playbackState !== MprisPlaybackState.Stopped
    readonly property bool isPlaying: hasPlayer && activePlayer.playbackState === MprisPlaybackState.Playing
    readonly property string title: hasPlayer ? (activePlayer.trackTitle || "Unknown track") : ""
    readonly property string artist: hasPlayer ? (activePlayer.trackArtist || "Unknown artist") : ""
    readonly property string album: hasPlayer ? (activePlayer.trackAlbum || "") : ""
    readonly property string artUrl: hasPlayer ? (activePlayer.trackArtUrl || "") : ""
    readonly property string identity: hasPlayer ? (activePlayer.identity || activePlayer.entry || "").toLowerCase() : ""

    // Detect YouTube / Browser playback icon
    readonly property string iconGlyph: glyphFor(identity)
    function glyphFor(id) {
        id = (id || "").toLowerCase()
        if (id.indexOf("youtube") !== -1) return "󰗃"
        if (id.indexOf("chrome") !== -1 || id.indexOf("firefox") !== -1 || id.indexOf("chromium") !== -1 || id.indexOf("brave") !== -1 || id.indexOf("vivaldi") !== -1) return "󰈹"
        if (id.indexOf("spotify") !== -1) return "󰓇"
        if (id.indexOf("mpv") !== -1 || id.indexOf("vlc") !== -1) return "󰕼"
        return "󰝚"
    }

    // ---- transport ----
    readonly property bool canSeek: hasPlayer && activePlayer.canSeek && activePlayer.positionSupported
    readonly property real length: hasPlayer && activePlayer.lengthSupported ? activePlayer.length : 0
    readonly property real position: hasPlayer && activePlayer.positionSupported ? activePlayer.position : 0

    // MPRIS doesn't push position updates; tick it while something plays.
    // (Only consumers that care - the media page - read `position`.)
    // Ref-counted: each page showing a progress bar acquires while visible.
    property int positionConsumers: 0
    readonly property bool trackPosition: positionConsumers > 0
    function acquirePosition() { positionConsumers += 1 }
    function releasePosition() { positionConsumers = Math.max(0, positionConsumers - 1) }
    property Timer _posTimer: Timer {
        interval: 500
        repeat: true
        running: media.trackPosition && media.isPlaying
        onTriggered: if (media.hasPlayer) media.activePlayer.positionChanged()
    }

    function seekTo(seconds) {
        if (canSeek) activePlayer.position = Math.max(0, Math.min(length, seconds))
    }

    readonly property bool shuffleSupported: hasPlayer && activePlayer.shuffleSupported
    readonly property bool shuffle: hasPlayer && activePlayer.shuffle
    function toggleShuffle() { if (shuffleSupported) activePlayer.shuffle = !activePlayer.shuffle }

    // Looping. Players that expose it (Spotify, mpv, VLC...) are driven
    // natively: off -> playlist -> track. Browsers (YouTube etc.) expose no
    // loop control over MPRIS at all, so for those "loop" is emulated: when
    // the track is about to end we jump back to the start.
    readonly property bool loopSupported: hasPlayer && activePlayer.loopSupported
    readonly property bool loopAvailable: loopSupported || canSeek
    property bool softLoop: false
    // 0 = off, 1 = track, 2 = playlist
    readonly property int loopMode: !hasPlayer ? 0
        : (loopSupported
            ? (activePlayer.loopState === MprisLoopState.Track ? 1
               : (activePlayer.loopState === MprisLoopState.Playlist ? 2 : 0))
            : (softLoop ? 1 : 0))
    function cycleLoop() {
        if (loopSupported) {
            activePlayer.loopState = loopMode === 0 ? MprisLoopState.Playlist
                : (loopMode === 2 ? MprisLoopState.Track : MprisLoopState.None)
        } else if (canSeek) {
            softLoop = !softLoop
        }
    }
    onActivePlayerChanged: softLoop = false
    property Timer _softLoopTimer: Timer {
        interval: 400
        repeat: true
        running: media.softLoop && media.isPlaying && !media.loopSupported && media.length > 0
        onTriggered: {
            media.activePlayer.positionChanged()
            if (media.position >= media.length - 0.9) media.seekTo(0)
        }
    }

    readonly property bool volumeSupported: hasPlayer && activePlayer.volumeSupported
    readonly property real playerVolume: volumeSupported ? activePlayer.volume : 0
    function setPlayerVolume(v) { if (volumeSupported) activePlayer.volume = Math.max(0, Math.min(1, v)) }

    function playPause() { if (hasPlayer) activePlayer.togglePlaying() }
    // Previous behaves like a normal player: if more than a few seconds in,
    // (or the player has no previous track) it restarts the current track;
    // otherwise it goes to the previous one.
    function previous() {
        if (!hasPlayer) return
        if (activePlayer.canGoPrevious && (!canSeek || position <= 4)) activePlayer.previous()
        else if (canSeek) seekTo(0)
    }
    // A plain YouTube video has no "next" over MPRIS (CanGoNext is false), so
    // when there is none, Next skips ahead 10 seconds instead of doing nothing.
    function next() {
        if (!hasPlayer) return
        if (activePlayer.canGoNext) activePlayer.next()
        else if (canSeek) seekTo(position + 10)
    }

    function fmt(sec) {
        sec = Math.max(0, Math.floor(sec || 0))
        var m = Math.floor(sec / 60), s = sec % 60
        return m + ":" + String(s).padStart(2, "0")
    }
}
