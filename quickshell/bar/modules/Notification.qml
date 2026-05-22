import QtQuick
import ".."

// Notification pill — bell icon (bell-slash when DND), notification count
// when > 0. Always visible. Reads from NotificationData (quickshell-native
// notification daemon — swaync replacement).
//
//   * Hover  → NotificationCard popup (same morphing-blob mechanism as
//     every other pill).
//   * Left-click  → no action.
//   * Right-click → toggle DND (forward-prep for a future toast feature).
Rectangle {
    id: root
    readonly property bool active: PopupState.notificationOpen
    readonly property bool dnd:    NotificationData.dnd
    readonly property int  count:  NotificationData.count

    radius:  Theme.radius
    color:   active ? Theme.primary : Theme.surfaceContainerHigh
    implicitWidth:  row.implicitWidth + 2 * Theme.pad
    implicitHeight: Theme.pillHeight
    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutQuad } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text:           root.dnd ? "\uf1f6" : "\uf0f3"   // bell-slash / bell
            font.family:    Theme.glyphFont
            font.styleName: Theme.glyphStyle
            font.pixelSize: Theme.glyphSize
            color:          root.dnd    ? Theme.error
                          : root.active ? Theme.fgPrimaryContainer
                          :               Theme.fgSurfaceVariant
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible:        root.count > 0
            text:           root.count.toString()
            font.family:    Theme.uiFont
            font.pixelSize: Theme.textSize
            color:          root.active ? Theme.fgPrimaryContainer : Theme.fgSurface
        }
    }

    MouseArea {
        anchors.fill:    parent
        hoverEnabled:    true
        cursorShape:     Qt.PointingHandCursor
        acceptedButtons: Qt.RightButton          // left-click: no action
        onEntered:       PopupState.openNotification()
        onExited:        PopupState.closeNotification()
        onClicked:       NotificationData.toggleDnd()
    }

    function reportAnchor() { PopupState.notificationAnchorX = mapToItem(null, width / 2, 0).x }
    onXChanged:            reportAnchor()
    onWidthChanged:        reportAnchor()
    Component.onCompleted: reportAnchor()
}
