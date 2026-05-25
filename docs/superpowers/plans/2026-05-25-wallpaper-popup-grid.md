# Wallpaper Popup Grid Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the existing Wallpaper pill into a hover popup with a scrollable thumbnail grid, plus a 🎲 random button and a 📂 "open waypaper GUI" escape hatch.

**Architecture:** Standard PopupState pattern — new `WallpaperData` Singleton drives a new `WallpaperCard` popup; a small bash helper produces "current + list" in one call; `waypaper --wallpaper <path>` / `--random` handle the switch and trigger matugen via the existing post_command. The pill module is rewired to open the popup instead of spawning waypaper directly.

**Tech Stack:** Quickshell 0.3.0 / Qt 6.11.1, QtQuick.Controls (ScrollView), `Quickshell.Io.Process` + `StdioCollector`, bash + `waypaper` CLI + `awk` + `find`, `swww` backend (already running).

**Spec:** `docs/superpowers/specs/2026-05-25-wallpaper-popup-grid-design.md`

**Repo:** `~/dotfiles/` (`~/.config/quickshell` → `~/dotfiles/quickshell` symlink). All paths below are relative to `~/dotfiles/`.

**Pre-flight:**

```bash
cd ~/dotfiles
git status                       # only the pre-existing eww/colors.scss + zsh/zshrc dirty
git log --oneline -3             # spec commit should be at the top
which waypaper && waypaper --help | head -1
ls ~/.config/hypr/wallpapers/ | head -5
```

Expected: spec commit visible; `waypaper` resolves; wallpapers directory has files.

**Verification helper:**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 1.5
pgrep -x qs && tail -25 /tmp/qs.log
```

Watch `/tmp/qs.log` for new errors (no `Cannot animate non-existent property`, `is not a type`, `Cannot assign`, `ReferenceError`, `Binding loop`).

---

## Task 1: `wallpaper-list.sh` enumeration script

**Files:**
- Create: `quickshell/bar/scripts/wallpaper-list.sh`

- [ ] **Step 1: Write the script**

Create `quickshell/bar/scripts/wallpaper-list.sh`:

```bash
#!/usr/bin/env bash
# Dump current wallpaper + list of wallpapers in one call.
#
# Output:
#   line 1: <current-wallpaper-absolute-path>   (empty if config missing)
#   lines 2..N: <wallpaper-path>                (one per line, sorted)
#
# Usage: wallpaper-list.sh [<folder>]
#   default folder: $HOME/.config/hypr/wallpapers
set -u

dir="${1:-$HOME/.config/hypr/wallpapers}"

# Read the currently-set wallpaper from waypaper's config file.
cur=$(awk -F= '/^wallpaper[[:space:]]*=/ {sub(/^[[:space:]]+/,"",$2); print $2; exit}' \
    "$HOME/.config/waypaper/config.ini" 2>/dev/null)
# Expand leading ~ since waypaper writes the path unexpanded.
case "$cur" in "~/"*) cur="$HOME/${cur#\~/}";; esac
echo "$cur"

# Enumerate image files (jpg/jpeg/png/webp), one absolute path per line.
find "$dir" -maxdepth 1 -type f \
    -iregex '.*\.\(jpg\|jpeg\|png\|webp\)$' 2>/dev/null | sort
