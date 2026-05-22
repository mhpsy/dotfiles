import QtQuick
import "."

// Renders one lyric line. When `ktv` is true and the line carries per-word
// timing, paints a karaoke fill (sung portion bright, unsung dim) that tracks
// `posMs`. When `ktv` is false (plain line lyrics), the whole line shows the
// lit colour. `line` is a SPlayer LyricLine: { words:[{startTime,endTime,
// word}], startTime, endTime }.
Item {
    id: ktvLine

    property var    line: null
    property real   posMs: 0
    property bool   ktv: false
    property int    fontPx: 12
    property string fontFamily: Theme.uiFont
    property color  baseColor: Theme.fgSurfaceVariant
    property color  litColor:  Theme.primary
    property bool   bold: false

    readonly property var _words: (line && line.words) ? line.words : []

    implicitWidth:  baseRow.implicitWidth
    implicitHeight: baseRow.implicitHeight

    // pixel x of the karaoke front within the row
    readonly property real _fillX: {
        if (!ktvLine.line) return 0
        if (!ktvLine.ktv)  return baseRow.width        // plain line: fully lit
        const n = ktvLine._words.length
        if (n === 0) return 0
        const p = ktvLine.posMs
        if (p >= ktvLine.line.endTime) return baseRow.width
        let fx = 0
        for (let i = 0; i < n; i++) {
            const it = wordRep.itemAt(i)
            if (!it) break
            const w = ktvLine._words[i]
            if (p >= w.endTime)   { fx = it.x + it.width; continue }
            if (p <  w.startTime) { break }
            const span = w.endTime - w.startTime
            const frac = span > 0 ? (p - w.startTime) / span : 1
            fx = it.x + it.width * Math.max(0, Math.min(1, frac))
            break
        }
        return fx
    }

    Row {
        id: baseRow
        Repeater {
            id: wordRep
            model: ktvLine._words
            delegate: Text {
                required property var modelData
                text:           modelData.word
                color:          ktvLine.baseColor
                font.family:    ktvLine.fontFamily
                font.pixelSize: ktvLine.fontPx
                font.bold:      ktvLine.bold
            }
        }
    }

    Item {
        clip:   true
        height: baseRow.height
        width:  ktvLine._fillX
        Row {
            Repeater {
                model: ktvLine._words
                delegate: Text {
                    required property var modelData
                    text:           modelData.word
                    color:          ktvLine.litColor
                    font.family:    ktvLine.fontFamily
                    font.pixelSize: ktvLine.fontPx
                    font.bold:      ktvLine.bold
                }
            }
        }
    }
}
