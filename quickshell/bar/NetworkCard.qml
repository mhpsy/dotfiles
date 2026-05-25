import QtQuick
import QtQuick.Layouts
import "."

// Network popup: existing header + bandwidth, plus a wifi section
// (toggle / rescan / per-SSID rows) with an inline password row that
// expands under any selected unknown-secured network. PopupState.pinned
// is set while the password row is open so hover-out doesn't close popup mid-typing.
Item {
    id: card
    implicitWidth:  360

    // SSID whose password row is currently expanded; "" = none.
    property string expandedSsid: ""
    property string lastError:    ""

    // Pin the popup while the password row is open.
    Binding {
        target:   PopupState
        property: "pinned"
        value:    card.expandedSsid !== ""
    }

    // React to connect result.
    Connections {
        target: NetworkData
        function onWifiConnectStatus(success, msg) {
            if (success) {
                card.expandedSsid = ""
                card.lastError    = ""
            } else {
                card.lastError = msg || "连接失败"
            }
        }
    }

    // Clear expansion if the expanded SSID drops off the list (e.g. rescan
    // removed it). Otherwise the Binding would keep PopupState.pinned=true
    // with no surviving TextInput to dismiss via Esc.
    Connections {
        target: NetworkData
        function onWifiNetworksChanged() {
            if (card.expandedSsid !== "" &&
                !NetworkData.wifiNetworks.some(function (n) { return n.ssid === card.expandedSsid })) {
                card.expandedSsid = ""
                card.lastError    = ""
            }
        }
    }

    // ---- height derived from data ----
    readonly property int n: NetworkData.wifiNetworks.length
    readonly property int wifiSectionH:
        NetworkData.hasWifi
            ? (38 /*toggle row*/ + 12 + Math.max(1, n) * 36
               + (card.expandedSsid !== "" ? 48 /*pwd row*/
                  + (card.lastError !== "" ? 18 : 0) : 0)
               + 14 /*bottom*/)
            : 0
    implicitHeight:
        14 /*top*/
        + 44 /*header*/
        + (NetworkData.connected ? 22 /*ip*/ : 0)
        + (NetworkData.connected ? 22 /*bw*/ : 0)
        + (NetworkData.hasWifi ? 12 + wifiSectionH : 14)

    ColumnLayout {
        id: col
        anchors {
            left:    parent.left
            right:   parent.right
            top:     parent.top
            margins: 14
        }
        spacing: 8

        // ---- header ----
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                text: NetworkData.connected
                          ? (NetworkData.ifaceType === "wifi" ? "" : "")
                          : ""
                font.family:    Theme.glyphFont
                font.styleName: Theme.glyphStyle
                font.pixelSize: 18
                color: NetworkData.connected ? Theme.primary : Theme.fgSurfaceVariant
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text:           NetworkData.connected ? NetworkData.ifname : "未连接"
                    color:          Theme.fgSurface
                    font.family:    Theme.uiFont
                    font.pixelSize: 13
                    font.bold:      true
                }
                Text {
                    visible:        NetworkData.connected
                    text:           NetworkData.ipAddr || "—"
                    color:          Theme.fgSurfaceVariant
                    font.family:    Theme.monoFont
                    font.pixelSize: 11
                }
            }
            Text {
                visible:        NetworkData.ifaceType === "wifi"
                text:           NetworkData.signalPct + "%"
                color:          Theme.fgSurfaceVariant
                font.family:    Theme.monoFont
                font.pixelSize: 12
            }
        }

        // ---- bandwidth ----
        RowLayout {
            visible: NetworkData.connected
            Layout.fillWidth: true
            Layout.topMargin: 4
            spacing: 16
            RowLayout {
                spacing: 6
                Text { text: ""; font.family: Theme.glyphFont; font.styleName: Theme.glyphStyle; font.pixelSize: 12; color: Theme.primary }
                Text { text: NetworkData.fmtBytes(NetworkData.rxRate); color: Theme.fgSurface; font.family: Theme.monoFont; font.pixelSize: 12 }
            }
            RowLayout {
                spacing: 6
                Text { text: ""; font.family: Theme.glyphFont; font.styleName: Theme.glyphStyle; font.pixelSize: 12; color: Theme.tertiary }
                Text { text: NetworkData.fmtBytes(NetworkData.txRate); color: Theme.fgSurface; font.family: Theme.monoFont; font.pixelSize: 12 }
            }
            Item { Layout.fillWidth: true }
        }

        // ====== WIFI SECTION ======
        Item {
            visible: NetworkData.hasWifi
            Layout.fillWidth: true
            Layout.topMargin: 8
            Layout.preferredHeight: 1
            Rectangle { anchors.fill: parent; color: Theme.surfaceContainerHigh }
        }

        // ---- wifi header: label + rescan + toggle ----
        RowLayout {
            visible: NetworkData.hasWifi
            Layout.fillWidth: true
            Layout.topMargin: 8
            spacing: 10
            Text {
                Layout.fillWidth: true
                text: "Wi-Fi"
                color: Theme.fgSurface
                font.family: Theme.uiFont
                font.pixelSize: 13
                font.bold: true
            }
            // Rescan button
            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 24
                radius: 8
                color: rescanMA.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                Text {
                    id: rescanGlyph
                    anchors.centerIn: parent
                    text: ""
                    font.family: Theme.glyphFont
                    font.styleName: Theme.glyphStyle
                    font.pixelSize: 12
                    color: Theme.fgSurfaceVariant
                    rotation: NetworkData.wifiScanning ? 360 : 0
                    Behavior on rotation {
                        enabled: NetworkData.wifiScanning
                        NumberAnimation { duration: 800; loops: Animation.Infinite }
                    }
                }
                MouseArea {
                    id: rescanMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NetworkData.rescanWifi()
                }
            }
            // Toggle (same pattern as BluetoothCard)
            Rectangle {
                Layout.preferredWidth:  44
                Layout.preferredHeight: 24
                radius: 12
                color:  NetworkData.wifiEnabled ? Theme.primary : Theme.surfaceContainerHigh
                Behavior on color { ColorAnimation { duration: 180 } }
                Rectangle {
                    width: 18; height: 18; radius: 9
                    color: NetworkData.wifiEnabled ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
                    y: 3
                    x: NetworkData.wifiEnabled ? 23 : 3
                    Behavior on x     { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 180 } }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NetworkData.setWifiEnabled(!NetworkData.wifiEnabled)
                }
            }
        }

        // ---- wifi rows ----
        ColumnLayout {
            visible: NetworkData.hasWifi
            Layout.fillWidth: true
            spacing: 4

            Text {
                visible: NetworkData.wifiEnabled && card.n === 0
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment:   Text.AlignVCenter
                text: "未发现网络 — 点击刷新"
                color: Theme.fgSurfaceVariant
                font.family: Theme.uiFont
                font.pixelSize: 12
            }
            Text {
                visible: !NetworkData.wifiEnabled
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment:   Text.AlignVCenter
                text: "Wi-Fi 已关闭"
                color: Theme.fgSurfaceVariant
                font.family: Theme.uiFont
                font.pixelSize: 12
            }

            Repeater {
                model: NetworkData.wifiEnabled ? NetworkData.wifiNetworks : []
                delegate: ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 0

                    Rectangle {
                        id: netRow
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: 8
                        color: netMA.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                        Behavior on color { ColorAnimation { duration: 120 } }

                        readonly property bool secured: modelData.security !== "--"

                        RowLayout {
                            anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                            spacing: 8

                            // Leading status glyph
                            Text {
                                text: modelData.inUse ? ""
                                      : modelData.known ? ""
                                      : ""
                                font.family: Theme.glyphFont
                                font.styleName: Theme.glyphStyle
                                font.pixelSize: 11
                                color: modelData.inUse ? Theme.primary : Theme.fgPrimaryContainer
                                Layout.preferredWidth: 12
                            }

                            // Signal bucket icon
                            Text {
                                text: modelData.signal >= 66 ? ""
                                    : modelData.signal >= 33 ? ""
                                                              : ""
                                font.family: Theme.glyphFont
                                font.styleName: Theme.glyphStyle
                                font.pixelSize: 12
                                color: Theme.fgSurfaceVariant
                            }

                            Text {
                                Layout.fillWidth: true
                                text: modelData.ssid
                                color: Theme.fgSurface
                                font.family: Theme.uiFont
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }

                            // Lock glyph for secured
                            Text {
                                visible: netRow.secured
                                text: ""
                                font.family: Theme.glyphFont
                                font.styleName: Theme.glyphStyle
                                font.pixelSize: 11
                                color: Theme.fgSurfaceVariant
                            }

                            Text {
                                text: modelData.signal + "%"
                                color: Theme.fgSurfaceVariant
                                font.family: Theme.monoFont
                                font.pixelSize: 11
                                Layout.preferredWidth: 32
                                horizontalAlignment: Text.AlignRight
                            }
                        }

                        MouseArea {
                            id: netMA
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.inUse) {
                                    NetworkData.disconnectActive()
                                    return
                                }
                                if (modelData.known) {
                                    NetworkData.connectKnown(modelData.ssid)
                                    return
                                }
                                if (!netRow.secured) {
                                    NetworkData.connectNew(modelData.ssid, "")
                                    return
                                }
                                card.expandedSsid = modelData.ssid
                                card.lastError    = ""
                                pwdInput.text     = ""
                                pwdInput.forceActiveFocus()
                            }
                        }
                    }

                    // Inline password row (only under the expanded SSID)
                    Rectangle {
                        visible: card.expandedSsid === modelData.ssid
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        Layout.topMargin: 4
                        radius: 8
                        color: Theme.surfaceContainerHigh

                        RowLayout {
                            anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                            spacing: 8

                            Text {
                                text: ""
                                font.family: Theme.glyphFont
                                font.styleName: Theme.glyphStyle
                                font.pixelSize: 12
                                color: Theme.fgSurfaceVariant
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                radius: 6
                                color: Theme.surface
                                TextInput {
                                    id: pwdInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.fgSurface
                                    font.family: Theme.uiFont
                                    font.pixelSize: 12
                                    echoMode: TextInput.Password
                                    selectByMouse: true
                                    onAccepted:    NetworkData.connectNew(modelData.ssid, text)
                                    Keys.onEscapePressed: { card.expandedSsid = ""; card.lastError = "" }
                                }
                            }
                            Rectangle {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 26
                                radius: 6
                                color: confMA.containsMouse ? Theme.primary : Theme.surface
                                Text {
                                    anchors.centerIn: parent
                                    text: ""
                                    font.family: Theme.glyphFont
                                    font.styleName: Theme.glyphStyle
                                    font.pixelSize: 12
                                    color: confMA.containsMouse ? Theme.surface : Theme.primary
                                }
                                MouseArea {
                                    id: confMA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: NetworkData.connectNew(modelData.ssid, pwdInput.text)
                                }
                            }
                            Rectangle {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 26
                                radius: 6
                                color: cancMA.containsMouse ? Theme.error : Theme.surface
                                Text {
                                    anchors.centerIn: parent
                                    text: ""
                                    font.family: Theme.glyphFont
                                    font.styleName: Theme.glyphStyle
                                    font.pixelSize: 12
                                    color: cancMA.containsMouse ? Theme.surface : Theme.fgSurfaceVariant
                                }
                                MouseArea {
                                    id: cancMA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { card.expandedSsid = ""; card.lastError = "" }
                                }
                            }
                        }
                    }

                    Text {
                        visible: card.expandedSsid === modelData.ssid && card.lastError !== ""
                        Layout.fillWidth: true
                        Layout.leftMargin: 30
                        Layout.topMargin: 2
                        text: card.lastError
                        color: Theme.error
                        font.family: Theme.uiFont
                        font.pixelSize: 11
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
    }
}