```

- [ ] **Step 2: chmod + run standalone**

```bash
chmod +x ~/dotfiles/quickshell/bar/scripts/wallpaper-list.sh
~/dotfiles/quickshell/bar/scripts/wallpaper-list.sh
```

Expected: line 1 is an absolute `/home/mhpsy/...` path or empty. Lines 2+ are absolute paths sorted, one per line, matching `ls ~/.config/hypr/wallpapers/` count + 1.

Validate:

```bash
n_list=$(~/dotfiles/quickshell/bar/scripts/wallpaper-list.sh | tail -n +2 | wc -l)
n_files=$(find ~/.config/hypr/wallpapers -maxdepth 1 -type f -iregex '.*\.\(jpg\|jpeg\|png\|webp\)$' | wc -l)
[ "$n_list" -eq "$n_files" ] && echo "OK: $n_list == $n_files" || echo "MISMATCH: $n_list vs $n_files"
```

Expected: `OK: 15 == 15` (or whatever the actual count is).

- [ ] **Step 3: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/scripts/wallpaper-list.sh
git commit -m "wallpaper-list.sh: enumerate wallpapers + current path

Single bash call returns the current wallpaper (read from
waypaper's config.ini) on line 1, then the sorted list of jpg/jpeg/
png/webp files in the wallpaper folder. Used by WallpaperData.qml
to populate the popup grid.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Task 2: `WallpaperData` Singleton

**Files:**
- Create: `quickshell/bar/WallpaperData.qml`

- [ ] **Step 1: Write the singleton**

Create `quickshell/bar/WallpaperData.qml`:

```qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Shared wallpaper state.
//
//   current     absolute path of the currently-set wallpaper ("" if unknown)
//   wallpapers  [{path, name}] — sorted enumeration of the wallpaper folder
//
// Methods:
//   refresh()              re-run wallpaper-list.sh
//   setWallpaper(path)     waypaper --wallpaper <path>; refresh on exit
//   randomWallpaper()      waypaper --random; refresh on exit
//
// Switching goes through waypaper CLI so its post_command
// (~/.config/waybar/wallpaper-post.sh → matugen image) runs and the
// Theme Singleton's FileView watcher auto-picks up the new colors.json.
Singleton {
    id: root

    property string current: ""
    property var    wallpapers: []   // [{path, name}]

    function refresh() { if (!listProc.running) listProc.running = true }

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
        // waypaper runs post_command synchronously (matugen), so by the
        // time we exit, colors.json is updated and config.ini has the
        // new wallpaper. refresh() re-reads both.
        onExited: root.refresh()
    }

    Process {
        id: listProc
        command: ["bash", Quickshell.env("HOME") + "/.config/quickshell/bar/scripts/wallpaper-list.sh"]
        stdout: StdioCollector {
            id: listOut
            waitForEnd: true
            onStreamFinished: {
                const lines = listOut.text.split('\n').filter((l) => l.length > 0)
                if (lines.length === 0) {
                    root.current    = ""
                    root.wallpapers = []
                    return
                }
                root.current = lines[0]
                const wps = []
                for (let i = 1; i < lines.length; i++) {
                    const p = lines[i]
                    const slash = p.lastIndexOf('/')
                    wps.push({ path: p, name: slash >= 0 ? p.substring(slash + 1) : p })
                }
                root.wallpapers = wps
            }
        }
    }

    Component.onCompleted: root.refresh()
}
```

- [ ] **Step 2: Reload qs and verify clean stderr**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 1.5
pgrep -x qs && tail -25 /tmp/qs.log
```

Expected: `qs up`. No new errors. The Wallpaper pill UI is unchanged at this point so visually nothing differs.

- [ ] **Step 3: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/WallpaperData.qml
git commit -m "wallpaperdata: singleton with list + current + waypaper setters

Drives the upcoming WallpaperCard popup. Refresh runs on:
- Component.onCompleted
- popup open (called from openWallpaper, future task)
- setProc.onExited (after a switch, to pick up the new current path)

setWallpaper / randomWallpaper share one Process — they are
mutually exclusive UI actions.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Task 3: Wire `wallpaper` into PopupState

**Files:**
- Modify: `quickshell/bar/PopupState.qml`

- [ ] **Step 1: Add wallpaper anchor / sizes / open / close**

Open `quickshell/bar/PopupState.qml`. Find the cluster of `*AnchorX` property declarations (around the existing `usageAnchorX`) and add right after the last `*AnchorX`:

```qml
    property real wallpaperAnchorX:   0
```

Find the cluster of `*CardW` declarations and add after the last one:

```qml
    property real wallpaperCardW:     0
```

Find the cluster of `*CardH` declarations and add after the last one:

```qml
    property real wallpaperCardH:     0
```

Find the cluster of `readonly property bool *Open: currentPopup === "..."` lines and add at the end:

```qml
    readonly property bool wallpaperOpen: currentPopup === "wallpaper"
```

Find the cluster of `openXxx() { _open(...) }` functions. After `openUsage()` add:

```qml
    function openWallpaper() { _open("wallpaper", () => root.wallpaperAnchorX, () => root.wallpaperCardW, () => root.wallpaperCardH) }
```

Find the cluster of `closeXxx() { close() }` aliases. After `closeUsage()` add:

```qml
    function closeWallpaper() { close() }
```

