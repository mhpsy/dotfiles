import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Widgets
import "."

// App-launcher popup: a grid of curated favourite apps (real icons + name).
// Clicking a tile launches the app and dismisses the popup. Skeleton mirrors
// WallpaperCard — fixed card size (NEVER bound to content), grid scrolls when
// it runs past the visible rows.
Item {
    id: card
    implicitWidth:  468
    // 14 top + 38 header + 12 gap + 200 scroll + 14 bottom = 278
    implicitHeight: 278

    ColumnLayout {
        id: col
        anchors {
            left:    parent.left
            right:   parent.right
            top:     parent.top
            margins: 14
        }
        spacing: 12

        // ============ HEADER ============
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            spacing: 10

            Text {
                Layout.fillWidth: true
                text:           "应用 (" + LauncherData.entries.length + ")"
                color:          Theme.fgSurface
                font.family:    Theme.uiFont
                font.pixelSize: 14
                font.bold:      true
            }
        }

        // ============ GRID (scrollable) ============
        ScrollView {
            Layout.fillWidth: true
            Layout.preferredHeight: 200
            clip: true
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical.policy:   ScrollBar.AsNeeded

            GridLayout {
                width: parent.width
                columns: 4
                columnSpacing: 8
                rowSpacing: 8

                Repeater {
                    model: LauncherData.entries
                    delegate: Rectangle {
                        id: tile
                        required property var modelData
                        property bool hovered: false

                        Layout.preferredWidth:  104
                        Layout.preferredHeight: 92
                        radius: 8
                        color:  tile.hovered ? Theme.surfaceContainerHigh : Theme.surface
                        Behavior on color { ColorAnimation { duration: 120 } }

                        border.width: tile.hovered ? 2 : 0
                        border.color: Theme.primary
                        Behavior on border.color { ColorAnimation { duration: 120 } }

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 8

                            IconImage {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth:  40
                                Layout.preferredHeight: 40
                                implicitSize: 40
                                source: tile.modelData.iconUrl
                            }
                            Text {
                                Layout.alignment:       Qt.AlignHCenter
                                Layout.maximumWidth:    92
                                text:                   tile.modelData.name
                                color:                  Theme.fgSurface
                                font.family:            Theme.uiFont
                                font.pixelSize:         11
                                elide:                  Text.ElideRight
                                horizontalAlignment:    Text.AlignHCenter
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape:  Qt.PointingHandCursor
                            onClicked: {
                                LauncherData.launch(tile.modelData)
                                PopupState.close()
                            }
                            onEntered: tile.hovered = true
                            onExited:  tile.hovered = false
                        }
                    }
                }
            }
        }
    }
}
