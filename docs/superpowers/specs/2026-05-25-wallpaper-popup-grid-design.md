# Wallpaper popup: thumbnail grid + random switcher

Date: 2026-05-25

Replaces the existing single-click-launch-waypaper pill with a hover
popup that shows a scrollable thumbnail grid of available wallpapers,
plus a random-switcher button and an escape-hatch button that still
launches the full waypaper GUI.

## Goals

1. **In-place wallpaper picking**: hover the pill → see all wallpapers
   in a grid → click a thumbnail → wallpaper switches without ever
   leaving the bar surface.
2. **One-click random**: a 🎲 button in the popup header, plus the pill's
   right-click, both call `waypaper --random`.
3. **Backend unchanged**: keep the existing matugen-driven theme refresh
   flow. Switching MUST go through `waypaper` CLI so its `post_command`
   (`~/.config/waybar/wallpaper-post.sh`) runs and matugen regenerates
   `colors.json`, which the Quickshell `Theme` Singleton already watches.
4. **Scales with collection size**: the grid scrolls — the current 15
   wallpapers fit in one screen, but a future 50+ collection still
   works without redesigning the popup.

## Non-goals

- Adding / removing / renaming wallpapers from the popup (use the file
  manager or waypaper GUI).
- Per-monitor different wallpapers (waypaper already supports this via
  `--monitor`; the popup applies to all monitors via the existing
  `monitors = All` config).
- Live preview / hover-cycle (deliberately rejected at brainstorming —
  matugen runs on every switch, so 1-2s carousel would peak CPU and
  thrash the theme).
- Video wallpapers (`mpvpaper` backend exists in waypaper config but
  this popup is image-only — the source enumeration globs `.jpg/.jpeg/
  .png/.webp`).

## Current state

- Wallpaper backend: `swww-daemon` running. Wallpapers live under
  `~/.config/hypr/wallpapers/` (symlinked from `~/dotfiles/hypr/wallpapers/`).
  Currently 15 images.
- `~/.config/waypaper/config.ini` holds the active wallpaper path
  (`wallpaper = ...`), the backend (`backend = swww`), and the
  `post_command = ~/.config/waybar/wallpaper-post.sh $wallpaper`.
- `wallpaper-post.sh` runs `matugen image <path>` which rewrites
  `~/.config/quickshell/colors.json`. `Theme.qml` already watches that
  file via `FileView` + 2s safety reload, so every bar / popup recolours
  automatically — no extra plumbing needed from this work.
- `quickshell/bar/modules/Wallpaper.qml` exists today as a simple
  click-to-spawn pill (no popup). It will be reworked to drive a popup.

## §1 — Architecture

Five files touched:

| Path | Action |
|---|---|
| `quickshell/bar/WallpaperData.qml` | **create** — Singleton, wallpaper list + current + setter/random methods |
| `quickshell/bar/WallpaperCard.qml` | **create** — popup with header + scrollable grid |
| `quickshell/bar/scripts/wallpaper-list.sh` | **create** — image enumeration helper |
| `quickshell/bar/modules/Wallpaper.qml` | **modify** — hover opens popup, drop click-launch, add right-click → random |
| `quickshell/bar/PopupState.qml` | **modify** — add wallpaper anchor / cardW / cardH / open/close / `wallpaperOpen` probe |
| `quickshell/bar/shell.qml` | **modify** — instantiate `WallpaperCard` in popup blob with the standard Binding wiring |

## §2 — Data flow

### Enumeration

`scripts/wallpaper-list.sh` — one record per line, full absolute path:

```bash
#!/usr/bin/env bash
# List image wallpapers under ~/.config/hypr/wallpapers/.
# One full path per line, sorted lexicographically.
set -u
dir="${1:-$HOME/.config/hypr/wallpapers}"
find "$dir" -maxdepth 1 -type f \
    -iregex '.*\.\(jpg\|jpeg\|png\|webp\)$' 2>/dev/null | sort
```

`WallpaperData.refresh()` runs this on:
- `Component.onCompleted`
- popup `openWallpaper()` (catches new files added without a manual restart)
- `onExited` of `setWallpaper` and `randomWallpaper` processes (refresh
  the `current` indicator after a switch)

The script is fast (~1 ms for 15 files); polling on popup-open is
acceptable. No inotify, no Timer.

### Current wallpaper

Read from `~/.config/waypaper/config.ini` via a small awk one-liner:

```bash
awk -F= '/^wallpaper[[:space:]]*=/ {sub(/^[[:space:]]+/,"",$2); print $2; exit}' \
    ~/.config/waypaper/config.ini
```

Combined with the list enumeration so one shell call returns both —
adapt the script:

```bash
#!/usr/bin/env bash
# Output:
#   line 1: <current-wallpaper-absolute-path>   (empty if unknown)
#   lines 2+: <wallpaper-path>                  (one per line)
set -u
dir="${1:-$HOME/.config/hypr/wallpapers}"

cur=$(awk -F= '/^wallpaper[[:space:]]*=/ {sub(/^[[:space:]]+/,"",$2); print $2; exit}' \
    "$HOME/.config/waypaper/config.ini" 2>/dev/null)
# Expand leading ~
case "$cur" in "~/"*) cur="$HOME/${cur#\~/}";; esac
echo "$cur"

find "$dir" -maxdepth 1 -type f \
    -iregex '.*\.\(jpg\|jpeg\|png\|webp\)$' 2>/dev/null | sort
```

`WallpaperData.qml` parses the StdioCollector text:

```qml
property string current: ""
property var    wallpapers: []     // [{path, name}]

// in onStreamFinished:
const lines = listOut.text.split('\n').filter((l) => l.length > 0)
if (lines.length === 0) return
root.current = lines[0]
const wps = []
for (let i = 1; i < lines.length; i++) {
    const p = lines[i]
    const slash = p.lastIndexOf('/')
    wps.push({ path: p, name: slash >= 0 ? p.substring(slash + 1) : p })
}
root.wallpapers = wps
```

### Switching

```qml
function setWallpaper(path) {
    setProc.command = ["waypaper", "--wallpaper", path]
    setProc.running = false
    setProc.running = true
}
function randomWallpaper() {
    setProc.command = ["waypaper", "--random"]
    setProc.running = false
    setProc.running = true
}
Process {
    id: setProc
    onExited: root.refresh()      // re-read current after ~ms
}
```

Both methods reuse one Process (mutually exclusive UI actions).
`refresh()` re-runs the list script which re-reads `config.ini`.

Matugen's `colors.json` write happens after `setProc` exits (waypaper
runs post_command synchronously). The Theme singleton's FileView watcher
auto-updates colours — no manual plumbing here.

### Hover popup semantics

Standard PopupState pattern, identical to Audio / Bluetooth / Network:

- `Wallpaper` pill: `onEntered: PopupState.openWallpaper()`,
  `onExited: PopupState.closeWallpaper()`.
- `WallpaperCard` MouseArea (covering the whole card) has
  `onEntered: PopupState.keepOpen()`, `onExited: PopupState.close()`.

No `pinned` usage — there is no multi-step interaction that needs the
popup to stay open against hover-out.

## §3 — Popup UI

### Layout

```
+----------------------------------------------+   width 488, height ≈ 382
| 壁纸 (15)              [🎲]  [📂]            |   header 38h
| ────────────────────────────────────         |   1px divider
| [thumb] [thumb] [thumb] [thumb]              |
| [thumb] [thumb] [thumb] [thumb]              |   ScrollView, 4 rows visible
| [thumb] [thumb] [thumb] [thumb]              |   (overflow → vertical scroll)
| [thumb] [thumb] [thumb] ......               |
+----------------------------------------------+
```

### Sizing

- `implicitWidth: 488`. Computed: `4*110 thumbs + 3*8 col gap + 2*16 margins = 488`.
- `implicitHeight: 14 /*top*/ + 38 /*header*/ + 12 /*gap*/ + 304 /*scroll*/ + 14 /*bottom*/ = 382`.
- ScrollView fixed at `304 = 4*70 + 3*8`. Always show 4 rows; vertical
  scroll on overflow.

### Header row (38 px high, two right-aligned buttons + flex-fill title)

- Title `壁纸 (${wallpapers.length})` — left-aligned, `Theme.fgSurface`,
  `Theme.uiFont` 14px bold; takes `Layout.fillWidth: true`.
- Random button: 36×28 Rectangle, radius 8, transparent → `Theme.surfaceContainerHigh`
  on hover; centered FA `` (dice). Click → `WallpaperData.randomWallpaper()`.
- GUI button: 36×28 Rectangle, FA `` (folder-open). Click → spawn
  `waypaper &` via a local Process; popup closes naturally on hover-out.

### Thumbnail tile

Component `Tile` inside the card:

```qml
Rectangle {
    width:  110
    height: 70
    radius: 8
    clip:   true
    color:  Theme.surface  // shows briefly while Image loads
    border.width: isCurrent ? 2 : (hovered ? 2 : 0)
    border.color: isCurrent ? Theme.primary : Theme.fgSurfaceVariant

    Image {
        anchors.fill:  parent
        source:        "file://" + modelData.path
        sourceSize.width: 220       // limit decoded pixels
        fillMode:      Image.PreserveAspectCrop
        asynchronous:  true
        cache:         true
    }

    // Current indicator
    Rectangle {
        visible: isCurrent
        anchors { right: parent.right; bottom: parent.bottom; margins: 4 }
        width: 18; height: 18; radius: 9
        color: Theme.primary
        Text {
            anchors.centerIn: parent
            text: ""
            font.family: Theme.glyphFont
            font.styleName: Theme.glyphStyle
            font.pixelSize: 10
            color: Theme.surface
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        onClicked:    WallpaperData.setWallpaper(modelData.path)
        onEntered:    tile.hovered = true
        onExited:     tile.hovered = false
    }
}
```

`isCurrent` is computed as `WallpaperData.current === modelData.path`.

### Grid + ScrollView

Quickshell ships `QtQuick.Controls` ScrollView. Wrap a GridLayout in
the ScrollView; set `contentWidth` so it doesn't horizontally clip:

```qml
ScrollView {
    Layout.fillWidth: true
    Layout.preferredHeight: 304
    clip: true
    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
    ScrollBar.vertical.policy:   ScrollBar.AsNeeded

    GridLayout {
        columns: 4
        columnSpacing: 8
        rowSpacing: 8
        Repeater {
            model: WallpaperData.wallpapers
            delegate: Tile {
                required property var modelData
                readonly property bool isCurrent:
                    WallpaperData.current === modelData.path
            }
        }
    }
}
```

`columnSpacing`/`rowSpacing` 8 px; ScrollView's internal padding adds a
small right-side gutter for the bar — acceptable.

### Pill (modules/Wallpaper.qml) changes

- Add anchor binding (`reportAnchor` + `PopupState.wallpaperAnchorX`).
- `MouseArea`:
  - `onEntered: PopupState.openWallpaper()`
  - `onExited:  PopupState.closeWallpaper()`
  - `acceptedButtons: Qt.RightButton`. Left-click no-op (popup is
    hover-driven, and clicking inside the pill while popup is open
    would steal focus/close it).
  - Right-click → `WallpaperData.randomWallpaper()` (quick action, no
    need to enter popup).
- Drop the old `launchProc` that spawned waypaper on click — the popup
  GUI button replaces it.
- Pill base color follows the rest of the bar: `active ? Theme.primary :
  Theme.surfaceContainerHigh` where `active = PopupState.wallpaperOpen`
  (replaces the current hover-changes-color logic that only worked
  because there was no popup before).
- Pill keeps the existing FA image icon (``).

### PopupState additions

Mirror the existing per-popup quartet:

```qml
property real wallpaperAnchorX: 0
property real wallpaperCardW:   0
property real wallpaperCardH:   0
readonly property bool wallpaperOpen: currentPopup === "wallpaper"

function openWallpaper() {
    _open("wallpaper",
          () => root.wallpaperAnchorX,
          () => root.wallpaperCardW,
          () => root.wallpaperCardH)
}
function closeWallpaper() { close() }
```

### shell.qml additions

A new `WallpaperCard` in the popup blob with the same template as the
existing cards (binding `wallpaperCardW`/`wallpaperCardH` to
implicitWidth/Height, the standard topMargin slide-in animation tied to
`blob.openness`, and the `PopupState.currentPopup === "wallpaper"`
visibility gate).

## Cross-cutting

### Files touched summary

```
quickshell/bar/WallpaperData.qml              create
quickshell/bar/WallpaperCard.qml              create
quickshell/bar/scripts/wallpaper-list.sh      create
quickshell/bar/modules/Wallpaper.qml          modify (rewrite — small file)
quickshell/bar/PopupState.qml                 modify (insert 4 lines of properties + 2 funcs)
quickshell/bar/Bar.qml                        unchanged (Wallpaper pill already in place)
quickshell/bar/shell.qml                      modify (add WallpaperCard + 2 Bindings)
```

### FA glyph codepoints (use `\uXXXX` escapes — see [[write-tool-strips-fa-unicode]])