- [ ] **Step 2: Reload qs and verify clean stderr**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 1.5
pgrep -x qs && tail -25 /tmp/qs.log
```

Expected: `qs up`. No new errors.

- [ ] **Step 3: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/PopupState.qml
git commit -m "popupstate: register wallpaper popup

Adds wallpaperAnchorX/CardW/CardH, wallpaperOpen probe, and
openWallpaper / closeWallpaper following the exact pattern of every
other pill's popup registration.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Task 4: `WallpaperCard` popup

**Files:**
- Create: `quickshell/bar/WallpaperCard.qml`

- [ ] **Step 1: Write the card**

Create `quickshell/bar/WallpaperCard.qml`. Use the Write tool. The card includes two FA glyphs (`dice`, `folder-open`, `check`) written as `\uXXXX` escapes per [[write-tool-strips-fa-unicode]] — DO NOT replace these escapes with raw chars.

```qml
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell.Io
import "."

// Wallpaper popup: scrollable thumbnail grid + random + GUI escape hatch.
// Card height is fixed (header + fixed-height ScrollView + padding) —
// the grid scrolls when more than 4 rows of wallpapers exist.
Item {
    id: card
    implicitWidth:  488
    // 14 top + 38 header + 12 gap + 304 scroll + 14 bottom = 382
    implicitHeight: 382

    // ---- launch waypaper GUI ----
    Process { id: launchProc; command: ["bash", "-c", "waypaper &"] }

    ColumnLayout {
        id: col
        anchors {
            left:    parent.left
            right:   parent.right
            top:     parent.top
            margins: 14
        }
        spacing: 12

        // ============ HEADER ============
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            spacing: 10

            Text {
                Layout.fillWidth: true
                text:           "壁纸 (" + WallpaperData.wallpapers.length + ")"
                color:          Theme.fgSurface
                font.family:    Theme.uiFont
                font.pixelSize: 14
                font.bold:      true
            }

            // ---- random button ----
            Rectangle {
                id: randBtn
                Layout.preferredWidth: 36
                Layout.preferredHeight: 28
                radius: 8
                color: randMA.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text:           ""   // fa-dice
                    font.family:    Theme.glyphFont
                    font.styleName: Theme.glyphStyle
                    font.pixelSize: 14
                    color:          Theme.fgSurface
                }
                MouseArea {
                    id: randMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    WallpaperData.randomWallpaper()
                }
            }

            // ---- GUI button (open waypaper) ----
            Rectangle {
                id: guiBtn
                Layout.preferredWidth: 36
                Layout.preferredHeight: 28
                radius: 8
                color: guiMA.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text:           ""   // fa-folder-open
                    font.family:    Theme.glyphFont
                    font.styleName: Theme.glyphStyle
                    font.pixelSize: 14
                    color:          Theme.fgSurface
                }
                MouseArea {
                    id: guiMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onClicked: {
                        launchProc.running = false
                        launchProc.running = true
                    }
                }
            }
        }

        // ============ GRID (scrollable) ============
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
                    delegate: Rectangle {
                        id: tile
                        required property var modelData
                        readonly property bool isCurrent:
                            WallpaperData.current === modelData.path
                        property bool hovered: false

                        Layout.preferredWidth:  110
                        Layout.preferredHeight: 70
                        radius: 8
                        clip:   true
                        color:  Theme.surface

                        border.width: tile.isCurrent ? 2 : (tile.hovered ? 2 : 0)
                        border.color: tile.isCurrent ? Theme.primary : Theme.fgSurfaceVariant
                        Behavior on border.color { ColorAnimation { duration: 120 } }

                        Image {
                            anchors.fill:     parent
                            source:           "file://" + modelData.path
                            sourceSize.width: 220   // cap decoded pixels
                            fillMode:         Image.PreserveAspectCrop
                            asynchronous:     true
                            cache:            true
                        }

                        // ---- current-wallpaper check badge ----
                        Rectangle {
                            visible: tile.isCurrent
                            anchors { right: parent.right; bottom: parent.bottom; margins: 4 }
                            width:  18
                            height: 18
                            radius: 9
                            color:  Theme.primary
                            Text {
                                anchors.centerIn: parent
                                text:           ""   // fa-check
                                font.family:    Theme.glyphFont
                                font.styleName: Theme.glyphStyle
                                font.pixelSize: 10
                                color:          Theme.surface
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
                }
            }
        }
    }
}
```

- [ ] **Step 2: Verify FA escapes survived Write**

The plan uses `\uXXXX` escapes (parsed at QML runtime), so no raw PUA chars should be in the file:

```bash
python3 << 'PY'
t = open("/home/mhpsy/dotfiles/quickshell/bar/WallpaperCard.qml").read()
pua = [(i, hex(ord(c))) for i, c in enumerate(t) if 0xE000 <= ord(c) <= 0xF8FF]
print("raw PUA chars:", pua if pua else "none")
# Literal QML escape sequences:  (dice)  (folder-open)  (check)
# In a python source string, "\\uf522" means the 6-char literal "".
print("escape occurrences: dice=%d folder=%d check=%d" % (
    t.count("\\uf522"), t.count("\\uf07c"), t.count("\\uf00c")))
