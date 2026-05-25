# Workspace Sliding Indicator Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the per-pill `primaryContainer` background with a single shared "indicator" capsule that springs between workspace pills following the active workspace.

**Architecture:** Wrap the existing RowLayout in an outer Item. Add a sibling Rectangle `indicator` that binds its `x`/`width` to `root.activePillX`/`activePillWidth` — root-level properties each pill writes to via `onIsActiveChanged` / `onWidthChanged` / `onXChanged`. `Behavior on x { SpringAnimation }` provides the slide. Pills lose their own primaryContainer background and gain a thin inner `hoverBg` rect (gated off the active pill to avoid overlay muddiness).

**Tech Stack:** Quickshell 0.3.0 / Qt 6.11.1, QtQuick.Layouts (RowLayout), Quickshell.Hyprland (workspace data), QtQuick `SpringAnimation`.

**Spec:** `docs/superpowers/specs/2026-05-25-workspace-sliding-indicator-design.md`

**Repo:** `~/dotfiles/`. `~/.config/quickshell` → `~/dotfiles/quickshell` symlink.

**Pre-flight:**

```bash
cd ~/dotfiles
git log --oneline -3                # spec commit 511646c should be at the top
ls quickshell/bar/modules/Workspaces.qml
```

**Verification helper:**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 1.5
pgrep -x qs && tail -25 /tmp/qs.log
```

Watch `/tmp/qs.log` for new errors (`Cannot animate non-existent property`, `Binding loop`, `is not a type`, `Cannot assign`).

This is a single-file change. Two tasks: T1 does the rewrite; T2 is the integration sweep + push.

---

## Task 1: Rewrite `Workspaces.qml`

**Files:** Modify `quickshell/bar/modules/Workspaces.qml`

- [ ] **Step 1: Full file rewrite**

Use Write to overwrite `quickshell/bar/modules/Workspaces.qml` with the complete code below. Single cohesive change — restructuring the root + adding indicator + stripping pill bg + adding hoverBg are all coupled; a partial intermediate would leave the indicator hidden behind the existing primaryContainer.

```qml
import QtQuick
import QtQuick.Layouts
import Quickshell.Hyprland
import ".."

