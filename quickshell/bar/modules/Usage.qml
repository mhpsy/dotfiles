import QtQuick
import QtQuick.Layouts
import ".."

// AI usage pill — robot glyph + today's cost + today's token total.
// Always visible. Hover opens the UsageCard popup; no click action.
Rectangle {
    id: root
    readonly property bool active: PopupState.usageOpen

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
            text:           "\uf544"
            font.family:    Theme.glyphFont
            font.styleName: Theme.glyphStyle
            font.pixelSize: Theme.glyphSize
            color:          root.active ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text:           "$" + UsageData.todayCost.toFixed(2)
                            + " · " + UsageData.abbrev(UsageData.todayTokens)
            color:          root.active ? Theme.fgPrimaryContainer : Theme.fgSurface
            font.family:    Theme.uiFont
            font.pixelSize: Theme.textSize
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        acceptedButtons: Qt.NoButton
        onEntered: PopupState.openUsage()
        onExited:  PopupState.closeUsage()
    }

    function reportAnchor() { PopupState.usageAnchorX = mapToItem(null, width / 2, 0).x }
    onXChanged:            reportAnchor()
    onWidthChanged:        reportAnchor()
    Component.onCompleted: reportAnchor()
}
