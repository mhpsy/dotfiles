import QtQuick
import Quickshell.Io
import ".."

// Exit / power pill — hover opens the ExitCard power menu. Right-click is a
// quick hyprlock shortcut; left-click has no action (everything is in the
// popup). wlogout is no longer used.
Rectangle {
    id: root
    readonly property bool active: PopupState.exitOpen

    radius:  Theme.radius
    color:   active ? Theme.primary : Theme.surfaceContainerHigh
    implicitWidth:  icon.implicitWidth + 2 * Theme.pad
    implicitHeight: Theme.pillHeight
    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutQuad } }

    Text {
        id: icon
        anchors.centerIn: parent
        text:           "\uf011"   // fa-power-off
        font.family:    Theme.glyphFont
        font.styleName: Theme.glyphStyle
        font.pixelSize: Theme.textSize
        color:          root.active ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
    }

    Process { id: hyprlockProc; command: ["bash", "-c", "hyprlock &"] }

    MouseArea {
        anchors.fill:    parent
        hoverEnabled:    true
        cursorShape:     Qt.PointingHandCursor
        acceptedButtons: Qt.RightButton           // left-click: no action
        onEntered:       PopupState.openExit()
        onExited:        PopupState.closeExit()
        onClicked:       hyprlockProc.running = true   // right-click → lock
    }

    function reportAnchor() { PopupState.exitAnchorX = mapToItem(null, width / 2, 0).x }
    onXChanged:            reportAnchor()
    onWidthChanged:        reportAnchor()
    Component.onCompleted: reportAnchor()
}