PY
```

Expected: either `raw PUA chars: [(...)]` with 3 PUA codepoints `0xf522, 0xf07c, 0xf00c` (Write left them as raw chars — also fine), OR `raw PUA chars: none` with `dice=1 folder=1 check=1` (escapes preserved). Either renders correctly.

If BOTH counts are zero AND PUA list is empty, the Write stripped a glyph — use Edit to insert `"\uXXXX"` strings at the affected `text: ""` site.

If raw PUA shows up (Write left them in instead of escaping the `\u` syntax) and the escape counts are 0, that means the file ACTUALLY contains the rendered glyphs — that's also fine functionally (Quickshell renders both), so don't refight. The check exists to confirm at least one of the two forms is present per glyph.

If BOTH forms are zero for any glyph, the Write stripped it. Use Edit to insert `"\uXXXX"` strings at the affected `text: ""` site.

- [ ] **Step 3: Reload qs and verify clean stderr**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 1.5
pgrep -x qs && tail -40 /tmp/qs.log
```

Expected: `qs up`. No new errors. The pill UI is still the old one — the popup is wired in the next task.

If you see `ScrollView is not a type` or `Cannot create instance of ScrollView`, add `QT_QUICK_CONTROLS_STYLE=Basic` to the qs invocation OR confirm `qt6-declarative` is installed (`pacman -Qi qt6-declarative`). Both are unlikely on Arch but worth knowing.

- [ ] **Step 4: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/WallpaperCard.qml
git commit -m "wallpapercard: scrollable thumbnail grid + random + GUI buttons

488x382 card with a 38px header (title + dice + folder-open buttons)
and a 4-column GridLayout inside a ScrollView with 4 rows visible at
once. Current wallpaper is marked by a 2px primary-color border plus
a check badge in the bottom-right corner. Thumbs decode at
sourceSize.width 220 to cap memory across the collection.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Task 5: Mount `WallpaperCard` in `shell.qml`

**Files:**
- Modify: `quickshell/bar/shell.qml`

- [ ] **Step 1: Add Bindings for wallpaperCardW / wallpaperCardH**

Open `quickshell/bar/shell.qml`. Find the cluster of `Binding { target: PopupState; property: "...CardW"; value: ...Card.implicitWidth }` declarations (right before `mask: Region { item: blob }`). After the existing `usageCardH` Binding add:

```qml
        Binding { target: PopupState; property: "wallpaperCardW";  value: wallpaperCard.implicitWidth   }
        Binding { target: PopupState; property: "wallpaperCardH";  value: wallpaperCard.implicitHeight  }
```

- [ ] **Step 2: Add `WallpaperCard` instance inside the blob**

Inside the `Item { id: blob }` block, after the `UsageCard { id: usageCard ... }` declaration, add:

```qml
            WallpaperCard {
                id: wallpaperCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "wallpaper" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }
```

Mirror the geometry/opacity formula used by every other card in the file. The `topMargin` anchors at `popupSurface.pad` when open and slides off-screen when closed; opacity gates which card is visible.

- [ ] **Step 3: Reload qs and verify clean stderr**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 1.5
pgrep -x qs && tail -40 /tmp/qs.log
```

Expected: `qs up`. No `WallpaperCard is not a type` (Quickshell auto-discovers same-dir components when there's no qmldir — confirmed by [[quickshell-machine-gotchas]]). No Binding loop. The pill still triggers waypaper directly (old click handler); the popup is wired to PopupState but the pill hasn't been changed yet.

- [ ] **Step 4: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/shell.qml
git commit -m "shell: mount WallpaperCard in popup blob

WallpaperCard joins the morphing popup with the standard topMargin
slide-in + opacity fade pattern. Two Bindings publish its implicit
size back to PopupState so the blob morphs to the right dimensions.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Task 6: Rewire `Wallpaper` pill to drive the popup

**Files:**
- Modify: `quickshell/bar/modules/Wallpaper.qml`

- [ ] **Step 1: Rewrite the pill**

Use Write to overwrite `quickshell/bar/modules/Wallpaper.qml`:

```qml
import QtQuick
import Quickshell.Io
import ".."

