pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Shared Bluetooth state.
//
// `pairedDevices` is the full paired list with a connected flag per row.
// `connectedDevices` is kept as a derived subset so the pill's
// single-device-battery logic (modules/Bluetooth.qml) stays working
// without churn.
//
// Battery comes from `bluetoothctl info <mac>` / UPower -- only present
// for devices that report it via the GATT Battery service (most modern
// headsets, mice, controllers; not all keyboards).
Singleton {
    id: root
    property bool powered: false
    property var  pairedDevices: []    // [{mac, name, battery: int|null, connected: bool}]

    readonly property var connectedDevices:
        pairedDevices.filter(function (d) { return d.connected })
    readonly property int  connectedCount: connectedDevices.length
    readonly property var  singleDevice:   connectedCount === 1 ? connectedDevices[0] : null

    function refresh() { if (!proc.running) proc.running = true }

    // Toggle the radio.
    function setPowered(on) {
        powerProc.command = ["bluetoothctl", "power", on ? "on" : "off"]
        powerProc.running = false
        powerProc.running = true
    }

    // Connect a paired-but-offline device.
    function connectDevice(mac) {
        connProc.command = ["bluetoothctl", "connect", mac]
        connProc.running = false
        connProc.running = true
    }

    // Disconnect a connected device.
    function disconnect(mac) {
        discProc.command = ["bluetoothctl", "disconnect", mac]
        discProc.running = false
        discProc.running = true
    }

    Process { id: powerProc; onExited: root.refresh() }
    Process { id: connProc;  onExited: root.refresh() }
    Process { id: discProc;  onExited: root.refresh() }

    Process {
        id: proc
        command: ["bash", Quickshell.env("HOME") + "/.config/quickshell/bar/scripts/bluetooth-info.sh"]
        stdout: StdioCollector {
            id: out
            waitForEnd: true
            onStreamFinished: {
                const lines = out.text.split('\n').filter((l) => l.length > 0)
                const devices = []
                for (const line of lines) {
                    if (line.startsWith("__POWER__ ")) {
                        root.powered = line.endsWith(" yes")
                        continue
                    }
                    const parts = line.split('|')
                    if (parts.length < 4) continue
                    const bat = parseInt(parts[2])
                    devices.push({
                        mac:       parts[0],
                        name:      parts[1],
                        battery:   isNaN(bat) ? null : bat,
                        connected: parts[3] === "1"
                    })
                }
                root.pairedDevices = devices
            }
        }
    }

    Timer {
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
    Component.onCompleted: root.refresh()
}
