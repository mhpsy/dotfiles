import QtQuick
import Quickshell.Io
import ".."

// Network pill — reads from NetworkData singleton. Visible whenever a
// wifi NIC exists OR a connection is up (so a wireless-only laptop
// shows the pill at boot before any SSID is selected). Left click is a
// no-op (popup is hover-driven); right click opens nm-connection-editor
// as the enterprise / 802.1X escape hatch.
Rectangle {
    id: root
    readonly property bool active: PopupState.networkOpen

    visible: NetworkData.hasWifi || NetworkData.connected
    radius:  Theme.radius
    color:   active ? Theme.primary : Theme.surfaceContainerHigh
    implicitWidth:  visible ? row.implicitWidth + 2 * Theme.pad : 0
    implicitHeight: Theme.pillHeight
    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutQuad } }

    readonly property string iconChar:
          !NetworkData.connected                ? ""   // wifi-slash
        : NetworkData.ifaceType === "ethernet"  ? ""
        : NetworkData.signalPct > 66            ? ""
        : NetworkData.signalPct > 33            ? ""
                                                : ""

    readonly property string label:
        NetworkData.connected
            ? NetworkData.fmtBytes(NetworkData.rxRate)
            : "未连接"

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text:           root.iconChar
            font.family:    Theme.glyphFont
            font.styleName: Theme.glyphStyle
            font.pixelSize: Theme.textSize
            color:          root.active ? Theme.fgPrimaryContainer
                                        : (NetworkData.connected ? Theme.fgSurface : Theme.fgSurfaceVariant)
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text:           root.label
            color:          root.active ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
            font.family:    NetworkData.connected ? Theme.monoFont : Theme.uiFont
            font.pixelSize: Theme.glyphSize
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onEntered: PopupState.openNetwork()
        onExited:  PopupState.closeNetwork()
        onClicked: (e) => {
            if (e.button === Qt.RightButton) {
                editorProc.command = ["bash", "-c", "nm-connection-editor &"]
                editorProc.running = false
                editorProc.running = true
            }
            // Left click: no-op -- popup is already open via hover.
        }
    }
    Process { id: editorProc }

    function reportAnchor() { PopupState.networkAnchorX = mapToItem(null, width / 2, 0).x }
    onXChanged:            reportAnchor()
    onWidthChanged:        reportAnchor()
    Component.onCompleted: reportAnchor()
}
