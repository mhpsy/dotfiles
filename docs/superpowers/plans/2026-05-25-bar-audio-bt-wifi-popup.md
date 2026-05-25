# Bar Audio / Bluetooth / Wi-Fi Popup Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Expand the Quickshell bar popups so default-sink/source selection (Audio), Bluetooth radio toggle + paired-device connect (Bluetooth), and Wi-Fi list + inline password connect (Network) all happen inside the popup — without leaving for `pavucontrol` / `bluetuith` / `nm-connection-editor`.

**Architecture:** Three feature areas built on a tiny shared base. Audio reads `Pipewire.nodes` directly (no new Singleton); Bluetooth and Network extend their existing `*Data.qml` singletons with new state and methods plus thin bash helpers under `scripts/`. A shared `PopupState.pinned` flag stops the hover-out close timer during multi-step interactions (Wi-Fi password entry), and the popup surface upgrades its `keyboardFocus` to `OnDemand` so the password `TextInput` can actually grab focus.

**Tech Stack:** Quickshell 0.3.0 on Qt 6.11.1, `Quickshell.Services.Pipewire`, `Quickshell.Io.Process` + `StdioCollector`, bash + `nmcli` + `bluetoothctl` + `wpctl`, `WlrLayershell` (Wayland layer-shell). No unit-test framework — validation is `qs -c bar`, `pgrep -x qs`, `hyprctl layers -j`, `grim`-and-Read.

**Spec:** `docs/superpowers/specs/2026-05-25-bar-audio-bt-wifi-popup-design.md`

**Repo layout note:** `~/.config/quickshell` is a symlink to `~/dotfiles/quickshell`, so edits under `~/dotfiles/quickshell/bar/` are picked up directly. All paths in this plan are written relative to `~/dotfiles/`.

**Pre-flight (do this once before Task 1):**

```bash
cd ~/dotfiles
git status                      # should show only the in-flight BluetoothCard/BluetoothData
git log --oneline -3            # spec commit should be at the top
```

There are existing uncommitted edits to `quickshell/bar/BluetoothCard.qml` and `quickshell/bar/BluetoothData.qml` (the "断开" button). These are the **baseline** — do NOT revert them. They are reflected in the spec and in the file states read for this plan. Stash them only if a clean rebase is needed; otherwise leave them and commit alongside the Bluetooth-phase changes.

**Verification helper (used repeatedly):**

```bash
# Restart qs in-place, capture stderr.
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 &
disown
sleep 1
pgrep -x qs && echo "qs up" || echo "qs FAILED — see /tmp/qs.log"
```

Watch `/tmp/qs.log` for `ReferenceError`, `Cannot animate non-existent property`, `is not a type`, `TypeError`. Clean output = QML parsed.

---

## Phase 0 — Shared infrastructure

### Task 1: Add `PopupState.pinned` flag

**Why:** Wi-Fi password entry (Task 11) needs the popup to stay open while the cursor strays. A single boolean read by `close()` gates the existing close timer with zero behaviour change for other cards.

**Files:**
- Modify: `quickshell/bar/PopupState.qml`

- [ ] **Step 1: Add `pinned` property and gate `close()`**

In `quickshell/bar/PopupState.qml`, add the property near the top of the `Singleton` body (right after `property string currentPopup: ""`):

```qml
    // When true, hover-out close() is a no-op. Cards set this during
    // multi-step interactions (e.g. NetworkCard password entry) so the
    // popup doesn't dismiss while the user moves the cursor off it.
    property bool pinned: false
```

Replace the existing `close()` function:

```qml
    function close()           { closeTimer.restart() }
```

with:

```qml
    function close()           { if (!root.pinned) closeTimer.restart() }
```

Leave all `closeXxx()` aliases as-is — they all delegate to `close()`.

- [ ] **Step 2: Reload and verify clean stderr**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 1
pgrep -x qs && tail -20 /tmp/qs.log
```

Expected: `qs up`. `/tmp/qs.log` contains no new errors (existing matugen INFO/DEBUG lines OK).

- [ ] **Step 3: Smoke-test hover behaviour unchanged**

Hover any pill (e.g. Audio). Popup opens. Move cursor away. Popup closes within ~250 ms. Behaviour identical to pre-change (because `pinned` defaults to false).

- [ ] **Step 4: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/PopupState.qml
git commit -m "popupstate: add pinned flag to suppress hover-out close

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 2: Change popup surface `keyboardFocus` to OnDemand

**Why:** Wi-Fi password `TextInput` (Task 11) cannot receive key events while the layer-shell surface advertises no keyboard interactivity. `OnDemand` only grabs focus on click — no card currently has a click+input handler, so other cards are unaffected.

**Files:**
- Modify: `quickshell/bar/shell.qml`

- [ ] **Step 1: Swap the keyboardFocus value**

In `quickshell/bar/shell.qml`, locate the **popup** `WlrLayershell` (the one with `namespace: "qs-bar-popup"`), and change:

```qml
        keyboardFocus: WlrKeyboardFocus.None
```

to:

```qml
        // OnDemand so NetworkCard's wifi password TextInput can grab focus
        // on click. No other card has a focusable input, so this is a no-op
        // for them — clicking those cards never demands focus.
        keyboardFocus: WlrKeyboardFocus.OnDemand
```

Do NOT change the bar surface's `keyboardFocus` (it remains `None`).

- [ ] **Step 2: Reload and verify clean stderr**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 1
pgrep -x qs && tail -20 /tmp/qs.log
```

Expected: `qs up`. No new errors.

- [ ] **Step 3: Focus-stealing smoke test**

Open a terminal (or any focused client). Hover the Audio pill so its popup opens. Click anywhere inside the popup (not on the slider — empty area is fine). Move cursor out; popup closes. The compositor should restore focus to the previously-focused client (Hyprland normally does). Verify the terminal can type again.

If focus does NOT auto-restore, note this in the commit message but do not revert — Task 11's cancel/Enter paths reset state and the issue is bounded to popup interactions.

- [ ] **Step 4: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/shell.qml
git commit -m "shell: popup surface keyboardFocus -> OnDemand

Required so NetworkCard's wifi password TextInput (upcoming) can
grab focus. Other cards have no focusable inputs, so OnDemand is
a no-op for them — focus is only acquired on explicit click.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Phase 1 — Bluetooth

### Task 3: Rewrite `bluetooth-info.sh` to emit paired ∪ connected

**Why:** `BluetoothCard` needs to render paired-but-not-connected devices alongside connected ones with a `[连接]` button. The current script only emits connected devices.

