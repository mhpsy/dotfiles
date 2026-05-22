import QtQuick
import QtQuick.Layouts
import "."

// AI usage popup — today's cost (large), a weekly daily-cost line chart, the
// today / this-week / this-month cost rows, and today's per-model breakdown.
Item {
    id: card
    implicitWidth: 320
    implicitHeight: col.implicitHeight + 28

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 10

        // ---- today headline ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Text {
                text:           "今日 AI 用量"
                color:          Theme.fgSurfaceVariant
                font.family:    Theme.uiFont
                font.pixelSize: 10
                font.letterSpacing: 1
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text {
                    text:           "$" + UsageData.todayCost.toFixed(2)
                    color:          Theme.fgSurface
                    font.family:    Theme.monoFont
                    font.pixelSize: 30
                    font.bold:      true
                }
                Text {
                    Layout.alignment: Qt.AlignBottom
                    Layout.bottomMargin: 4
                    text:           UsageData.abbrev(UsageData.todayTokens) + " tokens"
                    color:          Theme.fgSurfaceVariant
                    font.family:    Theme.uiFont
                    font.pixelSize: 11
                }
            }
        }

        // ---- weekly cost line chart ----
        Text {
            text: "本周每日花费"
            color: Theme.fgSurfaceVariant
            font.family: Theme.uiFont
            font.pixelSize: 10
            font.letterSpacing: 1
        }
        Canvas {
            id: chart
            Layout.fillWidth: true
            implicitHeight: 64
            readonly property var series: UsageData.weekSeries
            onSeriesChanged: requestPaint()
            onWidthChanged:  requestPaint()
            Component.onCompleted: requestPaint()
            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const s = chart.series || []
                const n = s.length
                if (n === 0) return
                const padX = 6, padTop = 6, padBot = 6
                const w = chart.width - 2 * padX
                const h = chart.height - padTop - padBot
                let max = 0
                for (let i = 0; i < n; i++) if (s[i].cost > max) max = s[i].cost
                if (max <= 0) max = 1
                const pts = []
                for (let i = 0; i < n; i++) {
                    const x = padX + (n === 1 ? w / 2 : w * i / (n - 1))
                    const y = padTop + h - h * (s[i].cost / max)
                    pts.push({ x: x, y: y })
                }
                // area fill
                ctx.beginPath()
                ctx.moveTo(pts[0].x, padTop + h)
                for (let i = 0; i < n; i++) ctx.lineTo(pts[i].x, pts[i].y)
                ctx.lineTo(pts[n - 1].x, padTop + h)
                ctx.closePath()
                ctx.fillStyle = Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.15)
                ctx.fill()
                // line
                ctx.beginPath()
                ctx.moveTo(pts[0].x, pts[0].y)
                for (let i = 0; i < n; i++) ctx.lineTo(pts[i].x, pts[i].y)
                ctx.strokeStyle = Theme.primary
                ctx.lineWidth = 2
                ctx.lineJoin = "round"
                ctx.stroke()
                // dots — today's is larger
                for (let i = 0; i < n; i++) {
                    ctx.beginPath()
                    ctx.arc(pts[i].x, pts[i].y, s[i].isToday ? 4 : 2.5, 0, 2 * Math.PI)
                    ctx.fillStyle = Theme.primary
                    ctx.fill()
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Repeater {
                model: UsageData.weekSeries
                delegate: Text {
                    required property var modelData
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text:           modelData.label
                    color:          modelData.isToday ? Theme.primary : Theme.fgSurfaceVariant
                    font.family:    Theme.uiFont
                    font.pixelSize: 9
                    font.bold:      modelData.isToday
                }
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline; opacity: 0.2 }

        // ---- today / week / month ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            Repeater {
                model: [
                    { k: "今日", v: UsageData.todayCost },
                    { k: "本周", v: UsageData.weekCost  },
                    { k: "本月", v: UsageData.monthCost }
                ]
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text:           modelData.k
                        color:          Theme.fgSurface
                        font.family:    Theme.uiFont
                        font.pixelSize: 12
                    }
                    Text {
                        text:           "$" + modelData.v.toFixed(2)
                        color:          Theme.fgSurfaceVariant
                        font.family:    Theme.monoFont
                        font.pixelSize: 12
                    }
                }
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline; opacity: 0.2 }

        // ---- today's per-model breakdown ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            Text {
                text: "今日按模型"
                color: Theme.fgSurfaceVariant
                font.family: Theme.uiFont
                font.pixelSize: 10
                font.letterSpacing: 1
            }
            Text {
                visible:        UsageData.models.length === 0
                text:           "今日暂无用量"
                color:          Theme.fgSurfaceVariant
                font.family:    Theme.uiFont
                font.pixelSize: 11
                font.italic:    true
            }
            Repeater {
                model: UsageData.models.slice(0, 5)
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        text:           modelData.name
                        color:          Theme.fgSurface
                        font.family:    Theme.uiFont
                        font.pixelSize: 11
                        elide:          Text.ElideRight
                        Layout.preferredWidth: 150
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 5
                        radius: 2.5
                        color:  Theme.surfaceContainerHigh
                        Rectangle {
                            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                            width:  parent.width * (UsageData.models.length > 0
                                      && UsageData.models[0].cost > 0
                                      ? modelData.cost / UsageData.models[0].cost : 0)
                            radius: 2.5
                            color:  Theme.primary
                        }
                    }
                    Text {
                        text:           "$" + modelData.cost.toFixed(2)
                        color:          Theme.fgSurfaceVariant
                        font.family:    Theme.monoFont
                        font.pixelSize: 10
                        Layout.preferredWidth: 52
                        horizontalAlignment: Text.AlignRight
                    }
                }
            }
        }
    }
}
