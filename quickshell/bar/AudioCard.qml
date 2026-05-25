import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Pipewire
import "."

// Audio popup: output slider + selectable output sinks, then input slider
// + selectable input sources. Switching the default sink/source uses
// Pipewire.preferredDefault*; PwObjectTracker keeps every node bound by
// the UI alive across graph rebuilds (USB hotplug, profile switch).
Item {
    id: card
    implicitWidth: 340

    // --- default sink/source surfaces (volume sliders bind to these) ---
    readonly property var  sink:    Pipewire.defaultAudioSink
    readonly property var  sinkA:   sink ? sink.audio : null
    readonly property bool sinkMuted:  sinkA ? sinkA.muted : false
    readonly property real sinkVol:    sinkA ? Math.min(1, sinkA.volume) : 0
    readonly property int  sinkPct:    Math.round(sinkVol * 100)

    readonly property var  source:    Pipewire.defaultAudioSource
    readonly property var  sourceA:   source ? source.audio : null
    readonly property bool sourceMuted: sourceA ? sourceA.muted : false
    readonly property real sourceVol:   sourceA ? Math.min(1, sourceA.volume) : 0
    readonly property int  sourcePct:   Math.round(sourceVol * 100)

    // --- device lists ---
    function _isOutput(n) {
        if (!n) return false
        if (!n.isSink) return false
        if (n.isStream) return false
        if (!n.audio) return false
        return true
    }
    function _isInput(n) {
        if (!n) return false
        if (n.isSink) return false
        if (n.isStream) return false
        if (!n.audio) return false
        // Drop monitor-of-sink sources. Two heuristics -- Pipewire is
        // inconsistent about which one surfaces.
        const nm = n.name || ""
        if (nm.endsWith(".monitor")) return false
        if (nm.indexOf("Monitor of ") !== -1) return false
        return true
    }
    readonly property var outputs:
        Pipewire.nodes.values.filter(_isOutput)
    readonly property var inputs:
        Pipewire.nodes.values.filter(_isInput)

    // Track every node the UI binds to (default sink/source AND every
    // list row) -- without this a USB hotplug or profile switch can
    // invalidate the PwNode mid-binding and the row goes blank.
    PwObjectTracker {
        objects: {
            const base = []
            if (card.sink)   base.push(card.sink)
            if (card.source) base.push(card.source)
            return base.concat(card.outputs).concat(card.inputs)
        }
    }

    // --- height derived from data, not Repeater (see
    //     quickshell-qt611-repeater-sizing) ---
    readonly property int rowH:        30
    readonly property int outCount:    outputs.length
    readonly property int inCount:     inputs.length
    readonly property bool hasInputs:  inCount > 0
    // 56 output-slider section + 22 caption + outCount*30 +
    // (12 divider+pad) +
    // (hasInputs ? 56 input-slider + 22 caption + inCount*30 + 14 bottom : 14 bottom)
    implicitHeight:
        56 + 22 + outCount * rowH
        + 12
        + (hasInputs ? (56 + 22 + inCount * rowH + 14) : 14)

    ColumnLayout {
        id: col
        anchors {
            left:    parent.left
            right:   parent.right
            top:     parent.top
            margins: 0
        }
        spacing: 0

        // ============ OUTPUT SLIDER ============
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 56
            Row {
                anchors {
                    fill:        parent
                    leftMargin:  16
                    rightMargin: 16
                    topMargin:   4
                    bottomMargin:4
                }
                spacing: 12

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text:           card.sinkMuted ? "" : ""
                    font.family:    Theme.glyphFont
                    font.styleName: Theme.glyphStyle
                    font.pixelSize: 16
                    color:          card.sinkMuted ? Theme.error : Theme.primary
                    MouseArea {
                        anchors.fill: parent
                        cursorShape:  Qt.PointingHandCursor
                        onClicked:    if (card.sinkA) card.sinkA.muted = !card.sinkA.muted
                    }
                }
                Slider {
                    anchors.verticalCenter: parent.verticalCenter
                    width:  200
                    value:  card.sinkVol
                    onMoved: (v) => {
                        if (!card.sinkA) return
                        card.sinkA.volume = v
                        if (card.sinkA.muted && v > 0) card.sinkA.muted = false
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text:           card.sinkPct + "%"
                    color:          Theme.fgSurface
                    font.family:    Theme.monoFont
                    font.pixelSize: 12
                    width:          36
                    horizontalAlignment: Text.AlignRight
                }
            }
        }

        // ---- caption ----
        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.preferredHeight: 22
            verticalAlignment: Text.AlignVCenter
            text: "Output devices"
            color: Theme.fgSurfaceVariant
            font.family: Theme.uiFont
            font.pixelSize: 11
        }

        // ---- output rows ----
        Repeater {
            model: card.outputs
            delegate: DeviceRow {
                required property var modelData
                node:       modelData
                isDefault:  card.sink && card.sink.id === modelData.id
                outputIcon: true
                onActivated: Pipewire.preferredDefaultAudioSink = modelData
            }
        }

        // ---- divider + spacer between sections ----
        Item { Layout.fillWidth: true; Layout.preferredHeight: 12 }

        // ============ INPUT SLIDER (visible only if any inputs) ============
        Item {
            visible: card.hasInputs
            Layout.fillWidth: true
            Layout.preferredHeight: 56
            Row {
                anchors {
                    fill:        parent
                    leftMargin:  16
                    rightMargin: 16
                    topMargin:   4
                    bottomMargin:4
                }
                spacing: 12

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text:           card.sourceMuted ? "" : ""
                    font.family:    Theme.glyphFont
                    font.styleName: Theme.glyphStyle
                    font.pixelSize: 16
                    color:          card.sourceMuted ? Theme.error : Theme.primary
                    MouseArea {
                        anchors.fill: parent
                        cursorShape:  Qt.PointingHandCursor
                        onClicked:    if (card.sourceA) card.sourceA.muted = !card.sourceA.muted
                    }
                }
                Slider {
                    anchors.verticalCenter: parent.verticalCenter
                    width:  200
                    value:  card.sourceVol
                    onMoved: (v) => {
                        if (!card.sourceA) return
                        card.sourceA.volume = v
                        if (card.sourceA.muted && v > 0) card.sourceA.muted = false
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text:           card.sourcePct + "%"
                    color:          Theme.fgSurface
                    font.family:    Theme.monoFont
                    font.pixelSize: 12
                    width:          36
                    horizontalAlignment: Text.AlignRight
                }
            }
        }

        Text {
            visible: card.hasInputs
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.preferredHeight: 22
            verticalAlignment: Text.AlignVCenter
            text: "Input devices"
            color: Theme.fgSurfaceVariant
            font.family: Theme.uiFont
            font.pixelSize: 11
        }

        Repeater {
            model: card.hasInputs ? card.inputs : []
            delegate: DeviceRow {
                required property var modelData
                node:       modelData
                isDefault:  card.source && card.source.id === modelData.id
                outputIcon: false
                onActivated: Pipewire.preferredDefaultAudioSource = modelData
            }
        }
    }

    // ---- one row: [icon] name ........ [check if default] ----
    component DeviceRow: Rectangle {
        id: row
        property var  node
        property bool isDefault
        property bool outputIcon
        signal activated

        Layout.fillWidth: true
        Layout.preferredHeight: card.rowH
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        radius: 8
        color:  rowMA.containsMouse ? Theme.surfaceContainerHigh : "transparent"
        Behavior on color { ColorAnimation { duration: 120 } }

        readonly property string label:
            (node && (node.nickname || node.description || node.name)) || ""

        RowLayout {
            anchors {
                fill:        parent
                leftMargin:  8
                rightMargin: 10
            }
            spacing: 10

            Text {
                text:           row.outputIcon ? "" : ""
                font.family:    Theme.glyphFont
                font.styleName: Theme.glyphStyle
                font.pixelSize: 12
                color:          row.isDefault ? Theme.primary : Theme.fgSurfaceVariant
            }
            Text {
                Layout.fillWidth: true
                text:           row.label
                color:          row.isDefault ? Theme.fgSurface : Theme.fgSurfaceVariant
                font.family:    Theme.uiFont
                font.pixelSize: 12
                elide:          Text.ElideRight
            }
            Text {
                visible:        row.isDefault
                text:           ""
                font.family:    Theme.glyphFont
                font.styleName: Theme.glyphStyle
                font.pixelSize: 11
                color:          Theme.primary
            }
        }

        MouseArea {
            id: rowMA
            anchors.fill: parent
            hoverEnabled: true
            cursorShape:  Qt.PointingHandCursor
            onClicked:    row.activated()
        }
    }
}
