import QtQuick
import Quickshell.Io
import ".."

// Wallpaper pill — launches waypaper for quick wallpaper switching.
// No popup; click is the whole interaction.
Rectangle {
    id: root
    radius:  Theme.radius
    color:   Theme.surfaceContainerHigh
    implicitWidth:  icon.implicitWidth + 2 * Theme.pad
    implicitHeight: Theme.pillHeight

    Text {
        id: icon
        anchors.centerIn: parent
        text:           ""   // fa-image
        font.family:    Theme.glyphFont
        font.styleName: Theme.glyphStyle
        font.pixelSize: Theme.textSize
        color:          Theme.fgSurfaceVariant
    }

    Process { id: launchProc; command: ["bash", "-c", "waypaper &"] }

    MouseArea {
        anchors.fill: parent
        cursorShape:  Qt.PointingHandCursor
        hoverEnabled: true
        onEntered:    root.color = Theme.primary
        onExited:     root.color = Theme.surfaceContainerHigh
        onClicked:    launchProc.running = true
    }
    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutQuad } }
}
