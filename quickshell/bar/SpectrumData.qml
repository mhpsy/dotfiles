pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "."

// Audio spectrum source. Runs `cava` (raw ascii output) only while the media
// popup is open — no point doing FFT when nothing displays it. Each cava
// frame is one line of 24 ';'-separated integers 0..1000.
//
// Bars live in a ListModel mutated IN PLACE (setProperty) rather than a
// reassigned array: that keeps the Repeater delegates alive across frames so
// their height Behavior animates and there's no 60fps create/destroy churn.
Singleton {
    id: root

    readonly property int barCount: 24
    readonly property var bars: barsModel    // consumers: Repeater { model: SpectrumData.bars }

    ListModel { id: barsModel }

    function _zero() {
        for (let i = 0; i < root.barCount; i++) barsModel.setProperty(i, "v", 0)
    }

    Component.onCompleted: {
        for (let i = 0; i < root.barCount; i++) barsModel.append({ v: 0 })
    }

    Process {
        id: proc
        command: ["cava", "-p", Quickshell.env("HOME") + "/.config/quickshell/bar/cava.conf"]
        running: PopupState.mediaOpen
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: (line) => {
                const parts = ("" + line).split(";")
                for (let i = 0; i < root.barCount; i++) {
                    const v = parseFloat(parts[i])
                    barsModel.setProperty(i, "v", isNaN(v) ? 0 : Math.max(0, Math.min(1, v / 1000)))
                }
            }
        }
    }

    // Reset to flat when cava stops, so the next open starts from zero.
    Connections {
        target: proc
        function onRunningChanged() { if (!proc.running) root._zero() }
    }
}
