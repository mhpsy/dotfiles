pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// Active MPRIS player wrapper. Picks the most relevant player (a playing one,
// else the first available) and exposes a stable interface. `position` is
// interpolated locally so the seek bar and lyric sync stay smooth even when
// the player reports position changes rarely.
Singleton {
    id: root

    readonly property var player: {
        const ps = Mpris.players ? Mpris.players.values : []
        if (!ps || ps.length === 0) return null
        for (let i = 0; i < ps.length; i++)
            if (ps[i].playbackState === MprisPlaybackState.Playing) return ps[i]
        return ps[0]
    }

    readonly property bool   hasPlayer: player !== null
    readonly property bool   playing:   player ? player.playbackState === MprisPlaybackState.Playing : false
    readonly property string title:     player ? (player.trackTitle  || "") : ""
    readonly property string artist:    player ? (player.trackArtist || "") : ""
    readonly property string album:     player ? (player.trackAlbum  || "") : ""
    readonly property string artUrl:    player ? (player.trackArtUrl || "") : ""
    readonly property real   length:    player ? player.length : 0

    // --- interpolated position ---
    property real _basePos:   0    // player.position captured at last sync
    property real _baseTime:  0    // Date.now() ms at last sync
    property int  _tick:      0    // bumped by the timer so `position` re-evaluates
    property int  _driftCount: 0

    readonly property real position: {
        root._tick                                   // dependency
        if (!root.player) return 0
        let p = root._basePos
        if (root.playing) p += (Date.now() - root._baseTime) / 1000
        const len = root.length > 0 ? root.length : p
        return Math.max(0, Math.min(p, len))
    }

    function _resync() {
        root._basePos  = root.player ? root.player.position : 0
        root._baseTime = Date.now()
    }

    onPlayerChanged: root._resync()

    Connections {
        target: root.player
        ignoreUnknownSignals: true
        function onPlaybackStateChanged() { root._resync() }
        function onTrackTitleChanged()    { root._resync() }
        function onPositionChanged()      { root._resync() }
    }

    Timer {
        interval: 250
        running:  root.playing
        repeat:   true
        onTriggered: {
            root._tick++
            if (++root._driftCount >= 16) { root._driftCount = 0; root._resync() }
        }
    }

    function next()     { if (root.player && root.player.canGoNext)     root.player.next() }
    function previous() { if (root.player && root.player.canGoPrevious) root.player.previous() }
    function toggle()   { if (root.player && root.player.canControl)    root.player.togglePlaying() }
    function seek(sec) {
        if (!root.player) return
        root.player.position = Math.max(0, Math.min(sec, root.length))
        root._resync()
    }
}
