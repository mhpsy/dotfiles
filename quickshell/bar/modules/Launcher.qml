import QtQuick
import ".."

// App-launcher pill — hover opens the LauncherCard popup (grid of curated
// favourite apps). Skeleton mirrors modules/Wallpaper.qml. Left-click is a
// no-op (popup is hover-driven); launching happens from the grid tiles.
Rectangle {
    id: root
    readonly property bool active: PopupState.launcherOpen

    radius:  Theme.radius
    color:   active ? Theme.primary : Theme.surfaceContainerHigh
    implicitWidth:  icon.implicitWidth + 2 * Theme.pad
    implicitHeight: Theme.pillHeight
    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutQuad } }

    Text {
        id: icon
        anchors.centerIn: parent
        text:           "\uf009"   // fa-th-large
        font.family:    Theme.glyphFont
        font.styleName: Theme.glyphStyle
        font.pixelSize: Theme.textSize
        color:          root.active ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        onEntered:    PopupState.openLauncher()
        onExited:     PopupState.closeLauncher()
    }

    function reportAnchor() { PopupState.launcherAnchorX = mapToItem(null, width / 2, 0).x }
    onXChanged:            reportAnchor()
    onWidthChanged:        reportAnchor()
    Component.onCompleted: reportAnchor()
}
