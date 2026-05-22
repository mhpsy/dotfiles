pragma Singleton
import QtQuick
import QtWebSockets
import Quickshell

// SPlayer integration via its WebSocket API (ws://localhost:25885). Mirrors
// SPlayer's now-playing state — song info, cover, interpolated position, and
// lyrics (lrcData line lyrics + yrcData word-by-word KTV lyrics). Replaces the
// old MPRIS/lrclib media stack.
//
// SPlayer unit quirk: `song-info` reports duration/currentTime in SECONDS;
// the `progress-change` / `song-change` broadcasts use MILLISECONDS. We
// normalise everything to ms internally.
Singleton {
    id: root

    readonly property bool connected: ws.status === WebSocket.Open
    property bool   playing:    false
    property string songName:   ""
    property string artists:    ""
    property string album:      ""
    property string cover:      ""
    property real   durationMs: 0
    property var    lrcData:    []
    property var    yrcData:    []

    readonly property bool hasPlayer: connected && songName !== ""
    readonly property var  lines:     yrcData.length > 0 ? yrcData : lrcData
    readonly property bool isKtv:     yrcData.length > 0

    // --- interpolated position (ms) ---
    property real _baseMs:   0
    property real _baseTime: 0
    property int  _tick:     0
    readonly property real positionMs: {
        root._tick                                  // dependency
        let p = root._baseMs
        if (root.playing) p += Date.now() - root._baseTime
        if (p < 0) p = 0
        return (root.durationMs > 0) ? Math.min(p, root.durationMs) : p
    }
    function _syncPos(ms) { root._baseMs = ms; root._baseTime = Date.now() }

    Timer {
        interval: 33
        running:  root.playing && root.connected
        repeat:   true
        onTriggered: root._tick++
    }

    // index of the last lyric line whose startTime <= ms; -1 if none
    function lineIndexAt(ms) {
        const ls = root.lines
        let lo = -1
        for (let i = 0; i < ls.length; i++) {
            if (ls[i] && ls[i].startTime <= ms) lo = i
            else break
        }
        return lo
    }

    function _send(obj) {
        if (ws.status === WebSocket.Open) ws.sendTextMessage(JSON.stringify(obj))
    }
    function toggle()   { root._send({ type: "control", data: { command: "toggle" } }) }
    function next()     { root._send({ type: "control", data: { command: "next"   } }) }
    function previous() { root._send({ type: "control", data: { command: "prev"   } }) }

    // SPlayer's `name`/`artists`/`album` may be rich objects/arrays; the
    // `*Name` fields are plain strings. Coerce defensively to a string so the
    // string properties never receive a QJSValue object.
    function _str(v) {
        if (typeof v === "string") return v
        if (Array.isArray(v))
            return v.map((x) => (x && x.name) ? x.name : ("" + x)).join(" / ")
        if (v && typeof v === "object") return v.name || ""
        return (v !== undefined && v !== null) ? ("" + v) : ""
    }

    // song-info: duration/currentTime are in SECONDS
    function _applySongInfo(d) {
        root.songName = root._str(d.playName)   || root._str(d.name)
        root.artists  = root._str(d.artistName) || root._str(d.artists)
        root.album    = root._str(d.albumName)  || root._str(d.album)
        root.cover    = root._str(d.cover)
        if (typeof d.duration === "number")    root.durationMs = d.duration * 1000
        if (Array.isArray(d.lrcData))          root.lrcData = d.lrcData
        if (Array.isArray(d.yrcData))          root.yrcData = d.yrcData
        if (typeof d.currentTime === "number") root._syncPos(d.currentTime * 1000)
        if (d.playStatus)                      root.playing = d.playStatus === "play"
    }

    function _onMessage(msg) {
        if (msg === "PONG") return
        let m
        try { m = JSON.parse(msg) } catch (e) { return }
        if (!m || !m.type) return
        const d = m.data || {}
        switch (m.type) {
        case "welcome":         root._send({ type: "get-song-info" }); break
        case "song-info":       root._applySongInfo(d); break
        case "song-change":     root._send({ type: "get-song-info" }); break
        case "progress-change":
            if (typeof d.currentTime === "number") root._syncPos(d.currentTime)
            if (typeof d.duration === "number" && d.duration > 0) root.durationMs = d.duration
            break
        case "status-change":   root.playing = !!d.status; break
        case "lyric-change":
            if (Array.isArray(d.lrcData)) root.lrcData = d.lrcData
            if (Array.isArray(d.yrcData)) root.yrcData = d.yrcData
            break
        }
    }

    function _reset() {
        root.playing  = false
        root.songName = ""
    }

    WebSocket {
        id: ws
        url:    "ws://localhost:25885"
        active: true
        onStatusChanged: {
            if (ws.status === WebSocket.Open) {
                root._send({ type: "get-song-info" })
            } else if (ws.status === WebSocket.Closed || ws.status === WebSocket.Error) {
                root._reset()
                reconnect.restart()
            }
        }
        onTextMessageReceived: (msg) => root._onMessage(msg)
    }

    // SPlayer may be closed or its WebSocket disabled — retry every 3s.
    Timer {
        id: reconnect
        interval: 3000
        onTriggered: { ws.active = false; ws.active = true }
    }

    // heartbeat
    Timer {
        interval: 20000
        running:  root.connected
        repeat:   true
        onTriggered: ws.sendTextMessage("PING")
    }
}
