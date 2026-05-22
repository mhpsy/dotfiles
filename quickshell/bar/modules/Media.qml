import QtQuick
import ".."

// Bar lyrics ticker — small album cover + the current lyric line (word-by-word
// KTV when SPlayer provides yrcData). No background. Hidden when SPlayer is
// not connected. Hover opens the MediaCard popup; left-click toggles playback.
Rectangle {
    id: root
    readonly property bool active:  PopupState.mediaOpen
    readonly property int  curLine: SPlayerData.lineIndexAt(SPlayerData.positionMs)

    visible: SPlayerData.hasPlayer
    radius:  Theme.radius
    color:   active ? Theme.surfaceContainerHigh : "transparent"
    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutQuad } }
    implicitWidth:  visible ? row.implicitWidth + 2 * Theme.pad : 0
    implicitHeight: Theme.pillHeight

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 7

        // album cover thumbnail
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width:  18
            height: 18
            radius: 5
            color:  Theme.surfaceContainerHigh
            clip:   true
            Image {
                id: coverImg
                anchors.fill: parent
                source:   SPlayerData.cover
                visible:  status === Image.Ready
                fillMode: Image.PreserveAspectCrop
                sourceSize.width:  18
                sourceSize.height: 18
                asynchronous: true
            }
            Text {
                anchors.centerIn: parent
                visible:        coverImg.status !== Image.Ready
                text:           "\uf001"
                font.family:    Theme.glyphFont
                font.styleName: Theme.glyphStyle
                font.pixelSize: 9
                color:          Theme.fgSurfaceVariant
            }
        }

        // current lyric line (KTV) — or a music note during instrumental gaps
        Item {
            anchors.verticalCenter: parent.verticalCenter
            width:  Math.min(ktv.implicitWidth, 360)
            height: row.height
            clip:   true
            KtvLine {
                id: ktv
                anchors.verticalCenter: parent.verticalCenter
                visible:    root.curLine >= 0
                line:       root.curLine >= 0 ? SPlayerData.lines[root.curLine] : null
                posMs:      SPlayerData.positionMs
                ktv:        SPlayerData.isKtv
                fontPx:     Theme.textSize
                baseColor:  Theme.fgSurfaceVariant
                litColor:   root.active ? Theme.fgPrimaryContainer : Theme.fgSurface
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible:        root.curLine < 0
                text:           "♪"
                color:          Theme.fgSurfaceVariant
                font.family:    Theme.uiFont
                font.pixelSize: Theme.textSize
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton
        onEntered: PopupState.openMedia()
        onExited:  PopupState.closeMedia()
        onClicked: SPlayerData.toggle()
    }

    function reportAnchor() { PopupState.mediaAnchorX = mapToItem(null, width / 2, 0).x }
    onXChanged:            reportAnchor()
    onWidthChanged:        reportAnchor()
    Component.onCompleted: reportAnchor()
}
