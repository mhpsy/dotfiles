import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell.Io
import "."

// Wallpaper popup: scrollable thumbnail grid + random + GUI escape hatch.
// Card height is fixed (header + fixed-height ScrollView + padding) —
// the grid scrolls when more than 4 rows of wallpapers exist.
Item {
    id: card
    implicitWidth:  488
    // 14 top + 38 header + 12 gap + 304 scroll + 14 bottom = 382
    implicitHeight: 382

    // ---- launch waypaper GUI ----
    Process { id: launchProc; command: ["bash", "-c", "waypaper &"] }

    // Re-enumerate the wallpaper folder + re-read current path whenever
    // the popup is about to open. Catches new files added since the last
    // poll without needing inotify.
    Connections {
        target: PopupState
        function onWallpaperOpenChanged() {
            if (PopupState.wallpaperOpen) WallpaperData.refresh()
        }
    }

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
                text:           "壁纸 (" + WallpaperData.wallpapers.length + ")"
                color:          Theme.fgSurface
                font.family:    Theme.uiFont
                font.pixelSize: 14
                font.bold:      true
            }

            // ---- random button ----
            Rectangle {
                id: randBtn
                Layout.preferredWidth: 36
                Layout.preferredHeight: 28
                radius: 8
                color: randMA.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text:           ""   // fa-dice
                    font.family:    Theme.glyphFont
                    font.styleName: Theme.glyphStyle
                    font.pixelSize: 14
                    color:          Theme.fgSurface
                }
                MouseArea {
                    id: randMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    WallpaperData.randomWallpaper()
                }
            }

            // ---- GUI button (open waypaper) ----
            Rectangle {
                id: guiBtn
                Layout.preferredWidth: 36
                Layout.preferredHeight: 28
                radius: 8
                color: guiMA.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text:           ""   // fa-folder-open
                    font.family:    Theme.glyphFont
                    font.styleName: Theme.glyphStyle
                    font.pixelSize: 14
                    color:          Theme.fgSurface
                }
                MouseArea {
                    id: guiMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onClicked: {
                        launchProc.running = false
                        launchProc.running = true
                    }
                }
            }
        }

        // ============ GRID (scrollable) ============
        ScrollView {
            Layout.fillWidth: true
            Layout.preferredHeight: 304
            clip: true
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical.policy:   ScrollBar.AsNeeded

            GridLayout {
                width: parent.width
                columns: 4
                columnSpacing: 8
                rowSpacing: 8

                Repeater {
                    model: WallpaperData.wallpapers
                    delegate: Rectangle {
                        id: tile
                        required property var modelData
                        readonly property bool isCurrent:
                            WallpaperData.current === modelData.path
                        property bool hovered: false

                        Layout.preferredWidth:  110
                        Layout.preferredHeight: 70
                        radius: 8
                        clip:   true
                        color:  Theme.surface

                        border.width: (tile.isCurrent || tile.hovered) ? 2 : 0
                        border.color: tile.isCurrent ? Theme.primary : Theme.fgSurfaceVariant
                        Behavior on border.color { ColorAnimation { duration: 120 } }

                        Image {
                            anchors.fill:     parent
                            source:           "file://" + modelData.path
                            sourceSize.width: 220   // cap decoded pixels
                            fillMode:         Image.PreserveAspectCrop
                            asynchronous:     true
                            cache:            true
                        }

                        // ---- current-wallpaper check badge ----
                        Rectangle {
                            visible: tile.isCurrent
                            anchors { right: parent.right; bottom: parent.bottom; margins: 4 }
                            width:  18
                            height: 18
                            radius: 9
                            color:  Theme.primary
                            Text {
                                anchors.centerIn: parent
                                text:           ""   // fa-check
                                font.family:    Theme.glyphFont
                                font.styleName: Theme.glyphStyle
                                font.pixelSize: 10
                                color:          Theme.surface
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape:  Qt.PointingHandCursor
                            onClicked:    WallpaperData.setWallpaper(modelData.path)
                            onEntered:    tile.hovered = true
                            onExited:     tile.hovered = false
                        }
                    }
                }
            }
        }
    }
}
