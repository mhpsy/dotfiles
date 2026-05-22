pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Reboot-pending detector. On Arch, a pacman kernel upgrade removes the
// running kernel's /usr/lib/modules/<ver> directory — the canonical "needs
// reboot" signal. Polled every 5 minutes. Consumed by ExitCard.
Singleton {
    id: root

    property bool   pending:         false
    property string runningKernel:   ""
    property string installedKernel: ""

    function refresh() { if (!proc.running) proc.running = true }

    Process {
        id: proc
        // Prints 3 lines: running kernel / modules-dir-exists (1|0) / installed.
        command: ["bash", "-c",
            "r=$(uname -r); "
            + "[ -d \"/usr/lib/modules/$r\" ] && e=1 || e=0; "
            + "i=$(pacman -Q linux 2>/dev/null | awk '{print $2}'); "
            + "printf '%s\\n%s\\n%s\\n' \"$r\" \"$e\" \"$i\""]
        stdout: StdioCollector {
            id: out
            waitForEnd: true
            onStreamFinished: {
                const parts = out.text.trim().split("\n")
                if (parts.length < 2) return
                root.runningKernel   = parts[0].trim()
                root.pending         = parts[1].trim() === "0"
                root.installedKernel = parts.length > 2 ? parts[2].trim() : ""
            }
        }
    }

    Timer {
        interval: 5 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
    Component.onCompleted: root.refresh()
}