// Wallpaper pill — hover opens the WallpaperCard popup (thumbnail grid
// + random + GUI buttons). Right-click is a quick "switch to a random
// wallpaper" shortcut. Left-click is a no-op (popup is hover-driven).
Rectangle {
    id: root
    readonly property bool active: PopupState.wallpaperOpen

    radius:  Theme.radius
    color:   active ? Theme.primary : Theme.surfaceContainerHigh
    implicitWidth:  icon.implicitWidth + 2 * Theme.pad
    implicitHeight: Theme.pillHeight
    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutQuad } }

    Text {
        id: icon
        anchors.centerIn: parent
        text:           ""   // fa-image
        font.family:    Theme.glyphFont
        font.styleName: Theme.glyphStyle
        font.pixelSize: Theme.textSize
        color:          root.active ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        acceptedButtons: Qt.RightButton   // left-click: no action
        onEntered:       PopupState.openWallpaper()
        onExited:        PopupState.closeWallpaper()
        onClicked:       WallpaperData.randomWallpaper()
    }

    function reportAnchor() { PopupState.wallpaperAnchorX = mapToItem(null, width / 2, 0).x }
    onXChanged:            reportAnchor()
    onWidthChanged:        reportAnchor()
    Component.onCompleted: reportAnchor()
}
```

Notes on what changed vs. the old pill:
- `active` reads `PopupState.wallpaperOpen` (replaces the old hover-on-self color flip).
- `MouseArea.onEntered/onExited` drive the popup.
- `acceptedButtons: Qt.RightButton` (no left-click handler — left would otherwise steal focus from the popup grid below).
- `onClicked` (which is right-click only here) fires `randomWallpaper()` for quick access without entering the popup.
- The old `launchProc` is gone — the popup's 📂 button replaces it.
- Anchor reporting (`reportAnchor`) is new — the popup needs to know where to center over.

- [ ] **Step 2: Reload qs and verify clean stderr**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 1.5
pgrep -x qs && tail -25 /tmp/qs.log
```

Expected: `qs up`. No errors. Now interactively:

- Hover the Wallpaper pill: popup appears with the thumbnail grid. The currently-set wallpaper has a primary-color border + check badge.
- Click any tile: wallpaper changes on the desktop within ~1-2 s (matugen runs). The check badge moves to the clicked tile within ~500 ms (one refresh cycle).
- Click 🎲: a random wallpaper takes over.
- Click 📂: the full waypaper GUI launches in its own window.
- Right-click the pill (popup closed): another random switch.

If the popup looks misaligned (off-center), confirm the `reportAnchor` lines are present — that's the centering signal.

- [ ] **Step 3: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/modules/Wallpaper.qml
git commit -m "modules/wallpaper: drive popup; right-click random; drop click-launch

Hover opens the WallpaperCard grid. Left-click is a no-op (popup is
hover-driven, left would steal focus). Right-click runs
WallpaperData.randomWallpaper() as a quick shortcut. The old single-
click launch of the waypaper GUI is now the popup's 📂 button.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Task 7: Popup-open auto-refresh

**Files:**
- Modify: `quickshell/bar/WallpaperCard.qml`

- [ ] **Step 1: Add a refresh trigger on popup open**

Open `quickshell/bar/WallpaperCard.qml`. Right after the existing `Process { id: launchProc; ... }` block (before `ColumnLayout { id: col`), add:

```qml
    // Re-enumerate the wallpaper folder + re-read current path whenever
    // the popup is about to open. Catches new files added since the last
    // poll without needing inotify.
    Connections {
        target: PopupState
        function onWallpaperOpenChanged() {
            if (PopupState.wallpaperOpen) WallpaperData.refresh()
        }
    }
```

This handles the case where the user adds a new image to the wallpaper folder and immediately opens the popup — the grid will pick it up.