// Workspaces — waybar-shape pills with a single SHARED sliding indicator
// capsule. Per-pill primaryContainer bg is gone; the indicator behind
// the row is the visible "active" treatment, and it springs between
// pills whenever the active workspace changes (mouse, keyboard, or any
// external hyprctl dispatch).
//
// Persistent: workspaces 1..N always rendered even if Hyprland hasn't
// allocated them yet (matches waybar's `persistent-workspaces: "*": N`).
// Non-existent placeholders are dimmed.
Item {
    id: root

    readonly property int persistentCount: 5

    // Active-pill geometry — each pill writes these on activate / resize /
    // layout reposition. Indicator binds to them with a SpringAnimation.
    property real activePillX:     0
    property real activePillWidth: 0

    readonly property var items: {
        const real    = Hyprland.workspaces ? Hyprland.workspaces.values : []
        const realMap = ({})
        for (let i = 0; i < real.length; i++) {
            const w = real[i]
            if (w && w.id > 0) realMap[w.id] = w
        }
        const idSet = new Set()
        for (let i = 1; i <= root.persistentCount; i++) idSet.add(i)
        for (const k in realMap) idSet.add(parseInt(k))
        const ids = Array.from(idSet).sort((a, b) => a - b)
        const out = []
        for (const id of ids) {
            const w = realMap[id] || null
            out.push({
                id:       id,
                ws:       w,
                isReal:   w !== null,
                isActive: w !== null && w.active === true
            })
        }
        return out
    }

    // Match the row's natural size so the bar's RowLayout in Bar.qml
    // can size us correctly.
    implicitWidth:  row.implicitWidth
    implicitHeight: row.implicitHeight

    // ---- Sliding indicator (z:0, behind pills) ----
    Rectangle {
        id: indicator
        z: 0
        x:      root.activePillX
        width:  root.activePillWidth
        height: Theme.pillHeight
        y:      (root.height - height) / 2
        radius: 15
        color:  Theme.primaryContainer
        // visible only after the first activation has seeded the bindings.
        // width:0 by default = invisible at startup, which is what we want.
        Behavior on x     { SpringAnimation { spring: 2.5; damping: 0.25; epsilon: 0.5 } }
        Behavior on width { SpringAnimation { spring: 2.5; damping: 0.25; epsilon: 0.5 } }
    }

    // ---- Pill row (z:1, on top of indicator) ----
    RowLayout {
        id: row
        z: 1
        anchors.left:           parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3

        Repeater {
            model: root.items

            delegate: Rectangle {
                id: pill
                required property var modelData

                readonly property bool isActive: modelData && modelData.isActive
                readonly property bool isReal:   modelData && modelData.isReal

                // Active: fixed 40px (waybar min-width). Inactive: tight
                // around the digit (pad 8 each side, never narrower than
                // pillHeight).
                Layout.preferredWidth: isActive
                                           ? 40
                                           : Math.max(label.implicitWidth + 16, Theme.pillHeight)
                Layout.preferredHeight: Theme.pillHeight
                radius: 15

                color:   "transparent"       // indicator behind handles "active" look
                opacity: (isActive || isReal) ? 1.0 : 0.55

                Behavior on Layout.preferredWidth { NumberAnimation { duration: 300; easing.type: Easing.InOutQuad } }
                Behavior on opacity               { NumberAnimation { duration: 250 } }

                // Subtle hover background — only when NOT active (otherwise
                // it would muddy the primaryContainer indicator behind).
                Rectangle {
                    id: hoverBg
                    anchors.fill: parent
                    radius: parent.radius
                    color: ma.containsMouse && !pill.isActive
                           ? Theme.surfaceContainerHigh
                           : "transparent"
                    Behavior on color { ColorAnimation { duration: 150 } }
                }

                Text {
                    id: label
                    anchors.centerIn: parent
                    text:        modelData ? modelData.id : ""
                    color:       pill.isActive ? Theme.fgPrimaryContainer : Theme.fgSurface
                    font.family: Theme.uiFont
                    font.pixelSize: Theme.textSize
                    font.bold:   true
                    Behavior on color { ColorAnimation { duration: 250 } }
                }

                MouseArea {
                    id: ma
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onClicked: Hyprland.dispatch("workspace " + modelData.id)
                    onEntered: {
                        PopupState.workspaceAnchorX = pill.mapToItem(null, pill.width / 2, 0).x
                        PopupState.openWorkspace(modelData.id.toString())
                    }
                    onExited: PopupState.closeWorkspace()
                }

                // Publish geometry to the root so the indicator springs to
                // the active pill. Three triggers — flips active, layout
                // x changes, and width changes (the Layout.preferredWidth
                // Behavior animates between 40 and the tight value, and
                // the indicator should follow that growth/shrink).
                onIsActiveChanged: if (isActive) { root.activePillX = x; root.activePillWidth = width }
                onXChanged:        if (isActive) root.activePillX     = x
                onWidthChanged:    if (isActive) root.activePillWidth = width
                Component.onCompleted: if (isActive) { root.activePillX = x; root.activePillWidth = width }
            }
        }
    }
}
```

Key differences from the old file:

- Root changed from `RowLayout` to `Item`; `implicitWidth/Height` proxy `row`.
- `Rectangle indicator` sibling, z:0, springs on x/width.
- `RowLayout row` is z:1 and anchored top-left/vCenter inside the Item.
- Pill loses `Behavior on color`, color is permanent transparent.
- `Rectangle hoverBg` added as first child of pill, gated `!isActive`.
- Pill removed `litUp` property (no longer needed — label uses `isActive` directly, hover is its own concern).
- Four new lines on pill: `onIsActiveChanged`, `onXChanged`, `onWidthChanged`, `Component.onCompleted` publish geometry.

- [ ] **Step 2: Reload qs and verify clean stderr**

```bash
pkill -x qs 2>/dev/null; sleep 0.3
qs -c bar > /tmp/qs.log 2>&1 & disown
sleep 1.5
pgrep -x qs && tail -30 /tmp/qs.log
```

Expected: `qs up`. Watch for:
- `Cannot animate non-existent property` — would mean SpringAnimation target is wrong (it shouldn't — `x` and `width` are valid Rectangle properties).
- `Binding loop` — if pill.x change loops through activePillX back to layout. Should not happen since `activePillX` only feeds `indicator.x`, not the row.
- `Workspaces is not a type` — would mean we broke something in Bar.qml's import. Should not happen since this file's module name stays the same.

If stderr is clean, move on. If you see a binding loop:
1. Note exactly which warning.
2. Most likely fix: change `pill.x` / `pill.width` publish hooks to use `Qt.callLater(() => { root.activePillX = pill.x; root.activePillWidth = pill.width })` to defer the write to the next event loop tick.
3. Re-verify.

If you cannot resolve a stderr error in 2-3 attempts, report BLOCKED with the stderr snippet.

- [ ] **Step 3: Layer surface sanity**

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

Expected: `qs-bar  3072x36`, `qs-bar-popup  3072x800`, `qs-bar-toast  360x560` — unchanged from before this task. The workspace cluster's width is still driven by the row's natural size, so the overall bar surface shouldn't reshape.

- [ ] **Step 4: Commit**

```bash
cd ~/dotfiles
git add quickshell/bar/modules/Workspaces.qml
git commit -m "workspaces: shared sliding indicator capsule

