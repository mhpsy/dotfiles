import QtQuick
import Quickshell.Services.UPower
import ".."

// Battery pill — sources from UPower.displayDevice, the synthetic aggregate
// device UPower exposes. On desktops with no main battery the device exists
// but isPresent stays false; we hide the whole pill in that case so it doesn't
// leave a placeholder gap in the bar.
//
// UPowerDevice.percentage is 0..1 (not 0..100), so scale it. State enum is UPowerDeviceState.
Rectangle {
    id: root
    readonly property var  dev:      UPower.displayDevice
    readonly property bool present:  dev && dev.isPresent
    readonly property int  percent:  present ? Math.round(dev.percentage * 100) : 0
    readonly property bool charging: present
                                     && (dev.state === UPowerDeviceState.Charging
                                         || dev.state === UPowerDeviceState.FullyCharged)
    readonly property bool low:      present && !charging && percent < 20

    visible: present
    color:   Theme.surfaceContainerHigh
    radius:  Theme.radius
    implicitWidth:  visible ? (row.implicitWidth + 2 * Theme.pad) : 0
    implicitHeight: Theme.pillHeight

    readonly property string icon:
        !present    ? ""
      : charging    ? "\uf0e7"   // bolt
      : percent < 20 ? "\uf244"  // battery-empty
      : percent < 40 ? "\uf243"  // battery-quarter
      : percent < 60 ? "\uf242"  // battery-half
      : percent < 80 ? "\uf241"  // battery-three-quarters
                     : "\uf240"  // battery-full

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text:           root.icon
            font.family:    Theme.glyphFont
            font.styleName: Theme.glyphStyle
            font.pixelSize: Theme.glyphSize
            color:          root.low ? Theme.error : Theme.fgSurfaceVariant
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text:           root.percent + "%"
            font.family:    Theme.uiFont
            font.pixelSize: Theme.textSize
            color:          root.low ? Theme.error : Theme.fgSurface
        }
    }
}
