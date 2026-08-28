import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "."

// Power menu popup — boot info line (+ a reboot-pending notice when due),
// then a row of 5 action buttons. Lock / suspend fire on a single click;
// logout / reboot / poweroff require a confirm click first (the button turns
// red and reads 确认… for 3s).
Item {
    id: card
    implicitWidth: 340
    implicitHeight: col.implicitHeight + 28

    // id of the dangerous action awaiting its confirm click ("" = none).
    property string pendingConfirm: ""
    Timer {
        id: confirmTimer
        interval: 3000
        onTriggered: card.pendingConfirm = ""
    }

    // uptime text, refreshed each time the card is shown.
    property string uptimeText: ""
    property string hostnameText: ""
    Process {
        id: uptimeProc
        // line 1: uptime (leading "up " stripped); line 2: hostname
        command: ["bash", "-c", "uptime -p | sed 's/^up //'; hostname"]
        stdout: StdioCollector {
            id: upOut
            waitForEnd: true
            onStreamFinished: {
                const parts = upOut.text.trim().split("\n")
                card.uptimeText   = parts[0] ? parts[0].trim() : ""
                card.hostnameText = parts.length > 1 ? parts[1].trim() : ""
            }
        }
    }
    // Refresh uptime each time the exit popup opens. Keying off card.visible
    // is unreliable — the blob fade keeps `visible` true across quick reopens.
    Connections {
        target: PopupState
        function onExitOpenChanged() {
            if (PopupState.exitOpen) {
                if (!uptimeProc.running) uptimeProc.running = true
            } else {
                // reset any half-armed confirm when the menu closes
                card.pendingConfirm = ""
                confirmTimer.stop()
            }
        }
    }

    Process { id: actionProc }
    function run(cmd) {
        if (actionProc.running) return
        actionProc.command = ["bash", "-c", cmd]
        actionProc.running = true
    }

    // Lock / suspend run immediately; dangerous actions need a confirm click.
    function trigger(actId, cmd, dangerous) {
        if (!dangerous) { card.pendingConfirm = ""; run(cmd); return }
        if (card.pendingConfirm === actId) {
            card.pendingConfirm = ""
            confirmTimer.stop()
            run(cmd)
        } else {
            card.pendingConfirm = actId
            confirmTimer.restart()
        }
    }

    readonly property var actions: [
        { actId: "lock",     glyph: "\uf023", label: "锁屏", cmd: "hyprlock",              danger: false },
        { actId: "suspend",  glyph: "\uf186", label: "挂起", cmd: "systemctl suspend",     danger: false },
        { actId: "logout",   glyph: "\uf2f5", label: "注销", cmd: "hyprctl dispatch 'hl.dsp.exit()'", danger: true  },
        { actId: "reboot",   glyph: "\uf021", label: "重启", cmd: "systemctl reboot",      danger: true  },
        { actId: "poweroff", glyph: "\uf011", label: "关机", cmd: "systemctl poweroff",    danger: true  }
    ]

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 8

        // ---- boot info ----
        Text {
            Layout.fillWidth: true
            text:           "已开机 " + (card.uptimeText || "…")
                            + (card.hostnameText ? " · " + card.hostnameText : "")
                            + " · " + (RebootData.runningKernel || "")
            color:          Theme.fgSurfaceVariant
            font.family:    Theme.uiFont
            font.pixelSize: 11
            elide:          Text.ElideRight
        }

        // ---- reboot-pending notice (read-only) ----
        Rectangle {
            Layout.fillWidth: true
            visible:        RebootData.pending
            implicitHeight: noticeText.implicitHeight + 12
            radius:         8
            color:          Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.16)
            Text {
                id: noticeText
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
                          leftMargin: 9; rightMargin: 9 }
                text:           "⚠  内核已更新 · 运行 " + RebootData.runningKernel
                                + " · 已装 " + RebootData.installedKernel + " · 建议重启"
                color:          Theme.error
                font.family:    Theme.uiFont
                font.pixelSize: 10
                wrapMode:       Text.Wrap
            }
        }

        // ---- action buttons ----
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 2
            spacing: 7
            Repeater {
                model: card.actions
                delegate: Rectangle {
                    id: btn
                    required property var modelData
                    readonly property bool confirming: card.pendingConfirm === modelData.actId
                    Layout.fillWidth:       true
                    Layout.preferredHeight: 54
                    radius: 9
                    color:  confirming           ? Theme.error
                          : btnMA.containsMouse  ? Theme.surfaceContainerHigh
                          :                        Theme.surfaceContainer

                    Column {
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text:           btn.modelData.glyph
                            font.family:    Theme.glyphFont
                            font.styleName: Theme.glyphStyle
                            font.pixelSize: 16
                            color:          btn.confirming        ? Theme.fgPrimaryContainer
                                          : btn.modelData.danger  ? Theme.error
                                          :                         Theme.fgSurfaceVariant
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text:           btn.confirming ? "确认?" : btn.modelData.label
                            font.family:    Theme.uiFont
                            font.pixelSize: 9
                            color:          btn.confirming ? Theme.fgPrimaryContainer
                                                           : Theme.fgSurfaceVariant
                        }
                    }
                    MouseArea {
                        id: btnMA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape:  Qt.PointingHandCursor
                        onClicked:    card.trigger(btn.modelData.actId, btn.modelData.cmd, btn.modelData.danger)
                    }
                }
            }
        }
    }
}
