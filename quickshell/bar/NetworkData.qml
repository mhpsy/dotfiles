pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Shared network state.
//
//   ifaceType    "wifi" / "ethernet" / "" (disconnected)
//   ifname       e.g. "wlan0", "enp0s31f6"
//   ipAddr       primary IPv4
//   signalPct    wifi only, 0..100
//   rxRate/txRate  bytes/sec
//   hasWifi      true if any wifi NIC is present
//   wifiEnabled  nmcli radio wifi
//   wifiDevice   e.g. "wlan0" -- empty if no wifi NIC
//   wifiNetworks [{ssid, signal, security, inUse, known}]
//
// Methods:
//   refresh()              re-poll status (slow)
//   setWifiEnabled(on)     nmcli radio wifi on|off
//   rescanWifi()           force a fresh wifi-list.sh + nmcli rescan
//   connectKnown(ssid)     wifi-connect.sh <ssid>
//   connectNew(ssid, pwd)  wifi-connect.sh <ssid> <pwd>; result via signal
//   disconnectActive()     nmcli device disconnect <active dev>
//
// Signal:
//   wifiConnectStatus(success: bool, msg: string)
Singleton {
    id: root
    property string ifaceType: ""
    property string ifname:    ""
    property string ipAddr:    ""
    property int    signalPct: 0
    property real   rxRate:    0
    property real   txRate:    0

    property bool   hasWifi:     false
    property bool   wifiEnabled: false
    property string wifiDevice:  ""

    property var    wifiNetworks: []   // [{ssid, signal, security, inUse, known}]
    property bool   wifiScanning: false

    readonly property bool connected: ifaceType.length > 0

    signal wifiConnectStatus(bool success, string msg)

    // ---- status (slow) ----
    function refresh() { if (!statusProc.running) statusProc.running = true }

    Process {
        id: statusProc
        command: ["bash", Quickshell.env("HOME") + "/.config/quickshell/bar/scripts/network-status.sh"]
        stdout: StdioCollector {
            id: statusOut
            waitForEnd: true
            onStreamFinished: {
                const lines = statusOut.text.split('\n').filter((l) => l.length > 0)
                if (lines.length >= 1) {
                    const a = lines[0].split('|')
                    root.ifaceType = a[0] || ""
                    root.ifname    = a[1] || ""
                    root.ipAddr    = a[2] || ""
                    root.signalPct = parseInt(a[3]) || 0
                }
                if (lines.length >= 2) {
                    const b = lines[1].split('|')
                    root.hasWifi     = b[0] === "1"
                    root.wifiEnabled = b[1] === "1"
                    root.wifiDevice  = b[2] || ""
                }
                // Pull a fresh wifi list whenever status refreshes.
                if (root.hasWifi && root.wifiEnabled && !wifiListProc.running) {
                    wifiListProc.running = true
                }
            }
        }
    }

    // ---- wifi list ----
    Process {
        id: wifiListProc
        command: ["bash", Quickshell.env("HOME") + "/.config/quickshell/bar/scripts/wifi-list.sh"]
        onStarted: root.wifiScanning = true
        onExited:  root.wifiScanning = false
        stdout: StdioCollector {
            id: wifiListOut
            waitForEnd: true
            onStreamFinished: {
                const lines = wifiListOut.text.split('\n').filter((l) => l.length > 0)
                const nets = []
                for (const line of lines) {
                    const p = line.split('|')
                    if (p.length < 5) continue
                    nets.push({
                        ssid:     p[0],
                        signal:   parseInt(p[1]) || 0,
                        security: p[2] || "--",
                        inUse:    p[3] === "1",
                        known:    p[4] === "1"
                    })
                }
                root.wifiNetworks = nets
            }
        }
    }

    function setWifiEnabled(on) {
        wifiRadioProc.command = ["nmcli", "radio", "wifi", on ? "on" : "off"]
        wifiRadioProc.running = false
        wifiRadioProc.running = true
    }
    Process {
        id: wifiRadioProc
        onExited: root.refresh()
    }

    function rescanWifi() {
        rescanProc.running = false
        rescanProc.running = true
    }
    Process {
        // Force a fresh scan, then re-list. The two steps run sequentially
        // because nmcli rescan returns immediately while the radio runs.
        // Sleep 1.2s as a pragmatic settle wait.
        id: rescanProc
        command: ["bash", "-c", "nmcli device wifi rescan >/dev/null 2>&1; sleep 1.2"]
        onExited: { if (!wifiListProc.running) wifiListProc.running = true }
    }

    function connectKnown(ssid) {
        wifiConnProc.command = ["bash", Quickshell.env("HOME") + "/.config/quickshell/bar/scripts/wifi-connect.sh", ssid]
        wifiConnProc.running = false
        wifiConnProc.running = true
    }
    function connectNew(ssid, pwd) {
        wifiConnProc.command = ["bash", Quickshell.env("HOME") + "/.config/quickshell/bar/scripts/wifi-connect.sh", ssid, pwd]
        wifiConnProc.running = false
        wifiConnProc.running = true
    }

    Process {
        id: wifiConnProc
        stderr: StdioCollector {
            id: wifiConnErr
            waitForEnd: true
        }
        onExited: (code, status) => {
            // Status 0 -> success.
            const ok = code === 0
            const msg = ok ? "" : (wifiConnErr.text || "连接失败").trim().split('\n').pop()
            root.wifiConnectStatus(ok, msg)
            root.refresh()
        }
    }

    function disconnectActive() {
        if (!root.ifname) return
        wifiDiscProc.command = ["nmcli", "device", "disconnect", root.ifname]
        wifiDiscProc.running = false
        wifiDiscProc.running = true
    }
    Process { id: wifiDiscProc; onExited: root.refresh() }

    // ---- bandwidth (fast) ----
    property real _prevRx: 0
    property real _prevTx: 0
    property real _prevSampleMs: 0

    Process {
        id: rateProc
        command: ["bash", Quickshell.env("HOME") + "/.config/quickshell/bar/scripts/network-rate.sh"]
        stdout: StdioCollector {
            id: rateOut
            waitForEnd: true
            onStreamFinished: {
                const parts = rateOut.text.trim().split(/\s+/)
                const rx = parseFloat(parts[0]) || 0
                const tx = parseFloat(parts[1]) || 0
                const now = Date.now()
                if (root._prevSampleMs > 0) {
                    const dt = (now - root._prevSampleMs) / 1000
                    if (dt > 0) {
                        root.rxRate = Math.max(0, (rx - root._prevRx) / dt)
                        root.txRate = Math.max(0, (tx - root._prevTx) / dt)
                    }
                }
                root._prevRx = rx
                root._prevTx = tx
                root._prevSampleMs = now
            }
        }
    }

    Timer {
        interval: 1500
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: { if (!rateProc.running) rateProc.running = true }
    }
    Timer {
        interval: 10 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
    Component.onCompleted: root.refresh()

    // ---- helper: human-readable bytes/sec ----
    function fmtBytes(b) {
        if (b < 1024)        return Math.round(b) + " B/s"
        if (b < 1024 * 1024) return (b / 1024).toFixed(1) + " KB/s"
        return (b / 1024 / 1024).toFixed(2) + " MB/s"
    }
}
