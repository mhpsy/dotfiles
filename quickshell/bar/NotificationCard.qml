import QtQuick
import QtQuick.Layouts
import Quickshell
import "."

// Notification popup — header (count + "清除全部"), then up to 6 compact
// single-line rows (app icon + summary/body + relative time + ✕). Overflow
// collapses to "… 还有 N 条". Empty state shows "暂无通知".
Item {
    id: card
    implicitWidth: 320
    implicitHeight: col.implicitHeight + 28

    readonly property int maxRows: 6

    // Bumped every 60s so the relative-time labels re-evaluate.
    property int tick: 0
    Timer {
        interval: 60000; running: true; repeat: true
        onTriggered: card.tick++
    }

    function relTime(ms) {
        const diff = Date.now() - ms
        const m = Math.floor(diff / 60000)
        if (m < 1)  return "刚刚"
        if (m < 60) return m + "分钟前"
        const h = Math.floor(m / 60)
        if (h < 24) return h + "小时前"
        const d = new Date(ms)
        return ("0" + d.getHours()).slice(-2) + ":" + ("0" + d.getMinutes()).slice(-2)
    }

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 6

        // ---- header ----
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text {
                Layout.fillWidth: true
                text:           NotificationData.count > 0
                                ? "通知 · " + NotificationData.count
                                : "通知"
                color:          Theme.fgSurface
                font.family:    Theme.uiFont
                font.pixelSize: 14
                font.bold:      true
            }
            Text {
                id: clearBtn
                visible:        NotificationData.count > 0
                text:           "清除全部"
                color:          clearMA.containsMouse ? Theme.primary : Theme.fgSurfaceVariant
                font.family:    Theme.uiFont
                font.pixelSize: 10
                font.italic:    true
                MouseArea {
                    id: clearMA
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    NotificationData.clearAll()
                }
            }
        }

        // ---- empty state ----
        Text {
            visible:          NotificationData.count === 0
            Layout.fillWidth: true
            Layout.topMargin: 2
            text:             "暂无通知"
            color:            Theme.fgSurfaceVariant
            font.family:      Theme.uiFont
            font.pixelSize:   11
            font.italic:      true
        }

        // ---- notification rows ----
        Repeater {
            model: NotificationData.list.slice(0, card.maxRows)
            delegate: RowLayout {
                id: rowItem
                required property var modelData
                Layout.fillWidth: true
                Layout.topMargin: 1
                spacing: 8

                // app icon: notification image > themed app icon > first-letter block
                Item {
                    Layout.preferredWidth:  18
                    Layout.preferredHeight: 18
                    Layout.alignment:       Qt.AlignTop

                    readonly property string img: rowItem.modelData.notif.image || ""
                    readonly property string ipath:
                        rowItem.modelData.notif.appIcon
                            ? Quickshell.iconPath(rowItem.modelData.notif.appIcon, true)
                            : ""

                    Rectangle {
                        anchors.fill: parent
                        radius:  5
                        color:   Theme.primaryContainer
                        visible: parent.img === "" && parent.ipath === ""
                        Text {
                            anchors.centerIn: parent
                            text:  (rowItem.modelData.notif.appName || "?").charAt(0).toUpperCase()
                            color: Theme.fgPrimaryContainer
                            font.family:    Theme.uiFont
                            font.pixelSize: 9
                            font.bold:      true
                        }
                    }
                    Image {
                        id: iconImg
                        anchors.fill: parent
                        source:   parent.img !== "" ? parent.img : parent.ipath
                        visible:  (parent.img !== "" || parent.ipath !== "") && status !== Image.Error
                        fillMode: Image.PreserveAspectFit
                        sourceSize.width:  18
                        sourceSize.height: 18
                    }
                }

                // text column
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                        Layout.fillWidth: true
                        text:           rowItem.modelData.notif.summary
                                        || rowItem.modelData.notif.appName || "通知"
                        color:          Theme.fgSurface
                        font.family:    Theme.uiFont
                        font.pixelSize: 12
                        font.weight:    Font.DemiBold
                        elide:          Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        visible:        text !== ""
                        text:           (rowItem.modelData.notif.body || "").replace(/\n/g, " ")
                        color:          Theme.fgSurfaceVariant
                        font.family:    Theme.uiFont
                        font.pixelSize: 11
                        elide:          Text.ElideRight
                    }
                }

                // relative time — depends on card.tick so it refreshes every 60s
                Text {
                    Layout.alignment: Qt.AlignTop
                    text:           (card.tick, card.relTime(rowItem.modelData.time))
                    color:          Theme.outline
                    font.family:    Theme.uiFont
                    font.pixelSize: 10
                }

                // dismiss
                Text {
                    Layout.alignment: Qt.AlignTop
                    text:           "✕"
                    color:          xMA.containsMouse ? Theme.error : Theme.outline
                    font.family:    Theme.uiFont
                    font.pixelSize: 10
                    MouseArea {
                        id: xMA
                        anchors.fill:    parent
                        anchors.margins: -4
                        hoverEnabled:    true
                        cursorShape:     Qt.PointingHandCursor
                        onClicked:       NotificationData.dismiss(rowItem.modelData.notif)
                    }
                }
            }
        }

        // ---- overflow ----
        Text {
            visible:          NotificationData.count > card.maxRows
            Layout.fillWidth: true
            Layout.topMargin: 2
            text:             "… 还有 " + (NotificationData.count - card.maxRows) + " 条"
            color:            Theme.fgSurfaceVariant
            font.family:      Theme.uiFont
            font.pixelSize:   10
            font.italic:      true
        }
    }
}
