import QtQuick
import QtQuick.Layouts
import ".."

// Now-playing pill — music glyph + track title. Hidden when no MPRIS player.
// Hover opens the MediaCard popup; left-click toggles play/pause.
Rectangle {
    id: root
    readonly property bool active: PopupState.mediaOpen

    visible: MediaData.hasPlayer
    radius:  Theme.radius
    color:   active ? Theme.primary : Theme.surfaceContainerHigh
    implicitWidth:  visible ? row.implicitWidth + 2 * Theme.pad : 0
    implicitHeight: Theme.pillHeight
    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutQuad } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text:           "\uf001"
            font.family:    Theme.glyphFont
            font.styleName: Theme.glyphStyle
            font.pixelSize: Theme.glyphSize
            opacity:        MediaData.playing ? 1.0 : 0.55
            color:          root.active ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text:           MediaData.title
            color:          root.active ? Theme.fgPrimaryContainer : Theme.fgSurface
            font.family:    Theme.uiFont
            font.pixelSize: Theme.textSize
            elide:          Text.ElideRight
            width:          Math.min(implicitWidth, 220)
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton
        onEntered: PopupState.openMedia()
        onExited:  PopupState.closeMedia()
        onClicked: MediaData.toggle()
    }

    function reportAnchor() { PopupState.mediaAnchorX = mapToItem(null, width / 2, 0).x }
    onXChanged:            reportAnchor()
    onWidthChanged:        reportAnchor()
    Component.onCompleted: reportAnchor()
}
