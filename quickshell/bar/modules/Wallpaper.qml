import QtQuick
import Quickshell.Io
import ".."

// Wallpaper pill — hover opens the WallpaperCard popup (thumbnail grid
// + random + GUI buttons). Right-click is a quick "switch to a random
// wallpaper" shortcut. Left-click is a no-op (popup is hover-driven).
Rectangle {
    id: root
    readonly property bool active: PopupState.wallpaperOpen

    radius:  Theme.radius
    color:   active ? Theme.primary : Theme.surfaceContainerHigh
    implicitWidth:  icon.implicitWidth + 2 * Theme.pad
    implicitHeight: Theme.pillHeight
    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutQuad } }

    Text {
        id: icon
        anchors.centerIn: parent
        text:           ""   // fa-image
        font.family:    Theme.glyphFont
        font.styleName: Theme.glyphStyle
        font.pixelSize: Theme.textSize
        color:          root.active ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        acceptedButtons: Qt.RightButton   // left-click: no action
        onEntered:       PopupState.openWallpaper()
        onExited:        PopupState.closeWallpaper()
        onClicked:       WallpaperData.randomWallpaper()
    }

    function reportAnchor() { PopupState.wallpaperAnchorX = mapToItem(null, width / 2, 0).x }
    onXChanged:            reportAnchor()
    onWidthChanged:        reportAnchor()
    Component.onCompleted: reportAnchor()
}