- [ ] **Step 2: Reload qs and verify**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 1.5
pgrep -x qs && tail -25 /tmp/qs.log
```

Expected: `qs up`. No errors.

Optional smoke (only do this if you want a real validation — it adds a file you'll want to clean up afterwards):

```bash
# Pick any existing image and symlink it under a new name.
cp -l ~/.config/hypr/wallpapers/$(ls ~/.config/hypr/wallpapers/ | head -1) /tmp/wp-test.jpg
# (Or, more lightly, just symlink: ln -s /full/path /tmp/wp-test.jpg)
# Move it into the wallpapers folder:
mv /tmp/wp-test.jpg ~/.config/hypr/wallpapers/zz-temp-test.jpg

# Open the popup (manually hover the pill). New tile should appear.
# Then clean up:
rm ~/.config/hypr/wallpapers/zz-temp-test.jpg
```

Skip the smoke if you'd rather not modify the wallpapers folder during implementation. The Connections wiring is small and a code-review pass plus clean stderr is sufficient.

- [ ] **Step 3: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/WallpaperCard.qml
git commit -m "wallpapercard: refresh wallpaper list on every popup open

A new image added to ~/.config/hypr/wallpapers/ shows up in the grid
the next time the popup opens, without needing a qs restart or
inotify watcher. Cheap (~1 ms script call).

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Task 8: Integration pass

**Files:** none (verification only)

- [ ] **Step 1: Clean restart + log sweep**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 2
pgrep -x qs && grep -iE 'error|warning|undefined|reference|cannot|loop' /tmp/qs.log | grep -v -iE 'qt 6.11.0.*built|input-keyboard-symbolic' | head -10
```

Expected: `qs up`. The grep filters out the two known-benign warnings (Qt version mismatch and a missing icon). Anything else listed = real issue, fix before continuing.

- [ ] **Step 2: Visual functional sweep**

Manually perform each of:

1. Hover Wallpaper pill → popup opens; thumbnail grid renders all wallpapers; current wallpaper has primary border + check badge.
2. Click a non-current thumbnail → wallpaper changes on desktop within ~2 s; matugen-driven bar colour shift visible; check badge moves to the clicked tile within ~500 ms.
3. Click 🎲 → wallpaper changes to a random different one; check badge moves.
4. Click 📂 → waypaper GUI window opens; popup naturally closes when you move the cursor away.
5. Right-click pill (popup closed) → wallpaper randomises with no popup opening.
6. Hover pill, move into popup, hover individual tiles → tile border shows on hover.
7. If you have >16 wallpapers: scroll the grid; tiles below the 4th row should be reachable via scroll wheel.
8. Confirm the other popups (Audio, Bluetooth, Network) still work — no regression from the PopupState additions.

- [ ] **Step 3: Layer surface probe**

```bash
hyprctl layers -j | python3 -c "
import sys, json
d = json.load(sys.stdin)
for mon in d.values():
    for lvl in mon['levels'].values():
        for ly in lvl:
            ns = ly.get('namespace', '')
            if ns.startswith('qs-bar'):
                print(f\"{ns}  {ly.get('w')}x{ly.get('h')}\")
"
```

Expected three lines: `qs-bar` ~3072x36, `qs-bar-popup` ~3072x800, `qs-bar-toast` ~360x560. No new layer, no missing one.

- [ ] **Step 4: git sanity**

```bash
cd ~/dotfiles
git log --oneline 5ada275..HEAD
git status -s
```

Expected: seven new commits in order (T1 list script, T2 WallpaperData, T3 PopupState, T4 WallpaperCard, T5 shell, T6 pill, T7 refresh-on-open). `git status` shows only the pre-existing `eww/colors.scss` and `zsh/zshrc` dirty.

- [ ] **Step 5: Push**

If everything looks good:

```bash
cd ~/dotfiles
git push origin main
```

---

## Files touched summary

| Path | Action |
|---|---|
| `quickshell/bar/scripts/wallpaper-list.sh` | create |
| `quickshell/bar/WallpaperData.qml` | create |
| `quickshell/bar/WallpaperCard.qml` | create |
| `quickshell/bar/PopupState.qml` | modify (5 properties / 2 funcs added) |
| `quickshell/bar/shell.qml` | modify (1 card instance + 2 Bindings added) |
| `quickshell/bar/modules/Wallpaper.qml` | rewrite |

7 commits, one per task; tasks are independent and each leaves qs in a runnable state.
