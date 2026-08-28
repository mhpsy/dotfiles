import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Hyprland
import "."

// Window popup — top: the focused window's full title + app / workspace /
// PID. Below: a scrollable list of every open window; the focused one is
// highlighted; clicking a row focuses that window.
Item {
    id: card
    implicitWidth: 340
    implicitHeight: col.implicitHeight + 28

    readonly property int  maxListHeight: 300
    readonly property var  active: Hyprland.activeToplevel

    function wsName(tl) {
        return (tl && tl.workspace) ? tl.workspace.name : "—"
    }
    function classOf(tl) {
        if (!tl) return ""
        const o = tl.lastIpcObject
        return (o && o["class"]) ? o["class"] : ""
    }
    function pidOf(tl) {
        if (!tl) return ""
        const o = tl.lastIpcObject
        return (o && o.pid) ? ("" + o.pid) : "—"
    }

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 5

        // ---- current window ----
        Text {
            text:               "当前窗口"
            color:              Theme.fgSurfaceVariant
            font.family:        Theme.uiFont
            font.pixelSize:     10
            font.letterSpacing: 1
        }
        Text {
            Layout.fillWidth: true
            text:             card.active ? (card.active.title || "—") : "无活动窗口"
            color:            Theme.fgSurface
            font.family:      Theme.uiFont
            font.pixelSize:   13
            font.bold:        true
            wrapMode:         Text.Wrap
            maximumLineCount: 3
            elide:            Text.ElideRight
        }
        Text {
            Layout.fillWidth: true
            visible:        card.active !== null
            text:           "应用  " + card.classOf(card.active)
                            + "      工作区  " + card.wsName(card.active)
                            + "      PID  " + card.pidOf(card.active)
            color:          Theme.fgSurfaceVariant
            font.family:    Theme.uiFont
            font.pixelSize: 10
            elide:          Text.ElideRight
        }

        // ---- all windows ----
        Text {
            Layout.topMargin:   6
            text:               "所有窗口 · " + Hyprland.toplevels.values.length
            color:              Theme.fgSurfaceVariant
            font.family:        Theme.uiFont
            font.pixelSize:     10
            font.letterSpacing: 1
        }
        ListView {
            id: list
            Layout.fillWidth:       true
            Layout.preferredHeight: Math.min(contentHeight, card.maxListHeight)
            clip:           true
            model:          Hyprland.toplevels.values
            spacing:        2
            boundsBehavior: Flickable.StopAtBounds
            interactive:    contentHeight > card.maxListHeight

            ScrollBar.vertical: ScrollBar {
                policy: list.interactive ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
            }

            delegate: Rectangle {
                id: row
                required property var modelData
                width:  ListView.view.width
                height: 32
                radius: 6
                color:  modelData.activated      ? Theme.primaryContainer
                      : rowMA.containsMouse      ? Theme.surfaceContainerHigh
                      :                            "transparent"

                RowLayout {
                    anchors { fill: parent; leftMargin: 6; rightMargin: 8 }
                    spacing: 8

                    // first-letter block
                    Rectangle {
                        Layout.preferredWidth:  18
                        Layout.preferredHeight: 18
                        radius: 5
                        color:  Theme.surfaceContainerHigh
                        Text {
                            anchors.centerIn: parent
                            text:  (card.classOf(row.modelData) || row.modelData.title || "?")
                                       .charAt(0).toUpperCase()
                            color: Theme.fgSurface
                            font.family:    Theme.uiFont
                            font.pixelSize: 9
                            font.bold:      true
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text:           row.modelData.title || card.classOf(row.modelData) || "—"
                        color:          row.modelData.activated ? Theme.fgPrimaryContainer
                                                                : Theme.fgSurface
                        font.family:    Theme.uiFont
                        font.pixelSize: 11
                        elide:          Text.ElideRight
                    }
                    Text {
                        text:           card.wsName(row.modelData)
                        color:          Theme.outline
                        font.family:    Theme.uiFont
                        font.pixelSize: 10
                    }
                }
                MouseArea {
                    id: rowMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    Hyprland.dispatch("hl.dsp.focus({ window = \"address:" + row.modelData.address + "\" })")
                }
            }
        }
    }
}