Replaces per-pill primaryContainer background with a single z:0
Rectangle that springs between pills following Hyprland's active
workspace. Pills publish their geometry via onIsActiveChanged /
onXChanged / onWidthChanged; indicator binds and animates with
SpringAnimation (spring: 2.5, damping: 0.25). Hover gets its own
thin inner sub-rect (gated off active to avoid overlaying the
indicator).

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>"
```

---

## Task 2: Visual verification + push

**Files:** none (verification + push)

- [ ] **Step 1: Re-confirm clean qs**

```bash
pgrep -x qs > /dev/null && echo "qs running" || echo "qs DOWN"
grep -iE 'error|warning|undefined|reference|cannot|loop' /tmp/qs.log \
    | grep -v -iE 'qt 6.11.0.*built|input-keyboard-symbolic' | head -10
```

Expected: `qs running`. The grep output is empty (after filtering the two pre-existing benign warnings) — anything else listed is a real issue.

- [ ] **Step 2: Visual checklist (USER to perform — log here)**

The user (not the implementer subagent) performs these:

1. Look at bar. Workspace pills 1-5 visible. Whichever workspace is currently active has a primaryContainer-colored capsule under it.
2. Click another workspace pill (e.g. switch 1 → 4). The capsule slides from pill 1 to pill 4, landing with a slight spring rebound, ~300-400 ms.
3. Press `Super+1` ... `Super+5` rapidly. The capsule chains slides without jitter; no animation backlog.
4. Click workspace 1, then hover workspace 3 (do NOT click). Pill 3 gets a faint grey sub-background. Indicator stays at pill 1.
5. Move cursor off pill 3. Grey fades back to transparent.
6. Hover workspace 1 (the active one). NO grey sub-background appears (gated off active).
7. The bar's overall width / right cluster position should be unchanged from before — the workspace cluster's natural width is the same.

If any of those don't work as described, stop and report — fix needed before push.

- [ ] **Step 3: Push**

```bash
cd ~/dotfiles
git push origin main
```

Expected: `b772a50..<new-sha>  main -> main` (or similar). One new commit pushed (the Task 1 commit).

---

## Files touched summary

| Path | Action |
|---|---|
| `quickshell/bar/modules/Workspaces.qml` | rewrite |

One commit, one push.
