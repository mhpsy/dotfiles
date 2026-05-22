pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "."

// Synced lyrics for the current MediaData track, fetched from lrclib.net via
// curl. Parses LRC into timestamped lines; consumers map a playback position
// to a line index via indexAt().
Singleton {
    id: root

    property var    lines:  []     // [{ t: seconds, text: string }, ...] sorted by t
    property string status: ""     // "" | "loading" | "ok" | "none" | "error"

    Timer {
        id: debounce
        interval: 800
        onTriggered: root._fetch()
    }

    Connections {
        target: MediaData
        function onTitleChanged()  { root._schedule() }
        function onArtistChanged() { root._schedule() }
    }

    function _schedule() {
        if (!MediaData.hasPlayer || MediaData.title === "") {
            root.lines = []; root.status = ""; debounce.stop(); return
        }
        root.status = "loading"
        debounce.restart()
    }

    // single-quote a shell argument safely
    function _q(s) { return "'" + ("" + s).replace(/'/g, "'\\''") + "'" }

    function _fetch() {
        if (!MediaData.hasPlayer || MediaData.title === "") return
        const dur = MediaData.length > 0 ? Math.round(MediaData.length) : 0
        let cmd = "curl -sG --max-time 8 https://lrclib.net/api/get"
            + " --data-urlencode " + root._q("track_name=" + MediaData.title)
            + " --data-urlencode " + root._q("artist_name=" + MediaData.artist)
        if (dur > 0) cmd += " --data-urlencode " + root._q("duration=" + dur)
        fetchProc.running = false
        fetchProc.command = ["bash", "-c", cmd]
        fetchProc.running = true
    }

    Process {
        id: fetchProc
        stdout: StdioCollector {
            id: out
            waitForEnd: true
            onStreamFinished: root._parse(out.text)
        }
    }

    function _parse(text) {
        let synced = ""
        try {
            const j = JSON.parse(text)
            if (j && j.statusCode && j.statusCode >= 400) {
                root.lines = []; root.status = "error"; return
            }
            synced = (j && j.syncedLyrics) ? j.syncedLyrics : ""
        } catch (e) {
            root.lines = []; root.status = "error"; return
        }
        if (synced === "") { root.lines = []; root.status = "none"; return }

        const parsed = []
        const rx = /\[(\d+):(\d+(?:\.\d+)?)\]/g
        for (const raw of synced.split("\n")) {
            const stamps = []
            let m
            rx.lastIndex = 0
            while ((m = rx.exec(raw)) !== null)
                stamps.push(parseInt(m[1]) * 60 + parseFloat(m[2]))
            if (stamps.length === 0) continue
            const txt = raw.replace(rx, "").trim()
            for (const t of stamps) parsed.push({ t: t, text: txt })
        }
        parsed.sort((a, b) => a.t - b.t)
        root.lines  = parsed
        root.status = parsed.length > 0 ? "ok" : "none"
    }

    // index of the last line whose timestamp <= pos; -1 if none
    function indexAt(pos) {
        const ls = root.lines
        let lo = -1
        for (let i = 0; i < ls.length; i++) {
            if (ls[i].t <= pos) lo = i
            else break
        }
        return lo
    }
}
