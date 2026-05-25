import QtQuick
import QtQuick.Layouts
import "."

// Paired devices popup. Each row shows name + battery (if reported) +
// a [断开] (if connected) or [连接] (if paired-offline) button. Header
// has a Material-Y toggle for the bluetooth radio. Pairing new devices
// stays in bluetuith (pill's left-click).
Item {
    id: card
    implicitWidth:  320

    // Card height is derived from the data, not the Repeater
    // (Quickshell/Qt6.11 Repeater-implicit-size defect — see
    // quickshell-qt611-repeater-sizing memory).
    readonly property int rowH: 40
    readonly property int rowSpacing: 6
    readonly property int n: BluetoothData.pairedDevices.length
    // 38 header + 12 gap + list area + 14 bottom padding
    // List area: powered=true && n>0 → n*40 + (n-1)*6
    //            powered=false || n==0 → single 28-height hint line
    readonly property int listH:
        (BluetoothData.powered && n > 0)
            ? (n * rowH + Math.max(0, n - 1) * rowSpacing)
            : 28
    implicitHeight: 38 + 12 + listH + 14

    ColumnLayout {
        id: col
        anchors {
            left:    parent.left
            right:   parent.right
            top:     parent.top
            margins: 14
        }
        spacing: 12

        // ---- header: icon + label + toggle ----
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                text:           ""   // bluetooth-b
                font.family:    Theme.glyphFont
                font.styleName: Theme.glyphStyle
                font.pixelSize: 18
                color:          BluetoothData.powered ? Theme.primary : Theme.fgSurfaceVariant
            }
            Text {
                Layout.fillWidth: true
                text:           "Bluetooth"
                color:          Theme.fgSurface
                font.family:    Theme.uiFont
                font.pixelSize: 14
                font.bold:      true
            }
            // ---- pill toggle (44x24) ----
            Rectangle {
                id: toggle
                Layout.preferredWidth:  44
                Layout.preferredHeight: 24
                radius: 12
                color:  BluetoothData.powered ? Theme.primary : Theme.surfaceContainerHigh
                Behavior on color { ColorAnimation { duration: 180 } }

                Rectangle {
                    id: thumb
                    width:  18
                    height: 18
                    radius: 9
                    color:  BluetoothData.powered ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
                    y: 3
                    x: BluetoothData.powered ? 23 : 3
                    Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 180 } }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    BluetoothData.setPowered(!BluetoothData.powered)
                }
            }
        }

        // ---- list area: rows OR empty-state hint ----
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: card.listH

            // ----- empty-state hint -----
            Text {
                visible:        !BluetoothData.powered || card.n === 0
                anchors.fill:   parent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment:   Text.AlignVCenter
                color:          Theme.fgSurfaceVariant
                font.family:    Theme.uiFont
                font.pixelSize: 12
                text:           !BluetoothData.powered
                                  ? "Bluetooth 已关闭"
                                  : "尚未配对设备 — 点击 pill 打开 bluetuith 进行配对"
                wrapMode:       Text.Wrap
            }

            // ----- paired-device rows -----
            ColumnLayout {
                visible:        BluetoothData.powered && card.n > 0
                anchors.fill:   parent
                spacing:        card.rowSpacing

                Repeater {
                    model: BluetoothData.pairedDevices
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: card.rowH
                        radius: 10
                        color:  Theme.surfaceContainerHigh

                        RowLayout {
                            anchors {
                                fill:        parent
                                leftMargin:  12
                                rightMargin: 12
                            }
                            spacing: 10

                            Text {
                                Layout.fillWidth: true
                                text:           modelData.name
                                color:          modelData.connected ? Theme.fgSurface : Theme.fgSurfaceVariant
                                font.family:    Theme.uiFont
                                font.pixelSize: 12
                                elide:          Text.ElideRight
                            }

                            // Battery cluster — only on connected rows that report it.
                            Item {
                                visible:        modelData.connected && modelData.battery !== null
                                implicitWidth:  batRow.implicitWidth
                                implicitHeight: batRow.implicitHeight
                                RowLayout {
                                    id: batRow
                                    anchors.centerIn: parent
                                    spacing: 4
                                    Text {
                                        text:           ""   // battery-full (FA Solid)
                                        font.family:    Theme.glyphFont
                                        font.styleName: Theme.glyphStyle
                                        font.pixelSize: 11
                                        color:          (modelData.battery !== null && modelData.battery < 20)
                                                          ? Theme.error
                                                          : Theme.fgSurfaceVariant
                                    }
                                    Text {
                                        text:           (modelData.battery ?? "?") + "%"
                                        color:          Theme.fgSurface
                                        font.family:    Theme.monoFont
                                        font.pixelSize: 11
                                    }
                                }
                            }

                            // Action button — disconnect (connected) / connect (paired-offline).
                            Rectangle {
                                id: actBtn
                                readonly property bool isDisc: modelData.connected
                                Layout.preferredWidth:  actTxt.implicitWidth + 18
                                Layout.preferredHeight: 24
                                radius: 8
                                color:  actMA.containsMouse
                                          ? (isDisc ? Theme.error : Theme.primary)
                                          : Theme.surface
                                Text {
                                    id: actTxt
                                    anchors.centerIn: parent
                                    text:           actBtn.isDisc ? "断开" : "连接"
                                    color:          actMA.containsMouse
                                                      ? Theme.surface
                                                      : (actBtn.isDisc ? Theme.error : Theme.primary)
                                    font.family:    Theme.uiFont
                                    font.pixelSize: 11
                                }
                                MouseArea {
                                    id: actMA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape:  Qt.PointingHandCursor
                                    onClicked: {
                                        if (actBtn.isDisc) BluetoothData.disconnect(modelData.mac)
                                        else               BluetoothData.connectDevice(modelData.mac)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
