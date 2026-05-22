import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "."

// Media popup — album art + metadata, a clickable progress bar, prev/play-
// pause/next controls, and an auto-scrolling synced-lyrics view.
Item {
    id: card
    implicitWidth: 360
    implicitHeight: col.implicitHeight + 28

    readonly property int lyricIndex: LyricsData.indexAt(MediaData.position)

    function fmtTime(sec) {
        if (!sec || sec < 0 || !isFinite(sec)) return "0:00"
        const s = Math.floor(sec)
        return Math.floor(s / 60) + ":" + ("0" + (s % 60)).slice(-2)
    }

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 11

        // ---- header: album art + metadata ----
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Rectangle {
                Layout.preferredWidth:  64
                Layout.preferredHeight: 64
                radius: 10
                color:  Theme.surfaceContainerHigh
                clip:   true
                Text {
                    anchors.centerIn: parent
                    visible: art.status !== Image.Ready
                    text:           "\uf001"
                    font.family:    Theme.glyphFont
                    font.styleName: Theme.glyphStyle
                    font.pixelSize: 22
                    color:          Theme.fgSurfaceVariant
                }
                Image {
                    id: art
                    anchors.fill: parent
                    source:   MediaData.artUrl
                    visible:  status === Image.Ready
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width:  64
                    sourceSize.height: 64
                    asynchronous: true
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    text:             MediaData.title || "未在播放"
                    color:            Theme.fgSurface
                    font.family:      Theme.uiFont
                    font.pixelSize:   14
                    font.bold:        true
                    wrapMode:         Text.Wrap
                    maximumLineCount: 2
                    elide:            Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    visible:        text !== ""
                    text:           MediaData.artist
                    color:          Theme.fgSurfaceVariant
                    font.family:    Theme.uiFont
                    font.pixelSize: 11
                    elide:          Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    visible:        text !== ""
                    text:           MediaData.album
                    color:          Theme.outline
                    font.family:    Theme.uiFont
                    font.pixelSize: 10
                    elide:          Text.ElideRight
                }
            }
        }

        // ---- progress bar ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            Rectangle {
                id: track
                Layout.fillWidth: true
                implicitHeight: 6
                radius: 3
                color:  Theme.surfaceContainerHigh
                Rectangle {
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width:  parent.width * (MediaData.length > 0
                              ? Math.min(1, MediaData.position / MediaData.length) : 0)
                    radius: 3
                    color:  Theme.primary
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape:  Qt.PointingHandCursor
                    onClicked: (e) => {
                        if (MediaData.length > 0)
                            MediaData.seek(e.x / width * MediaData.length)
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text:        card.fmtTime(MediaData.position)
                    color:       Theme.fgSurfaceVariant
                    font.family: Theme.monoFont
                    font.pixelSize: 9
                }
                Item { Layout.fillWidth: true }
                Text {
                    text:        card.fmtTime(MediaData.length)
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
                    { act: "toggle", glyph: "\uf04b" },
                    { act: "next",   glyph: "\uf051" }
                ]
                delegate: Text {
                    id: ctlBtn
                    required property var modelData
                    readonly property bool isToggle: modelData.act === "toggle"
                    text:           isToggle
                                    ? (MediaData.playing ? "\uf04c" : "\uf04b")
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
                            if (ctlBtn.modelData.act === "prev")        MediaData.previous()
                            else if (ctlBtn.modelData.act === "next")   MediaData.next()
                            else                                        MediaData.toggle()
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
                        required property var modelData
                        width:  7
                        height: 36
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width:  parent.width
                            height: Math.max(2, modelData * 34)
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
                visible:        LyricsData.status !== "ok"
                text:           LyricsData.status === "loading" ? "歌词加载中…"
                              : LyricsData.status === "none"    ? "无同步歌词"
                              : LyricsData.status === "error"   ? "未找到歌词"
                              :                                   "暂无歌词"
                color:          Theme.fgSurfaceVariant
                font.family:    Theme.uiFont
                font.pixelSize: 11
                font.italic:    true
            }

            ListView {
                id: lyricView
                anchors.fill: parent
                visible:      LyricsData.status === "ok"
                clip:         true
                interactive:  false
                model:        LyricsData.lines
                spacing:      4
                preferredHighlightBegin: height / 2 - 12
                preferredHighlightEnd:   height / 2 + 12
                highlightRangeMode:      ListView.StrictlyEnforceRange
                currentIndex:            Math.max(0, card.lyricIndex)
                delegate: Text {
                    required property var modelData
                    required property int index
                    width:               lyricView.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode:            Text.Wrap
                    text:                modelData.text || "♪"
                    color:               index === card.lyricIndex ? Theme.primary
                                                                   : Theme.fgSurfaceVariant
                    opacity:             index === card.lyricIndex ? 1.0 : 0.5
                    font.family:         Theme.uiFont
                    font.pixelSize:      index === card.lyricIndex ? 13 : 11
                    font.bold:           index === card.lyricIndex
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                }
            }
        }
    }
}