**Files:**
- Modify: `quickshell/bar/scripts/bluetooth-info.sh`

- [ ] **Step 1: Rewrite the script**

Replace the entire contents of `quickshell/bar/scripts/bluetooth-info.sh` with:

```bash
#!/usr/bin/env bash
# Dump bluetooth state for BluetoothData.qml.
#
# Emits every PAIRED device (a superset of connected). The 4th field
# is 1 if the device is currently connected, 0 otherwise — the popup
# uses this to choose between a [断开] and a [连接] button.
#
# Battery info comes from UPower first (what waybar uses — many headsets
# / mice expose battery via UPower's BLE GATT integration but NOT via
# bluetoothctl's "Battery Percentage" field, which is often 0/missing).
# bluetoothctl is the fallback.
#
# Format (one record per line):
#   __POWER__ {yes|no}
#   <mac>|<alias>|<battery-int-or-empty>|<connected:0|1>
set -u

powered=$(bluetoothctl show 2>/dev/null | awk '/Powered/{print $2; exit}')
echo "__POWER__ ${powered:-no}"

# Build a MAC -> percentage map from UPower's enumeration.
declare -A upmap
while read -r path; do
    [ -z "$path" ] && continue
    case "$path" in *DisplayDevice) continue ;; esac
    info=$(upower -i "$path" 2>/dev/null)
    serial=$(printf '%s' "$info" | grep -m1 -E '^\s*serial:'     | sed -E 's/^\s*serial:\s*//')
    pct=$(printf '%s'    "$info" | grep -m1 -E '^\s*percentage:' | sed -E 's/^\s*percentage:\s*//' | tr -d ' %')
    [ -z "$serial" ] && continue
    [ -z "$pct" ]    && continue
    key=$(printf '%s' "$serial" | tr 'a-f' 'A-F')
    upmap[$key]=$pct
done < <(upower -e 2>/dev/null)

# Build a connected-MAC set.
declare -A connmap
for mac in $(bluetoothctl devices Connected 2>/dev/null | awk '{print $2}'); do
    connmap["$mac"]=1
done

# Emit one record per PAIRED device.
for mac in $(bluetoothctl devices Paired 2>/dev/null | awk '{print $2}'); do
    info=$(bluetoothctl info "$mac" 2>/dev/null)
    name=$(printf '%s' "$info" | awk -F': ' '/Alias:/{print $2; exit}')
    macKey=$(printf '%s' "$mac" | tr 'a-f' 'A-F')
    bat="${upmap[$macKey]:-}"
    if [ -z "$bat" ]; then
        bat=$(printf '%s' "$info" | awk -F': ' '/Battery Percentage/{print $2; exit}' | grep -oE '[0-9]+' | head -1)
    fi
    conn=${connmap[$mac]:-0}
    echo "${mac}|${name:-Unknown}|${bat:-}|${conn}"
done
```

- [ ] **Step 2: Run standalone to verify output schema**

```bash
bash ~/dotfiles/quickshell/bar/scripts/bluetooth-info.sh
```

Expected: first line `__POWER__ yes` or `__POWER__ no`. Each subsequent line has exactly **4** pipe-separated fields. The 4th field is `0` or `1`. If you have at least one paired device, the output is non-empty after `__POWER__`.

- [ ] **Step 3: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/scripts/bluetooth-info.sh
git commit -m "bluetooth-info.sh: emit paired union with connected flag

Adds a 4th field per record (connected: 0|1) and includes paired-but-
disconnected devices in the output, so BluetoothCard can render a
[连接] button alongside the existing [断开] one.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 4: Extend `BluetoothData` with paired list + power/connect methods

**Files:**
- Modify: `quickshell/bar/BluetoothData.qml`

- [ ] **Step 1: Rewrite the file**

Replace the entire contents of `quickshell/bar/BluetoothData.qml` with:

```qml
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
// Battery comes from `bluetoothctl info <mac>` / UPower — only present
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
```

- [ ] **Step 2: Reload and verify clean stderr**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 1
pgrep -x qs && tail -30 /tmp/qs.log
```

Expected: `qs up`. No `ReferenceError`, no `Cannot assign` errors related to BluetoothData.

- [ ] **Step 3: Smoke-test the pill**

Look at the Bluetooth pill. If you have a connected device, it still shows its battery / count exactly as before (the derived `connectedDevices` keeps the pill logic working). Hover — the existing card still renders connected devices.

- [ ] **Step 4: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/BluetoothData.qml
git commit -m "bluetoothdata: add pairedDevices + setPowered + connectDevice

connectedDevices is now derived from pairedDevices.filter(d.connected),
so the pill's existing single-device-battery readout keeps working
without changes. Adds setPowered() and connectDevice() for the popup.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 5: Rewrite `BluetoothCard` with toggle + connect button + empty states

**Files:**
- Modify: `quickshell/bar/BluetoothCard.qml`

- [ ] **Step 1: Rewrite the file**

Replace the entire contents of `quickshell/bar/BluetoothCard.qml` with:

```qml
import QtQuick
import QtQuick.Layouts
import "."

