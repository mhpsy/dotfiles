import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "."

// Media popup (SPlayer) — big album art + metadata, a non-interactive
// progress bar, prev/play-pause/next controls, the cava spectrum, and an
// auto-scrolling lyrics view with word-by-word KTV highlight on the current
// line. SPlayer's WebSocket has no seek command, so the progress bar is
// display-only.
Item {
    id: card
    implicitWidth: 360
    implicitHeight: col.implicitHeight + 28

    readonly property int curLine: SPlayerData.lineIndexAt(SPlayerData.positionMs)

    function fmtTime(ms) {
        if (!ms || ms < 0 || !isFinite(ms)) return "0:00"
        const s = Math.floor(ms / 1000)
        return Math.floor(s / 60) + ":" + ("0" + (s % 60)).slice(-2)
    }
    function lineText(ln) {
        if (!ln || !ln.words) return ""
        let t = ""
        for (let i = 0; i < ln.words.length; i++) t += ln.words[i].word
        return t
    }

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 11

        // ---- header: album art + metadata ----
        RowLayout {
            Layout.fillWidth: true
            spacing: 13
            Rectangle {
                Layout.preferredWidth:  78
                Layout.preferredHeight: 78
                radius: 11
                color:  Theme.surfaceContainerHigh
                clip:   true
                Text {
                    anchors.centerIn: parent
                    visible:        bigArt.status !== Image.Ready
                    text:           "\uf001"
                    font.family:    Theme.glyphFont
                    font.styleName: Theme.glyphStyle
                    font.pixelSize: 26
                    color:          Theme.fgSurfaceVariant
                }
                Image {
                    id: bigArt
                    anchors.fill: parent
                    source:   SPlayerData.cover
                    visible:  status === Image.Ready
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width:  78
                    sourceSize.height: 78
                    asynchronous: true
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 3
                Text {
                    Layout.fillWidth: true
                    text:             SPlayerData.songName || "未连接 SPlayer"
                    color:            Theme.fgSurface
                    font.family:      Theme.uiFont
                    font.pixelSize:   15
                    font.bold:        true
                    wrapMode:         Text.Wrap
                    maximumLineCount: 2
                    elide:            Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    visible:        text !== ""
                    text:           SPlayerData.artists
                    color:          Theme.fgSurfaceVariant
                    font.family:    Theme.uiFont
                    font.pixelSize: 11
                    elide:          Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    visible:        text !== ""
                    text:           SPlayerData.album
                    color:          Theme.outline
                    font.family:    Theme.uiFont
                    font.pixelSize: 10
                    elide:          Text.ElideRight
                }
            }
        }

        // ---- progress (display-only) ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 4
                radius: 2
                color:  Theme.surfaceContainerHigh
                Rectangle {
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width:  parent.width * (SPlayerData.durationMs > 0
                              ? Math.min(1, SPlayerData.positionMs / SPlayerData.durationMs) : 0)
                    radius: 2
                    color:  Theme.primary
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text:        card.fmtTime(SPlayerData.positionMs)
                    color:       Theme.fgSurfaceVariant
                    font.family: Theme.monoFont
                    font.pixelSize: 9
                }
                Item { Layout.fillWidth: true }
                Text {
                    text:        card.fmtTime(SPlayerData.durationMs)
                    color:       Theme.fgSurfaceVariant
                    font.family: Theme.monoFont
                    font.pixelSize: 9
                }
            }
        }

        // ---- controls ----
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 26
            Repeater {
                model: [
                    { act: "prev",   glyph: "\uf048" },
                    { act: "toggle", glyph: "" },
                    { act: "next",   glyph: "\uf051" }
                ]
                delegate: Text {
                    id: ctlBtn
                    required property var modelData
                    readonly property bool isToggle: modelData.act === "toggle"
                    text:           isToggle
                                    ? (SPlayerData.playing ? "\uf04c" : "\uf04b")
                                    : modelData.glyph
                    font.family:    Theme.glyphFont
                    font.styleName: Theme.glyphStyle
                    font.pixelSize: isToggle ? 20 : 15
                    color:          ctlMA.containsMouse ? Theme.primary : Theme.fgSurface
                    MouseArea {
                        id: ctlMA
                        anchors.fill:    parent
                        anchors.margins: -6
                        hoverEnabled:    true
                        cursorShape:     Qt.PointingHandCursor
                        onClicked: {
                            if (ctlBtn.modelData.act === "prev")      SPlayerData.previous()
                            else if (ctlBtn.modelData.act === "next") SPlayerData.next()
                            else                                      SPlayerData.toggle()
                        }
                    }
                }
            }
        }

        // ---- spectrum ----
        Item {
            Layout.fillWidth: true
            implicitHeight: 36
            Row {
                anchors.centerIn: parent
                spacing: 3
                Repeater {
                    model: SpectrumData.bars
                    delegate: Item {
                        required property real v
                        width:  7
                        height: 36
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width:  parent.width
                            height: Math.max(2, v * 34)
                            radius: 2
                            color:  Theme.primary
                            Behavior on height { NumberAnimation { duration: 80 } }
                        }
                    }
                }
            }
        }

        // ---- lyrics ----
        Item {
            Layout.fillWidth: true
            implicitHeight: 150

            Text {
                anchors.centerIn: parent
                visible:        SPlayerData.lines.length === 0
                text:           SPlayerData.hasPlayer ? "暂无歌词" : "未连接 SPlayer"
                color:          Theme.fgSurfaceVariant
                font.family:    Theme.uiFont
                font.pixelSize: 11
                font.italic:    true
            }

            ListView {
                id: lyricView
                anchors.fill: parent
                visible:      SPlayerData.lines.length > 0
                clip:         true
                interactive:  false
                model:        SPlayerData.lines
                spacing:      5
                preferredHighlightBegin: height / 2 - 14
                preferredHighlightEnd:   height / 2 + 14
                highlightRangeMode:      ListView.StrictlyEnforceRange
                currentIndex:            Math.max(0, card.curLine)
                delegate: Item {
                    id: lyricRow
                    required property var modelData
                    required property int index
                    readonly property bool isCur: index === card.curLine
                    width:  lyricView.width
                    implicitHeight: Math.max(plain.implicitHeight, ktvLine.implicitHeight)
                    height: implicitHeight

                    Text {
                        id: plain
                        anchors.centerIn: parent
                        visible:             !lyricRow.isCur
                        width:               lyricView.width
                        horizontalAlignment: Text.AlignHCenter
                        text:                card.lineText(lyricRow.modelData)
                        color:               Theme.fgSurfaceVariant
                        opacity:             0.5
                        font.family:         Theme.uiFont
                        font.pixelSize:      11
                        elide:               Text.ElideRight
                    }
                    KtvLine {
                        id: ktvLine
                        anchors.centerIn: parent
                        visible:    lyricRow.isCur
                        line:       lyricRow.modelData
                        posMs:      SPlayerData.positionMs
                        ktv:        SPlayerData.isKtv
                        fontPx:     13
                        bold:       true
                        baseColor:  Theme.fgSurfaceVariant
                        litColor:   Theme.primary
                    }
                }
            }
        }
    }
}
