# Quickshell bar — Audio / Bluetooth / Wi-Fi popup expansion

Date: 2026-05-25

Extends the existing top-anchored Quickshell bar (`~/dotfiles/quickshell/bar/`)
with three popup-level capabilities so that day-to-day audio routing, Bluetooth
connection management and Wi-Fi switching no longer require external tools
(`pavucontrol`, `bluetuith`, `nm-connection-editor`).

## Goals

1. **Audio popup**: select default output sink and default input source from
   inside the popup, alongside the existing volume slider.
2. **Bluetooth popup**: toggle the Bluetooth radio, list paired devices,
   connect / disconnect from inside the popup. Pairing new devices stays in
   bluetuith.
3. **Network popup**: list Wi-Fi networks, connect to known networks
   one-click, connect to new networks with an inline password input.
   The Network pill is always visible if a Wi-Fi NIC exists, so a
   wireless-only machine can pick up Wi-Fi after boot without nmtui.

## Non-goals

- Bluetooth pairing of new devices in-popup (BlueZ Agent + PIN/passkey handling
  is intentionally left to bluetuith via the pill's left-click).
- 5GHz/2.4GHz band selection, Wi-Fi enterprise (802.1X) profile creation —
  fall back to `nm-connection-editor` (Network pill right-click).
- Per-application audio routing (a different surface from the default sink).
- Wired Ethernet management (already auto-handled by NetworkManager).

## Current state

`~/dotfiles/quickshell/bar/` is the in-flight Quickshell bar:

- `AudioCard.qml` — 280×56 single row (mute icon · slider · %); reads
  `Pipewire.defaultAudioSink`. No device list. No input source UI.
- `BluetoothCard.qml` — header + per-connected-device row with battery and
  a per-row **断开** button (already implemented). Powered state is read-only
  display; there is no in-popup way to toggle the radio or connect a paired
  device that is offline.
- `BluetoothData.qml` — `powered`, `connectedDevices[]`, `disconnect(mac)`,
  5s poll via `scripts/bluetooth-info.sh`.
- `NetworkCard.qml` — header (icon + ifname + IP + signal%) + bandwidth row.
  No Wi-Fi list. No interactivity.
- `NetworkData.qml` — `ifaceType`, `ifname`, `ipAddr`, `signalPct`, rates.
  No Wi-Fi enumeration, no connect/disconnect methods.
- `modules/Network.qml` pill — `visible: NetworkData.connected`; click opens
  `nm-connection-editor`; hover opens the popup.
- `shell.qml` popup surface — `keyboardFocus: WlrKeyboardFocus.None`, shared
  by every card. Hover-out closes the popup (`PopupState.close()`).
- `PopupState.qml` — open/close/keepOpen helpers per pill. No "pinned" flag.

Pipewire surfacing: `Quickshell.Services.Pipewire` exposes `Pipewire.nodes`
(ObjectModel of `PwNode`) plus `Pipewire.defaultAudioSink` /
`defaultAudioSource` and writable `preferredDefaultAudioSink` /
`preferredDefaultAudioSource` setters that under the hood call
`wpctl set-default`. `PwObjectTracker` keeps a node alive across graph
rebuilds — required for every node that the UI binds to.

## §1 — Audio popup

### Data sourcing (no new singleton)

Read from `Pipewire.nodes` directly inside `AudioCard.qml`:

- **Output devices**: `n.isSink && !n.isStream && (n.audio !== null)` —
  excludes application playback streams.
- **Input devices**: `!n.isSink && !n.isStream && (n.audio !== null)` and
  exclude monitor sources (heuristic: drop any node whose `name` ends with
  `.monitor` or contains `Monitor of `; `n.audio !== null` already drops
  most monitors but the heuristic guards against device-monitor pairs).

A node's display label is `n.nickname || n.description || n.name`.

A `PwObjectTracker` keeps both the `defaultAudioSink` / `defaultAudioSource`
and **every node referenced by the list rows** alive. Without this a graph
rebuild (USB plug / profile switch) invalidates the bound `PwNode` and the
UI silently goes blank.

### Switching default device

Row click → `Pipewire.preferredDefaultAudioSink = node` (or
`preferredDefaultAudioSource = node`). Quickshell propagates the change to
PipeWire; on success `defaultAudioSink` / `defaultAudioSource` updates and
the row's "current" mark moves.

### Layout

```
+--------------------------------------------+   width ≈ 340
| [spk-icon] [================] 35%          |   pad 16, slider 200
| ─────                                       |
| Output devices                             |   small caption
| [icon]  Built-in Speakers              ✓   |   row h 30
| [icon]  USB Headset                        |
| [icon]  HDMI Audio                         |
| ─────                                       |
| [mic-icon] [================] 70%          |
| Input devices                              |
| [icon]  Built-in Mic                   ✓   |
| [icon]  Headset Mic                        |
+--------------------------------------------+
```

- Per-row icon: a small `volume-up` / `microphone` glyph in
  `Theme.fgSurfaceVariant`; the "current" row is `Theme.primary`.
- "Current" marker: a check glyph (``) right-aligned, `Theme.primary`.
- Row hover: background `Theme.surfaceContainerHigh` with a 120ms color
  Behavior.
- Row click: triggers the setter; no confirmation, no toast.
- Empty input list (e.g. desktop with no mic): omit the entire input
  section including the input slider — `visible: inputs.length > 0`.
- Card `implicitHeight` is derived from `outputs.length + inputs.length`,
  not from the Repeater (see [[quickshell-qt611-repeater-sizing]] —
  Repeater contribution doesn't recompute for async models):
  `40 + 8 + outputs*30 + 24 + 40 + 8 + inputs*30 + 16` (constants may need
  one round of visual tuning).

### Input slider

Reuses the same `Slider.qml` component as the output slider; bound to
`Pipewire.defaultAudioSource.audio.volume` and `.muted`. Wheel scroll over
the slider is `±5%` (matches the existing output behaviour). The mic-icon
to the left of the slider toggles mute on click (symmetric with the
existing output mute-icon click).

## §2 — Bluetooth popup

### BluetoothData additions

```
property var pairedDevices: []   // [{mac, name, battery, connected}]
function setPowered(on: bool)    // bluetoothctl power on|off
function connectDevice(mac)      // bluetoothctl connect <mac>
// existing: powered, connectedDevices, disconnect(mac)
```

The existing `connectedDevices` property is **kept** so the pill's
"connected count" / "single-device battery" logic continues to work
without change. `pairedDevices` is a superset.

A `Process { id: powerProc }` and `Process { id: connProc }` are added,
both calling `root.refresh()` on `onExited` to mirror the disconnect
pattern.

### bluetooth-info.sh rewrite

Output schema (one record per line):

```
__POWER__ {yes|no}
<mac>|<alias>|<battery-int-or-empty>|<connected:0|1>
```

Implementation: union of `bluetoothctl devices Paired` and
`bluetoothctl devices Connected` (the latter is a subset; mark its MACs as
connected). UPower battery lookup is kept as-is. Devices reported by
neither command are not surfaced (avoids listing every device ever
discovered — the user wants "their" devices).

### BluetoothCard layout

```
+----------------------------------------+   width 320
| [bt-icon]  Bluetooth          [ ●━ ]   |   header + toggle (38h)
| ────                                    |
| • Sony WH-1000XM4   85%   [断开]       |   connected row
| • Logitech Mouse          [连接]       |   paired-but-not-connected
| • iPhone                  [连接]       |
+----------------------------------------+
```

- **Toggle**: Material-Y style pill toggle (a `Rectangle` 44×24 with
  inner thumb circle). `color` = `Theme.primary` when on,
  `Theme.surfaceContainerHigh` when off. Animates thumb position over
  180ms. Click → `BluetoothData.setPowered(!powered)`.
- **Header text**: drop the existing "已连接 N 个设备" string. The
  toggle's state and the device rows already communicate this.
- **Powered = false**: the device list is replaced by a single centered
  string "Bluetooth 已关闭"; the toggle remains operable.
- **Powered = true, pairedDevices empty**: list area shows a single
  centered hint "尚未配对设备 — 点击 pill 打开 bluetuith 进行配对".
- **Rows**: connected rows show `[断开]` (`Theme.error`-tinted, existing
  styling kept). Paired-not-connected rows show `[连接]`
  (`Theme.primary`-tinted, same button geometry). Battery cluster is
  visible only on connected rows where battery is reported.
- **Row click** (outside the button): no-op. Avoids the user accidentally
  triggering a connect/disconnect by hovering over the row.
- Card `implicitHeight` is derived from `pairedDevices.length`:
  `38 + 12 + max(1, n)*40 + 14`.

The pill (`modules/Bluetooth.qml`) is unchanged. Left-click still spawns
bluetuith; right-click still spawns blueman-manager. Both are the explicit
"do something the popup can't" escape hatches.

## §3 — Network popup (Wi-Fi)

### NetworkData additions

```
property bool   hasWifi:     false          // true if a wifi device exists
property bool   wifiEnabled: false          // nmcli radio wifi
property string wifiDevice:  ""             // e.g. "wlan0"
property var    wifiNetworks: []            // see schema below

function setWifiEnabled(on: bool)
function rescanWifi()
function connectKnown(ssid: string)
function connectNew(ssid: string, password: string)
                                            // returns void; result via
                                            // wifiConnectStatus signal
function disconnectActive()                 // disconnect current connection

signal wifiConnectStatus(success: bool, msg: string)
```

`wifiNetworks` entry:

```
{ ssid: string, signal: 0..100, security: string ("--"|"WPA2"|"WPA3"|...),
  inUse: bool, known: bool }
```

Internally: a third `Process` (`wifiListProc`) runs `wifi-list.sh` on the
existing slow timer (10s) plus on every connect/disconnect completion and
every explicit `rescanWifi()`. Methods `setWifiEnabled` / `connectKnown` /
`connectNew` / `disconnectActive` each get a dedicated `Process` to avoid
clobbering an in-flight one.

`connectNew`'s `Process` captures stderr too; on non-zero exit emit
`wifiConnectStatus(false, stderr.lastLine)`, else
`wifiConnectStatus(true, "")` followed by a `rescanWifi()`.

### Scripts

- `network-status.sh` — extend output to two pipe-separated lines:
  ```
  <type>|<ifname>|<ipv4>|<wifi-signal>
  <hasWifi:0|1>|<wifiEnabled:0|1>|<wifiDevice>
  ```
  Detect Wi-Fi NIC via `nmcli -t -f DEVICE,TYPE device | awk -F: '$2=="wifi"'`.
  `wifiEnabled` from `nmcli radio wifi`.

- `wifi-list.sh` (new):
  ```
  nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan no
  ```
  Then load known SSIDs via
  `nmcli -t -f NAME,TYPE connection show | awk -F: '$2=="802-11-wireless"'`.
  Dedup by SSID, prefer the strongest signal entry. Output one record per
  line: `<ssid>|<signal>|<security>|<inUse:0|1>|<known:0|1>`.
  Empty SSIDs (hidden networks) are dropped.

- `wifi-connect.sh <ssid> [<password>]` (new):
  - If `<ssid>` exists in `nmcli -t -f NAME connection show` → exec
    `nmcli con up id "<ssid>"`.
  - Else → exec `nmcli dev wifi connect "<ssid>" [password "<pwd>"]`.
  - Exit code propagates; stderr is forwarded for the QML side to surface.

### Network pill changes

- `visible:` from `NetworkData.connected` to
  `NetworkData.hasWifi || NetworkData.connected`.
- When disconnected and `hasWifi`: icon = wifi-slash (``), label =
  "未连接" in `Theme.fgSurfaceVariant`.
- Left-click: no longer launches `nm-connection-editor`. Click is a no-op
  (popup is hover-driven, already opens via hover).
- Right-click: launches `nm-connection-editor` (kept as the enterprise-Wi-Fi
  / advanced-routing escape hatch).

### NetworkCard layout

```
+--------------------------------------------+   width 360
| [icon] wlan0 / 未连接              66%     |   header (existing, adapted)
| 192.168.1.42                               |
| ↓ 1.2 MB/s   ↑ 30 KB/s                     |   bandwidth (existing)
| ────                                        |
| Wi-Fi                  [⟳ rescan]  [ ●━ ]  |   wifi section header
| ────                                        |
| ✓ HomeWifi      [lock] 88%   [断开]        |
| ★ OldOffice     [lock] 72%   [连接]        |
|   GuestWifi             65%   [连接]       |
|   NeighborWifi  [lock]  41%   [连接]       |
|     [password ____________] [√] [×]        |   inline password expansion
+--------------------------------------------+
```

- Header / bandwidth section is unchanged.
- Wi-Fi section is only `visible: NetworkData.hasWifi`.
- Toggle: same component as Bluetooth's. Click → `setWifiEnabled(!wifiEnabled)`.
- Rescan button: small glyph button next to the toggle; click →
  `rescanWifi()`. Rotates 360° while a scan is in-flight (`Behavior on
  rotation` driven by a `scanning: bool` derived from `wifiListProc.running`).
- Row icon: signal glyph by `signal` bucket (`<33`, `<66`, `≥66`). `inUse`
  rows show a leading check (``, primary), `known` rows show a
  leading star (``, primary-container). Lock glyph (``) when
  `security != "--"`.
- Row click rules:
  - `inUse` → `disconnectActive()` (no expansion).
  - `known && !inUse` → `connectKnown(ssid)`.
  - `!known && security == "--"` → `connectNew(ssid, "")`.
  - `!known && security != "--"` → expand inline password row.
- Inline password row: a `RowLayout` with a `TextInput` (echoMode:
  `Password`), `[√]` button (`Theme.primary`-tinted), `[×]` button
  (subtle). Only one row may be expanded at a time
  (`expandedSsid: string` state held by the card). Clicking a second
  unknown-secured row replaces `expandedSsid` immediately — the previous
  in-progress input is discarded silently (no confirmation).
- Enter in the TextInput = `[√]`; Esc = `[×]`.
- On `[√]`: call `connectNew(ssid, pwd)`. While in-flight: disable
  TextInput, show a small spinner. On `wifiConnectStatus(true,…)`: collapse
  the row, clear `expandedSsid`. On `wifiConnectStatus(false, msg)`: show
  the message in `Theme.error` below the input, keep the row open.

### Keyboard focus

The popup surface in `shell.qml` currently has
`keyboardFocus: WlrKeyboardFocus.None`. Change to
`WlrKeyboardFocus.OnDemand`: the surface only acquires keyboard focus when
the user clicks inside it. Other cards have no `TextInput`, so the change
is a no-op for them. When the user clicks elsewhere or closes the popup,
focus returns to the focused Hyprland client (compositor handles this).

### Pinned-popup mechanism

`PopupState.qml` gets:

```
property bool pinned: false
// close() becomes: if (!pinned) closeTimer.restart()
```

`NetworkCard` sets `PopupState.pinned = (expandedSsid !== "")` via a
`Binding`. The hover-exit `MouseArea` in `shell.qml` still calls
`PopupState.close()`, but `close()` is a no-op while pinned, so cursor
straying out of the popup during password entry does not dismiss it.
Cancel / Enter / connect-success all reset `expandedSsid`, which unpins.

ESC as a global popup-dismiss (closing via the keyboard) is **not** added
in this round — current popups are mouse-driven and adding a keyboard
shortcut should be a separate, deliberate decision.

## Cross-cutting

### Files touched

```
quickshell/bar/AudioCard.qml          rewrite (single row → two-section)
quickshell/bar/BluetoothCard.qml      add toggle + connect button
quickshell/bar/BluetoothData.qml      add pairedDevices + setPowered + connect
quickshell/bar/NetworkCard.qml        rewrite (add wifi section + password row)
quickshell/bar/NetworkData.qml        add wifi state + 4 methods + signal
quickshell/bar/PopupState.qml         add pinned flag
quickshell/bar/shell.qml              change keyboardFocus to OnDemand
quickshell/bar/modules/Network.qml    visible: hasWifi||connected; remove L-click
quickshell/bar/scripts/network-status.sh    extend output (add hasWifi line)
quickshell/bar/scripts/bluetooth-info.sh    union Paired+Connected
quickshell/bar/scripts/wifi-list.sh         NEW
quickshell/bar/scripts/wifi-connect.sh      NEW
```

### Theme additions

No new Theme tokens are required. The toggle uses `Theme.primary` /
`Theme.surfaceContainerHigh` / `Theme.fgSurface`. The check/star/lock
glyphs use the existing `Theme.glyphFont` + `styleName: "Solid"` (FA
Free Solid).

### Glyph codepoints (write via `\uXXXX` per [[write-tool-strips-fa-unicode]])

- `volume-up`        ``
- `microphone`       ``
- `check`            ``
- `star`             ``
- `lock`             ``
- `wifi-slash`       ``  (FA Free Solid only)
- `arrows-rotate`    ``  (rescan)
- `bluetooth-b`      ``  (already in use)
- existing wifi/signal/cog glyphs reused

### Validation plan

Quickshell on this box has no unit tests (per
[[quickshell-machine-gotchas]]). For each section:

1. `qs -c bar 2>/tmp/qs.log` — clean stderr (no `QML <Anonymous Object>:
   ReferenceError`, no `Cannot animate non-existent property`).
2. `hyprctl layers -j | jq '.[].layers[]|select(.namespace=="qs-bar-popup")'`
   — surface present and sized.
3. Manual hover each pill, screenshot via `grim`, Read the PNG, confirm
   layout matches the spec.
4. Functional probes:
   - Audio: switch sinks via popup; verify with `wpctl status` that
     `Default Configured Audio Sink` matches.
   - Bluetooth: toggle radio, watch `bluetoothctl show | grep Powered`.
     Connect a paired-offline device, watch `bluetoothctl info <mac>` flip
     to `Connected: yes`.
   - Wi-Fi: scan, connect to a known SSID, disconnect, connect to a new
     SSID with password. Watch `nmcli con show --active`.
5. Hover-out-of-popup probe (Wi-Fi password mode): expand a password row,
   move cursor 200px off the popup, confirm popup stays open. Press Esc,
   confirm it closes.
6. Multi-monitor probe deferred (the bar runs on a single screen; popup
   already screen-anchored via `popupScreenName`).

### Risk register

- **PwNode lifetime**: forgetting to track per-row nodes will silently
  break the list after a USB hotplug. Tracker membership must include
  every node bound by the UI.
- **bash `${}` in QML**: any script using `${var:-default}` must live in
  `scripts/`, not inline in QML (per [[quickshell-bar-migration]]).
- **Repeater-driven implicit height**: every card must derive size from
  the data length, not from the Repeater (per
  [[quickshell-qt611-repeater-sizing]]).
- **OnDemand focus stealing**: clicking the popup will pull focus from the
  focused client. On Hyprland this returns automatically when the cursor
  leaves the popup surface. If users report focus loss while merely
  hovering / clicking the existing cards, revisit — but per protocol,
  `OnDemand` requires a click, not hover, to grab focus.
- **wifi password failure UX**: a wrong password leaves the connection in
  `nmcli` saved but failing. `connectNew`'s error path should run
  `nmcli connection delete "<ssid>"` (best-effort, swallowing errors)
  before propagating the failure to QML, so a retry creates a fresh
  saved-connection rather than reusing the bad one.
- **Hidden SSIDs**: dropped from the list. If the user needs to connect
  to one, the right-click → nm-connection-editor escape hatch covers it.
- **SSIDs containing `|`**: `wifi-list.sh` uses `|` as a field separator
  but `nmcli -t` does not escape `|` inside fields. Risk is small (rare in
  the wild) but real; if it bites, switch the script to a NUL-separated
  output and parse with a record-aware split on the QML side.
- **FA glyph codepoints written via Write/Edit**: per
  [[write-tool-strips-fa-unicode]] always use `\uXXXX` escapes, never paste
  the raw glyph into QML.

## Out-of-scope follow-ups

- Per-app PipeWire stream routing (separate surface).
- BlueZ Agent in-popup (requires a long-running QML-side agent process and
  PIN entry UX).
- 802.1X / enterprise Wi-Fi auth flow.
- Bluetooth scanning + pairing in popup.
- ESC-to-close as a global popup shortcut.

## Linked memories

- [[quickshell-machine-gotchas]] — WlrLayershell, PwObjectTracker, FA glyphs
- [[quickshell-bar-migration]] — overall bar architecture
- [[quickshell-qt611-repeater-sizing]] — Repeater + positioner bugs
- [[write-tool-strips-fa-unicode]] — always use `\uXXXX` for FA glyphs
- [[qml-on-prefix-signal-collision]] — never name properties `on*`