- `` — image (pill icon, already in modules/Wallpaper.qml)
- `` — dice (random button)
- `` — folder-open (GUI button)
- `` — check (current-wallpaper indicator)

### Theme tokens

No new tokens. Uses:
`Theme.primary`, `Theme.fgSurface`, `Theme.fgSurfaceVariant`, `Theme.surface`,
`Theme.surfaceContainerHigh`, `Theme.glyphFont`, `Theme.glyphStyle`,
`Theme.uiFont`, `Theme.radius`, `Theme.pad`.

### Validation plan

Per [[quickshell-machine-gotchas]]:
1. `qs -c bar 2>/tmp/qs.log` clean (no Repeater / Binding loop errors).
2. `hyprctl layers -j | jq '.[].levels."2"[]?|select(.namespace=="qs-bar-popup")|{w,h}'`
   — popup surface present and stable.
3. `grim` the bar + Read PNG: confirm pill in place, identical glyph.
4. Manual: hover pill → grid appears with all wallpapers. Click a tile
   → wallpaper changes (visible on desktop), matugen runs (Theme colours
   shift after `colors.json` is rewritten — should be visible within a
   second), and the check indicator moves to the new tile within ~500 ms
   (one `refresh()` cycle).
5. Click 🎲 → wallpaper changes to a random different one; check moves.
6. Right-click pill (popup closed) → same random action.
7. Click 📂 → `waypaper` GUI opens.
8. Add a new image to `~/.config/hypr/wallpapers/`, close + re-open
   popup → new tile appears.
9. Add 30+ dummy images (or symlink the same file 30 times); confirm
   grid scrolls and click + visual stays responsive.

### Risk register

- **`asynchronous: true` image loading on first popup open**: 15
  parallel JPEG decodes can briefly spike CPU. `sourceSize.width: 220`
  caps decoded pixels to ~220×~140 = 31 K px per image (vs. 1080p =
  2 M px), so it's small. If users add 4K source PNGs the disk read
  dominates anyway — acceptable.
- **`file://` URL encoding of special characters in filenames**: Qt's
  Image accepts unencoded ASCII paths fine, but spaces and unicode need
  proper URL encoding. Two options: (a) require ASCII filenames in the
  wallpaper folder (current files all comply: `wallhaven-*`), or (b)
  switch to `Quickshell.iconPath(...)` / `Qt.resolvedUrl(...)`. We'll
  start with `"file://" + path` and revisit if it bites.
- **`waypaper --random` could pick the current wallpaper**: it doesn't
  guard against this. If it does happen, the popup's `current` field
  doesn't change (refresh shows the same path), and matugen still runs
  needlessly. Minor — acceptable, can add a guard later.
- **post_command failure (e.g. matugen breaks)**: waypaper still
  changes the wallpaper but `colors.json` doesn't update. The Theme
  Singleton's 2s safety reload Timer means stale colours aren't
  permanent — log to `/tmp/waypaper-post.log` (already configured)
  surfaces the cause. No QML-side handling needed.
- **Hover-out closes popup while user is mid-click on a tile**: not
  possible — the tile MouseArea is inside the popup MouseArea, so
  pressing on the tile keeps the popup hovered. Tested implicit in
  other popups using the same pattern.
- **ScrollView import**: `import QtQuick.Controls` is required. If
  Quickshell 0.3.0 on this box doesn't pre-load it for the popup
  surface, add the import to WallpaperCard.qml. Standard QtQuick
  Controls 2 is available on every modern Qt 6 build.

## Out-of-scope follow-ups

- Inotify-watch the wallpaper folder so new files appear without
  closing/re-opening the popup.
- Multi-monitor distinct wallpapers (`--monitor HDMI-A-2`).
- Sub-folder support (currently `subfolders = False` in waypaper config).
- Video wallpaper preview (mpvpaper backend).
- Drag-and-drop reorder / favourites.
- Sort by recently-used / colour palette / aspect ratio.

## Linked memories

- [[quickshell-machine-gotchas]] — WlrLayershell, Repeater sizing, FA glyph escapes
- [[quickshell-bar-migration]] — overall bar architecture, PopupState pattern
- [[write-tool-strips-fa-unicode]] — always use `\uXXXX` for FA glyphs
- [[quickshell-qt611-repeater-sizing]] — Repeater + positioner bugs (GridLayout is positioner-driven; ScrollView wraps it, so the bug doesn't apply, but `implicitHeight` on the card is still derived from constants, not from the Repeater)