// Paired devices popup. Each row shows name + battery (if reported) +
// a [断开] (if connected) or [连接] (if paired-offline) button. Header
// has a Material-Y toggle for the bluetooth radio. Pairing new devices
// stays in bluetuith (pill's left-click).
Item {
    id: card
    implicitWidth:  320

    // Card height is derived from the data, not the Repeater
    // (Quickshell/Qt6.11 Repeater-implicit-size defect — see
    // quickshell-qt611-repeater-sizing memory).
    readonly property int rowH: 40
    readonly property int rowSpacing: 6
    readonly property int n: BluetoothData.pairedDevices.length
    // 38 header + 12 gap + list area + 14 bottom padding
    // List area: powered=true && n>0 → n*40 + (n-1)*6
    //            powered=false || n==0 → single 28-height hint line
    readonly property int listH:
        (BluetoothData.powered && n > 0)
            ? (n * rowH + Math.max(0, n - 1) * rowSpacing)
            : 28
    implicitHeight: 38 + 12 + listH + 14

    ColumnLayout {
        id: col
        anchors {
            left:    parent.left
            right:   parent.right
            top:     parent.top
            margins: 14
        }
        spacing: 12

        // ---- header: icon + label + toggle ----
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                text:           ""          // bluetooth-b
                font.family:    Theme.glyphFont
                font.styleName: Theme.glyphStyle
                font.pixelSize: 18
                color:          BluetoothData.powered ? Theme.primary : Theme.fgSurfaceVariant
            }
            Text {
                Layout.fillWidth: true
                text:           "Bluetooth"
                color:          Theme.fgSurface
                font.family:    Theme.uiFont
                font.pixelSize: 14
                font.bold:      true
            }
            // ---- pill toggle (44x24) ----
            Rectangle {
                id: toggle
                Layout.preferredWidth:  44
                Layout.preferredHeight: 24
                radius: 12
                color:  BluetoothData.powered ? Theme.primary : Theme.surfaceContainerHigh
                Behavior on color { ColorAnimation { duration: 180 } }

                Rectangle {
                    id: thumb
                    width:  18
                    height: 18
                    radius: 9
                    color:  BluetoothData.powered ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
                    y: 3
                    x: BluetoothData.powered ? 23 : 3
                    Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 180 } }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    BluetoothData.setPowered(!BluetoothData.powered)
                }
            }
        }

        // ---- list area: rows OR empty-state hint ----
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: card.listH

            // ----- empty-state hint -----
            Text {
                visible:        !BluetoothData.powered || card.n === 0
                anchors.fill:   parent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment:   Text.AlignVCenter
                color:          Theme.fgSurfaceVariant
                font.family:    Theme.uiFont
                font.pixelSize: 12
                text:           !BluetoothData.powered
                                  ? "Bluetooth 已关闭"
                                  : "尚未配对设备 — 点击 pill 打开 bluetuith 进行配对"
                wrapMode:       Text.Wrap
            }

            // ----- paired-device rows -----
            ColumnLayout {
                visible:        BluetoothData.powered && card.n > 0
                anchors.fill:   parent
                spacing:        card.rowSpacing

                Repeater {
                    model: BluetoothData.pairedDevices
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: card.rowH
                        radius: 10
                        color:  Theme.surfaceContainerHigh

                        RowLayout {
                            anchors {
                                fill:        parent
                                leftMargin:  12
                                rightMargin: 12
                            }
                            spacing: 10

                            Text {
                                Layout.fillWidth: true
                                text:           modelData.name
                                color:          modelData.connected ? Theme.fgSurface : Theme.fgSurfaceVariant
                                font.family:    Theme.uiFont
                                font.pixelSize: 12
                                elide:          Text.ElideRight
                            }

                            // Battery cluster — only on connected rows that report it.
                            Item {
                                visible:        modelData.connected && modelData.battery !== null
                                implicitWidth:  batRow.implicitWidth
                                implicitHeight: batRow.implicitHeight
                                RowLayout {
                                    id: batRow
                                    anchors.centerIn: parent
                                    spacing: 4
                                    Text {
                                        text:           ""   // battery-full (FA Solid)
                                        font.family:    Theme.glyphFont
                                        font.styleName: Theme.glyphStyle
                                        font.pixelSize: 11
                                        color:          (modelData.battery !== null && modelData.battery < 20)
                                                          ? Theme.error
                                                          : Theme.fgSurfaceVariant
                                    }
                                    Text {
                                        text:           (modelData.battery ?? "?") + "%"
                                        color:          Theme.fgSurface
                                        font.family:    Theme.monoFont
                                        font.pixelSize: 11
                                    }
                                }
                            }

                            // Action button — disconnect (connected) / connect (paired-offline).
                            Rectangle {
                                id: actBtn
                                readonly property bool isDisc: modelData.connected
                                Layout.preferredWidth:  actTxt.implicitWidth + 18
                                Layout.preferredHeight: 24
                                radius: 8
                                color:  actMA.containsMouse
                                          ? (isDisc ? Theme.error : Theme.primary)
                                          : Theme.surface
                                Text {
                                    id: actTxt
                                    anchors.centerIn: parent
                                    text:           actBtn.isDisc ? "断开" : "连接"
                                    color:          actMA.containsMouse
                                                      ? Theme.surface
                                                      : (actBtn.isDisc ? Theme.error : Theme.primary)
                                    font.family:    Theme.uiFont
                                    font.pixelSize: 11
                                }
                                MouseArea {
                                    id: actMA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape:  Qt.PointingHandCursor
                                    onClicked: {
                                        if (actBtn.isDisc) BluetoothData.disconnect(modelData.mac)
                                        else               BluetoothData.connectDevice(modelData.mac)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
```

Note on glyphs: the bluetooth icon and battery icon are written as `\uXXXX` escapes per [[write-tool-strips-fa-unicode]] — never paste the raw glyph.

- [ ] **Step 2: Reload and verify clean stderr**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 1
pgrep -x qs && tail -30 /tmp/qs.log
```

Expected: `qs up`. No errors.

- [ ] **Step 3: Manual exercise**

  a. Hover the Bluetooth pill → popup opens with toggle + paired list (or empty hint if you have no paired devices).
  b. Click the toggle → `BluetoothData.powered` flips, list area swaps to "Bluetooth 已关闭" within ~1 s (script poll). Click again → flips back.
  c. If a paired device is offline, its row has `[连接]` (primary-tinted). Click it → after ~1-3 s its row should flip to `[断开]` + battery cluster (if reported).
  d. Click `[断开]` on a connected row → after ~1 s it flips back to `[连接]`.

  Cross-check from terminal:

  ```bash
  bluetoothctl show | grep Powered
  bluetoothctl info <mac> | grep -E 'Connected|Battery'
  ```

- [ ] **Step 4: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/BluetoothCard.qml
git commit -m "bluetoothcard: add power toggle + connect button + empty states

Replaces the connected-only list with paired-device rows that show
[断开] (connected) or [连接] (paired-offline). Adds a Material-Y
style power toggle in the header and two empty-state hints
(\"已关闭\" / \"尚未配对设备\"). Height derived from data length
per quickshell-qt611-repeater-sizing.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Phase 2 — Audio

### Task 6: Rewrite `AudioCard` with output + input device selection

**Files:**
- Modify: `quickshell/bar/AudioCard.qml`

- [ ] **Step 1: Rewrite the file**

Replace the entire contents of `quickshell/bar/AudioCard.qml` with:

```qml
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
        // Drop monitor-of-sink sources. Two heuristics — Pipewire is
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
    // list row) — without this a USB hotplug or profile switch can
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
                    text:           card.sinkMuted ? "" : ""   // volume-xmark / volume-high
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
            delegate: _DeviceRow {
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
                    text:           card.sourceMuted ? "" : ""   // microphone-slash / microphone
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
            delegate: _DeviceRow {
                required property var modelData
                node:       modelData
                isDefault:  card.source && card.source.id === modelData.id
                outputIcon: false
                onActivated: Pipewire.preferredDefaultAudioSource = modelData
            }
        }
    }

    // ---- one row: [icon] name ........ [check if default] ----
    component _DeviceRow: Rectangle {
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
                text:           row.outputIcon ? "" : ""   // volume-high / microphone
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
                text:           ""   // check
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
```

- [ ] **Step 2: Reload and verify clean stderr**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 1
pgrep -x qs && tail -30 /tmp/qs.log
```

Expected: `qs up`. No `Pipewire.nodes.values` undefined (the `.values` accessor on Quickshell `ObjectModel` returns a JS array — if a different accessor name is reported in stderr, swap accordingly; on this build it's `.values`).

If stderr shows `TypeError: Pipewire.nodes.values is undefined` or similar, fix it in one place — try `Pipewire.nodes` directly (it iterates) or `Object.values(Pipewire.nodes)` — and re-run this step.

- [ ] **Step 3: Manual exercise**

  a. Hover the Audio pill → popup opens; old single-row layout is gone, replaced with two sections (or one section if you have no mic).
  b. The currently-active output sink has `` (check) on its row and label in `Theme.fgSurface`. All other output rows are dimmer.
  c. Click another output row → check moves; `wpctl status | grep -A2 Sinks` shows the new `*` marker on the chosen sink within ~1 s.
  d. Same for the input section (if mics present).
  e. Drag the slider → volume changes; click the speaker / mic icon → mute toggles.

- [ ] **Step 4: USB hotplug probe (only if a USB audio device is available)**

Unplug and replug a USB audio device while the popup is open. The row should disappear and reappear; the existing rows should NOT go blank (PwObjectTracker handles lifetime). Skip this step if no USB audio device is on hand — note skip in commit.

- [ ] **Step 5: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/AudioCard.qml
git commit -m "audiocard: add output + input device selection lists

Replaces the single slider-only row with two sections: output slider +
sink list, input slider + source list. Switching default device uses
Pipewire.preferredDefault*. PwObjectTracker tracks every bound node so
graph rebuilds (USB hotplug, profile switch) do not invalidate rows.
Height derived from list lengths per quickshell-qt611-repeater-sizing.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Phase 3 — Wi-Fi

### Task 7: Extend `network-status.sh` with wifi capability line

**Files:**
- Modify: `quickshell/bar/scripts/network-status.sh`

- [ ] **Step 1: Rewrite the script**

Replace the entire contents of `quickshell/bar/scripts/network-status.sh` with:

```bash
#!/usr/bin/env bash
# Dump network status for NetworkData.qml.
#
# Output (two lines):
#   line 1: <type>|<ifname>|<ipv4>|<wifi-signal>
#   line 2: <hasWifi:0|1>|<wifiEnabled:0|1>|<wifiDevice>
#
# Empty <type> on line 1 when no device is in the "connected" state.
set -u

# ---- line 1: active connection ----
row=$(nmcli -t -f DEVICE,TYPE,STATE device status 2>/dev/null | awk -F: '$3=="connected" {print; exit}')
if [ -z "$row" ]; then
    echo "|||"
else
    dev=$(echo "$row" | cut -d: -f1)
    type=$(echo "$row" | cut -d: -f2)
    ip=$(ip -4 -o addr show "$dev" 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -1)
    sig=""
    if [ "$type" = "wifi" ]; then
        sig=$(nmcli -t -f IN-USE,SIGNAL device wifi list 2>/dev/null | awk -F: '$1=="*" {print $2; exit}')
    fi
    echo "${type}|${dev}|${ip:-}|${sig:-0}"
fi

# ---- line 2: wifi capability ----
wifiDev=$(nmcli -t -f DEVICE,TYPE device 2>/dev/null | awk -F: '$2=="wifi" {print $1; exit}')
hasWifi=0
[ -n "$wifiDev" ] && hasWifi=1
wifiEnabled=0
[ "$(nmcli radio wifi 2>/dev/null)" = "enabled" ] && wifiEnabled=1
echo "${hasWifi}|${wifiEnabled}|${wifiDev:-}"
```

- [ ] **Step 2: Run standalone to verify**

```bash
bash ~/dotfiles/quickshell/bar/scripts/network-status.sh
```

Expected: exactly **2** lines. Line 1 has 4 pipe-separated fields (possibly empty). Line 2 has 3 pipe-separated fields; first field is `0` or `1`; on a machine with a wifi card the third is e.g. `wlan0` / `wlp3s0`.

- [ ] **Step 3: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/scripts/network-status.sh
git commit -m "network-status.sh: append wifi-capability line

Second output line exposes hasWifi / wifiEnabled / wifiDevice so the
Network pill can always render (the wireless-only laptop case) and
NetworkCard can show / gate its wifi section.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 8: Create `wifi-list.sh`

**Files:**
- Create: `quickshell/bar/scripts/wifi-list.sh`

- [ ] **Step 1: Write the script**

Create `quickshell/bar/scripts/wifi-list.sh` with:

```bash
#!/usr/bin/env bash
# Enumerate visible wifi networks merged with known (saved) connections.
#
# Output: one record per line, pipe-separated:
#   <ssid>|<signal:0..100>|<security>|<inUse:0|1>|<known:0|1>
#
# - Hidden SSIDs (empty) are dropped.
# - When the same SSID appears multiple times (band / BSSID dup), the
#   strongest signal wins, in-use OR known is sticky.
# - SSIDs containing '|' are a known sharp edge — see spec risk register.
set -u

# Build a known-SSID set from saved 802-11-wireless connections.
declare -A known
while IFS=: read -r nm tp; do
    [ "$tp" = "802-11-wireless" ] || continue
    [ -z "$nm" ] && continue
    known["$nm"]=1
done < <(nmcli -t -f NAME,TYPE connection show 2>/dev/null)

# Accumulate per-SSID best entry.
declare -A bestSig
declare -A bestSec
declare -A bestUse

while IFS=: read -r use ssid sig sec; do
    [ -z "$ssid" ] && continue
    # IN-USE field is "*" when active, empty otherwise.
    inUse=0
    [ "$use" = "*" ] && inUse=1
    # Default security label.
    [ -z "$sec" ] && sec="--"
    # Pick best signal across duplicate rows.
    prev="${bestSig[$ssid]:-}"
    if [ -z "$prev" ] || [ "$sig" -gt "$prev" ]; then
        bestSig[$ssid]=$sig
        bestSec[$ssid]=$sec
    fi
    # in-use is sticky.
    if [ "${bestUse[$ssid]:-0}" -eq 0 ] && [ "$inUse" -eq 1 ]; then
        bestUse[$ssid]=1
    elif [ -z "${bestUse[$ssid]:-}" ]; then
        bestUse[$ssid]=0
    fi
done < <(nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan no 2>/dev/null)

# Emit. Sort: in-use first, then known, then signal desc.
for ssid in "${!bestSig[@]}"; do
    k=${known[$ssid]:-0}
    printf '%s|%s|%s|%s|%s\n' \
        "$ssid" "${bestSig[$ssid]}" "${bestSec[$ssid]}" "${bestUse[$ssid]:-0}" "$k"
done | sort -t'|' -k4,4nr -k5,5nr -k2,2nr
```

- [ ] **Step 2: chmod + run standalone**

```bash
chmod +x ~/dotfiles/quickshell/bar/scripts/wifi-list.sh
bash ~/dotfiles/quickshell/bar/scripts/wifi-list.sh
```

Expected: zero or more lines, each with **5** pipe-separated fields. The active SSID (if any) has field 4 = `1` and comes first. Known SSIDs have field 5 = `1`.

If output is empty but you know networks are visible (`nmcli device wifi list` shows them), check `nmcli radio wifi` — the script uses `--rescan no` deliberately (rescan is driven by `rescanWifi()` in Task 10).

- [ ] **Step 3: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/scripts/wifi-list.sh
git commit -m "wifi-list.sh: enumerate wifi networks merged with saved

Each record: ssid|signal|security|inUse|known. Dedups duplicate BSSIDs
by SSID picking strongest signal; merges with NM-saved connections to
mark known networks. Sorted in-use > known > signal desc.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 9: Create `wifi-connect.sh`

**Files:**
- Create: `quickshell/bar/scripts/wifi-connect.sh`

- [ ] **Step 1: Write the script**

Create `quickshell/bar/scripts/wifi-connect.sh` with:

```bash
#!/usr/bin/env bash
# Connect to a wifi network.
#
# Usage: wifi-connect.sh <ssid> [<password>]
#
# If <ssid> already exists as a saved connection name, bring it up.
# Otherwise run a fresh `nmcli dev wifi connect`. On failure with a
# password, delete the freshly-saved (likely broken) connection so a
# retry creates a clean one — nmcli persists even failed attempts.
#
# stdout / stderr are forwarded to the caller; exit code is nmcli's.
set -u

ssid=${1:-}
pwd=${2:-}

if [ -z "$ssid" ]; then
    echo "usage: $0 <ssid> [<password>]" >&2
    exit 2
fi

# Saved connection? Bring it up.
if nmcli -t -f NAME connection show 2>/dev/null | grep -Fxq "$ssid"; then
    exec nmcli con up id "$ssid"
fi

# Fresh connect.
if [ -n "$pwd" ]; then
    if ! nmcli dev wifi connect "$ssid" password "$pwd"; then
        # Wipe the broken saved connection so a retry is clean.
        nmcli connection delete "$ssid" >/dev/null 2>&1 || true
        exit 1
    fi
else
    nmcli dev wifi connect "$ssid"
fi
```

- [ ] **Step 2: chmod + smoke**

```bash
chmod +x ~/dotfiles/quickshell/bar/scripts/wifi-connect.sh
bash ~/dotfiles/quickshell/bar/scripts/wifi-connect.sh
# expected: usage error to stderr, exit 2
echo "exit=$?"
```

Expected: `usage: ... <ssid> [<password>]` on stderr, `exit=2`.

Do NOT yet test with a real SSID — defer that to Task 11's end-to-end check (avoids leaving stray saved connections from a script smoke).

- [ ] **Step 3: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/scripts/wifi-connect.sh
git commit -m "wifi-connect.sh: connect known SSID or pair fresh with password

If the SSID matches a saved connection name, brings it up; otherwise
runs nmcli dev wifi connect, deleting the freshly-saved connection on
failure so a retry creates a clean one.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 10: Extend `NetworkData` with wifi state + methods

**Files:**
- Modify: `quickshell/bar/NetworkData.qml`

- [ ] **Step 1: Rewrite the file**

Replace the entire contents of `quickshell/bar/NetworkData.qml` with:

```qml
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
//   wifiDevice   e.g. "wlan0" — empty if no wifi NIC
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
            // Status 0 → success.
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
```

- [ ] **Step 2: Reload and verify clean stderr**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 1
pgrep -x qs && tail -40 /tmp/qs.log
```

Expected: `qs up`. No `Cannot assign` errors. (The pill is unchanged at this point so visually nothing differs.)

- [ ] **Step 3: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/NetworkData.qml
git commit -m "networkdata: add wifi state + connect/disconnect/scan methods

Adds hasWifi / wifiEnabled / wifiDevice / wifiNetworks / wifiScanning,
plus setWifiEnabled / rescanWifi / connectKnown / connectNew /
disconnectActive and a wifiConnectStatus signal. Driven by the
new wifi-list.sh / wifi-connect.sh scripts.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 11: Rewrite `NetworkCard` with wifi section + inline password row

**Files:**
- Modify: `quickshell/bar/NetworkCard.qml`

- [ ] **Step 1: Rewrite the file**

Replace the entire contents of `quickshell/bar/NetworkCard.qml` with:

```qml
import QtQuick
import QtQuick.Layouts
import "."

// Network popup: existing header + bandwidth, plus a wifi section
// (toggle / rescan / per-SSID rows) with an inline password row that
// expands under any selected unknown-secured network. PopupState.pinned
// is set while the password row is open so hover-out doesn't dismiss.
Item {
    id: card
    implicitWidth:  360

    // SSID whose password row is currently expanded; "" = none.
    property string expandedSsid: ""
    property string lastError:    ""

    // Pin the popup while the password row is open.
    Binding {
        target:   PopupState
        property: "pinned"
        value:    card.expandedSsid !== ""
    }

    // React to connect result.
    Connections {
        target: NetworkData
        function onWifiConnectStatus(success, msg) {
            if (success) {
                card.expandedSsid = ""
                card.lastError    = ""
            } else {
                card.lastError = msg || "连接失败"
            }
        }
    }

    // ---- height derived from data ----
    readonly property int n: NetworkData.wifiNetworks.length
    readonly property int wifiSectionH:
        NetworkData.hasWifi
            ? (38 /*toggle row*/ + 12 + Math.max(1, n) * 36
               + (card.expandedSsid !== "" ? 48 /*pwd row*/
                  + (card.lastError !== "" ? 18 : 0) : 0)
               + 14 /*bottom*/)
            : 0
    implicitHeight:
        14 /*top*/
        + 44 /*header*/
        + (NetworkData.connected ? 22 /*ip*/ : 0)
        + (NetworkData.connected ? 22 /*bw*/ : 0)
        + (NetworkData.hasWifi ? 12 + wifiSectionH : 14)

    ColumnLayout {
        id: col
        anchors {
            left:    parent.left
            right:   parent.right
            top:     parent.top
            margins: 14
        }
        spacing: 8

        // ---- header ----
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                text: NetworkData.connected
                          ? (NetworkData.ifaceType === "wifi" ? "" : "")   // wifi / ethernet
                          : ""                                                   // wifi-slash
                font.family:    Theme.glyphFont
                font.styleName: Theme.glyphStyle
                font.pixelSize: 18
                color: NetworkData.connected ? Theme.primary : Theme.fgSurfaceVariant
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text:           NetworkData.connected ? NetworkData.ifname : "未连接"
                    color:          Theme.fgSurface
                    font.family:    Theme.uiFont
                    font.pixelSize: 13
                    font.bold:      true
                }
                Text {
                    visible:        NetworkData.connected
                    text:           NetworkData.ipAddr || "—"
                    color:          Theme.fgSurfaceVariant
                    font.family:    Theme.monoFont
                    font.pixelSize: 11
                }
            }
            Text {
                visible:        NetworkData.ifaceType === "wifi"
                text:           NetworkData.signalPct + "%"
                color:          Theme.fgSurfaceVariant
                font.family:    Theme.monoFont
                font.pixelSize: 12
            }
        }

        // ---- bandwidth ----
        RowLayout {
            visible: NetworkData.connected
            Layout.fillWidth: true
            Layout.topMargin: 4
            spacing: 16
            RowLayout {
                spacing: 6
                Text { text: ""; font.family: Theme.glyphFont; font.styleName: Theme.glyphStyle; font.pixelSize: 12; color: Theme.primary }   // arrow-down
                Text { text: NetworkData.fmtBytes(NetworkData.rxRate); color: Theme.fgSurface; font.family: Theme.monoFont; font.pixelSize: 12 }
            }
            RowLayout {
                spacing: 6
                Text { text: ""; font.family: Theme.glyphFont; font.styleName: Theme.glyphStyle; font.pixelSize: 12; color: Theme.tertiary }  // arrow-up
                Text { text: NetworkData.fmtBytes(NetworkData.txRate); color: Theme.fgSurface; font.family: Theme.monoFont; font.pixelSize: 12 }
            }
            Item { Layout.fillWidth: true }
        }

        // ====== WIFI SECTION ======
        Item {
            visible: NetworkData.hasWifi
            Layout.fillWidth: true
            Layout.topMargin: 8
            Layout.preferredHeight: 1
            Rectangle { anchors.fill: parent; color: Theme.surfaceContainerHigh }
        }

        // ---- wifi header: label + rescan + toggle ----
        RowLayout {
            visible: NetworkData.hasWifi
            Layout.fillWidth: true
            Layout.topMargin: 8
            spacing: 10
            Text {
                Layout.fillWidth: true
                text: "Wi-Fi"
                color: Theme.fgSurface
                font.family: Theme.uiFont
                font.pixelSize: 13
                font.bold: true
            }
            // Rescan button
            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 24
                radius: 8
                color: rescanMA.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                Text {
                    id: rescanGlyph
                    anchors.centerIn: parent
                    text: ""          // arrows-rotate
                    font.family: Theme.glyphFont
                    font.styleName: Theme.glyphStyle
                    font.pixelSize: 12
                    color: Theme.fgSurfaceVariant
                    rotation: NetworkData.wifiScanning ? 360 : 0
                    Behavior on rotation {
                        enabled: NetworkData.wifiScanning
                        NumberAnimation { duration: 800; loops: Animation.Infinite }
                    }
                }
                MouseArea {
                    id: rescanMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NetworkData.rescanWifi()
                }
            }
            // Toggle (same pattern as BluetoothCard)
            Rectangle {
                Layout.preferredWidth:  44
                Layout.preferredHeight: 24
                radius: 12
                color:  NetworkData.wifiEnabled ? Theme.primary : Theme.surfaceContainerHigh
                Behavior on color { ColorAnimation { duration: 180 } }
                Rectangle {
                    width: 18; height: 18; radius: 9
                    color: NetworkData.wifiEnabled ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
                    y: 3
                    x: NetworkData.wifiEnabled ? 23 : 3
                    Behavior on x     { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 180 } }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NetworkData.setWifiEnabled(!NetworkData.wifiEnabled)
                }
            }
        }

        // ---- wifi rows ----
        ColumnLayout {
            visible: NetworkData.hasWifi
            Layout.fillWidth: true
            spacing: 4

            Text {
                visible: NetworkData.wifiEnabled && card.n === 0
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment:   Text.AlignVCenter
                text: "未发现网络 — 点击刷新"
                color: Theme.fgSurfaceVariant
                font.family: Theme.uiFont
                font.pixelSize: 12
            }
            Text {
                visible: !NetworkData.wifiEnabled
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment:   Text.AlignVCenter
                text: "Wi-Fi 已关闭"
                color: Theme.fgSurfaceVariant
                font.family: Theme.uiFont
                font.pixelSize: 12
            }

            Repeater {
                model: NetworkData.wifiEnabled ? NetworkData.wifiNetworks : []
                delegate: ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 0

                    Rectangle {
                        id: netRow
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: 8
                        color: netMA.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                        Behavior on color { ColorAnimation { duration: 120 } }

                        readonly property bool secured: modelData.security !== "--"

                        RowLayout {
                            anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                            spacing: 8

                            // Leading status glyph
                            Text {
                                text: modelData.inUse ? ""            // check
                                      : modelData.known ? ""          // star
                                      : ""
                                font.family: Theme.glyphFont
                                font.styleName: Theme.glyphStyle
                                font.pixelSize: 11
                                color: modelData.inUse ? Theme.primary : Theme.fgPrimaryContainer
                                Layout.preferredWidth: 12
                            }

                            // Signal bucket icon
                            Text {
                                text: modelData.signal >= 66 ? ""     // wifi (3 bars)
                                    : modelData.signal >= 33 ? ""     // wifi-fair? (FA may differ)
                                                              : ""    // wifi-weak
                                font.family: Theme.glyphFont
                                font.styleName: Theme.glyphStyle
                                font.pixelSize: 12
                                color: Theme.fgSurfaceVariant
                            }

                            Text {
                                Layout.fillWidth: true
                                text: modelData.ssid
                                color: Theme.fgSurface
                                font.family: Theme.uiFont
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }

                            // Lock glyph for secured
                            Text {
                                visible: netRow.secured
                                text: ""                              // lock
                                font.family: Theme.glyphFont
                                font.styleName: Theme.glyphStyle
                                font.pixelSize: 11
                                color: Theme.fgSurfaceVariant
                            }

                            Text {
                                text: modelData.signal + "%"
                                color: Theme.fgSurfaceVariant
                                font.family: Theme.monoFont
                                font.pixelSize: 11
                                Layout.preferredWidth: 32
                                horizontalAlignment: Text.AlignRight
                            }
                        }

                        MouseArea {
                            id: netMA
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.inUse) {
                                    NetworkData.disconnectActive()
                                    return
                                }
                                if (modelData.known) {
                                    NetworkData.connectKnown(modelData.ssid)
                                    return
                                }
                                if (!netRow.secured) {
                                    NetworkData.connectNew(modelData.ssid, "")
                                    return
                                }
                                // Unknown + secured → expand password row
                                card.expandedSsid = modelData.ssid
                                card.lastError    = ""
                                pwdInput.text     = ""
                                pwdInput.forceActiveFocus()
                            }
                        }
                    }

                    // Inline password row (only under the expanded SSID)
                    Rectangle {
                        visible: card.expandedSsid === modelData.ssid
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        Layout.topMargin: 4
                        radius: 8
                        color: Theme.surfaceContainerHigh

                        RowLayout {
                            anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                            spacing: 8

                            Text {
                                text: ""                               // lock
                                font.family: Theme.glyphFont
                                font.styleName: Theme.glyphStyle
                                font.pixelSize: 12
                                color: Theme.fgSurfaceVariant
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                radius: 6
                                color: Theme.surface
                                TextInput {
                                    id: pwdInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.fgSurface
                                    font.family: Theme.uiFont
                                    font.pixelSize: 12
                                    echoMode: TextInput.Password
                                    selectByMouse: true
                                    onAccepted:    NetworkData.connectNew(modelData.ssid, text)
                                    Keys.onEscapePressed: { card.expandedSsid = ""; card.lastError = "" }
                                }
                            }
                            // confirm button
                            Rectangle {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 26
                                radius: 6
                                color: confMA.containsMouse ? Theme.primary : Theme.surface
                                Text {
                                    anchors.centerIn: parent
                                    text: ""                            // check
                                    font.family: Theme.glyphFont
                                    font.styleName: Theme.glyphStyle
                                    font.pixelSize: 12
                                    color: confMA.containsMouse ? Theme.surface : Theme.primary
                                }
                                MouseArea {
                                    id: confMA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: NetworkData.connectNew(modelData.ssid, pwdInput.text)
                                }
                            }
                            // cancel button
                            Rectangle {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 26
                                radius: 6
                                color: cancMA.containsMouse ? Theme.error : Theme.surface
                                Text {
                                    anchors.centerIn: parent
                                    text: ""                            // xmark
                                    font.family: Theme.glyphFont
                                    font.styleName: Theme.glyphStyle
                                    font.pixelSize: 12
                                    color: cancMA.containsMouse ? Theme.surface : Theme.fgSurfaceVariant
                                }
                                MouseArea {
                                    id: cancMA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { card.expandedSsid = ""; card.lastError = "" }
                                }
                            }
                        }
                    }

                    // Error line under password row
                    Text {
                        visible: card.expandedSsid === modelData.ssid && card.lastError !== ""
                        Layout.fillWidth: true
                        Layout.leftMargin: 30
                        Layout.topMargin: 2
                        text: card.lastError
                        color: Theme.error
                        font.family: Theme.uiFont
                        font.pixelSize: 11
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
    }
}
```

Notes on glyphs: Font Awesome 7 Free Solid is the source. The signal-bucket glyphs `` / `` may differ across FA versions — if they render as boxes after Task 11 step 2, swap to `` (any signal) for all three buckets and lose the bucket distinction; the percentage still reads next to the SSID.

- [ ] **Step 2: Reload and verify clean stderr**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 1
pgrep -x qs && tail -40 /tmp/qs.log
```

Expected: `qs up`. No `Cannot animate non-existent property`. No `expandedSsid is not defined`.

- [ ] **Step 3: Visual probe — connected machine, wifi up**

  a. Hover Network pill → popup opens. Header + bandwidth visible as before.
  b. Below: Wi-Fi header with toggle (on) and rescan icon. Network list shows the active SSID with leading check + percentage.
  c. Click another known SSID → its row's connect runs; after ~1-3 s the check moves to it.
  d. Click `[disconnect]` (active row, no expansion) → `NetworkData.disconnectActive()` runs; the active row's check disappears.
  e. Click the rescan icon → glyph spins for ~1 s, list refreshes.

- [ ] **Step 4: Password expansion probe**

  a. Click an unknown secured SSID → inline password row expands under it; TextInput gets focus (cursor blinks); typed characters render as dots.
  b. Move cursor 200 px off the popup. Popup STAYS OPEN (pinned). Move back — still open. Cursor leaves and re-enters freely.
  c. Press Esc → password row collapses, `pinned` clears; popup closes on next hover-out.
  d. Re-expand. Type a deliberately wrong password. Press Enter. After ~2-5 s an error line appears in `Theme.error` ("Secrets were required, but not provided" or similar). Popup still pinned; row still expanded.
  e. Click the X cancel → row collapses, error clears, pinned clears.

- [ ] **Step 5: Cross-section probe**

While password row is expanded, hover another pill — does the popup blob morph to that pill or stay pinned? Expected: pinned only blocks `close()` — `openXxx()` is not gated, so morphing to another popup IS allowed. If this surprises you, file it as a follow-up; do not fix in this round (the deliberate scope-fence: pinned guards hover-out close only).

- [ ] **Step 6: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/NetworkCard.qml
git commit -m "networkcard: wifi list + inline password row

Extends the network popup with a Wi-Fi section: toggle, rescan, per-SSID
rows with click-to-connect (active → disconnect, known → up, secured-
new → expand password row). The password row pins the popup via
PopupState.pinned so hover-out doesn't dismiss while typing. Error
surface for failed connects via NetworkData.wifiConnectStatus.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

### Task 12: Update Network pill (always visible if hasWifi; click change)

**Files:**
- Modify: `quickshell/bar/modules/Network.qml`

- [ ] **Step 1: Rewrite the file**

Replace the entire contents of `quickshell/bar/modules/Network.qml` with:

```qml
import QtQuick
import Quickshell.Io
import ".."

// Network pill — reads from NetworkData singleton. Visible whenever a
// wifi NIC exists OR a connection is up (so a wireless-only laptop
// shows the pill at boot before any SSID is selected). Left click is a
// no-op (popup is hover-driven); right click opens nm-connection-editor
// as the enterprise / 802.1X escape hatch.
Rectangle {
    id: root
    readonly property bool active: PopupState.networkOpen

    visible: NetworkData.hasWifi || NetworkData.connected
    radius:  Theme.radius
    color:   active ? Theme.primary : Theme.surfaceContainerHigh
    implicitWidth:  visible ? row.implicitWidth + 2 * Theme.pad : 0
    implicitHeight: Theme.pillHeight
    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutQuad } }

    readonly property string iconChar:
          !NetworkData.connected                ? ""   // wifi-slash
        : NetworkData.ifaceType === "ethernet"  ? ""   // ethernet
        : NetworkData.signalPct > 66            ? ""
        : NetworkData.signalPct > 33            ? ""
                                                : ""

    readonly property string label:
        NetworkData.connected
            ? NetworkData.fmtBytes(NetworkData.rxRate)
            : "未连接"

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text:           root.iconChar
            font.family:    Theme.glyphFont
            font.styleName: Theme.glyphStyle
            font.pixelSize: Theme.textSize
            color:          root.active ? Theme.fgPrimaryContainer
                                        : (NetworkData.connected ? Theme.fgSurface : Theme.fgSurfaceVariant)
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text:           root.label
            color:          root.active ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
            font.family:    NetworkData.connected ? Theme.monoFont : Theme.uiFont
            font.pixelSize: Theme.glyphSize
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onEntered: PopupState.openNetwork()
        onExited:  PopupState.closeNetwork()
        onClicked: (e) => {
            if (e.button === Qt.RightButton) {
                editorProc.command = ["bash", "-c", "nm-connection-editor &"]
                editorProc.running = false
                editorProc.running = true
            }
            // Left click: no-op — popup is already open via hover.
        }
    }
    Process { id: editorProc }

    function reportAnchor() { PopupState.networkAnchorX = mapToItem(null, width / 2, 0).x }
    onXChanged:            reportAnchor()
    onWidthChanged:        reportAnchor()
    Component.onCompleted: reportAnchor()
}
```

- [ ] **Step 2: Reload and verify clean stderr**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 1
pgrep -x qs && tail -20 /tmp/qs.log
```

Expected: `qs up`. No errors.

- [ ] **Step 3: Visibility probes**

  a. On this machine (wired): pill should still show the existing icon + bandwidth as before — `hasWifi||connected` is true via `connected`.
  b. Right-click the pill → `nm-connection-editor` window opens. Close it.
  c. Left-click the pill → no `nm-connection-editor` launch. Popup remains via hover.
  d. (Optional, on the wireless-only laptop): bring wifi up then down via the popup toggle. Pill stays visible throughout — when wifi is off, label is "未连接" with wifi-slash icon.

- [ ] **Step 4: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/modules/Network.qml
git commit -m "modules/network: always-visible pill + right-click for nm-editor

visible: hasWifi||connected so a wireless-only machine sees the pill at
boot before any SSID is picked. Left click is a no-op (popup is
hover-driven); right click is the nm-connection-editor escape hatch
for 802.1X / enterprise wifi setup the in-popup flow doesn't cover.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Wrap-up

### Task 13: Full integration pass

**Files:** none (verification only)

- [ ] **Step 1: Clean restart + log sweep**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 2
pgrep -x qs && grep -iE 'error|warning|undefined|reference' /tmp/qs.log | head -20
```

Expected: `qs up`. Either no matches, or only known-benign matugen / Qt-version notices.

- [ ] **Step 2: Sweep every pill**

For each of: Audio, Bluetooth, Network — hover → popup opens → verify layout and interactive behaviours from the per-task probes still work. Confirm there is no visible regression on the other (unrelated) popups: Weather, Word, Brightness, Updates, System, Caffeine, Workspace, Clock, Date, Notification, Exit, Window, Media, Usage.

- [ ] **Step 3: Hyprland layer probe**

```bash
hyprctl layers -j | jq '.[].levels."2"[]?|select(.namespace|startswith("qs-bar"))|{namespace, w, h}'
```

Expected: a `qs-bar` entry (the bar) and a `qs-bar-popup` entry (the popup surface). Both have sane `w`/`h` (bar height = 36; popup surface height = 800 as bound to `maxH`).

- [ ] **Step 4: `git status` sanity**

```bash
cd ~/dotfiles
git status
git log --oneline -15
```

Expected: working tree clean. Recent commits in order: PopupState, shell, bluetooth-info, BluetoothData, BluetoothCard, AudioCard, network-status, wifi-list, wifi-connect, NetworkData, NetworkCard, modules/Network — twelve in total. No stray uncommitted files.

- [ ] **Step 5: Update memory if anything surprising came up**

If during implementation you hit a Quickshell quirk not in [[quickshell-machine-gotchas]], add it. Particular candidates: the `Pipewire.nodes` accessor shape (`.values` vs raw), `keyboardFocus: OnDemand` focus-restoration behaviour, FA glyph substitutions made in Task 11/12.

This step is OPTIONAL — only do it if you actually have a new insight. Do not record routine successes.

---

## Files touched summary

| Path | Action |
|---|---|
| `quickshell/bar/PopupState.qml` | modify (add pinned) |
| `quickshell/bar/shell.qml` | modify (keyboardFocus → OnDemand) |
| `quickshell/bar/scripts/bluetooth-info.sh` | rewrite |
| `quickshell/bar/BluetoothData.qml` | rewrite |
| `quickshell/bar/BluetoothCard.qml` | rewrite |
| `quickshell/bar/AudioCard.qml` | rewrite |
| `quickshell/bar/scripts/network-status.sh` | rewrite |
| `quickshell/bar/scripts/wifi-list.sh` | create |
| `quickshell/bar/scripts/wifi-connect.sh` | create |
| `quickshell/bar/NetworkData.qml` | rewrite |
| `quickshell/bar/NetworkCard.qml` | rewrite |
| `quickshell/bar/modules/Network.qml` | rewrite |

12 commits, one per task. Each task is independently testable; Phase 0 (Tasks 1-2) is a no-op behaviourally and can ship on its own.
