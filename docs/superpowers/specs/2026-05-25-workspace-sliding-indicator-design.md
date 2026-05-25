# Workspace sliding indicator

Date: 2026-05-25

Replaces the per-pill `primaryContainer` background with a single shared
"indicator" capsule that slides between workspace pills with a spring
animation, giving the bar a continuous flow when the active workspace
changes (via mouse click, keyboard shortcut, or any other Hyprland
dispatch).

## Goals

1. **Continuous switch feel**: switching from workspace 1 → 3 looks like a
   single capsule sliding right (with a soft spring landing), not three
   independent pills each blinking their background colour.
2. **Hover preview unchanged**: hovering a pill still shows a faint
   responsive highlight but does NOT move the indicator. The indicator
   only follows the actual active workspace.
3. **All paths animate**: Hyprland workspace switches via `super+1..5`,
   click on a pill, or any external `hyprctl dispatch workspace N` all
   trigger the same slide.

## Non-goals

- Multi-monitor (the bar runs on one screen for now; Workspaces.qml
  uses `Hyprland.workspaces.values` which already accounts for the
  active workspace globally).
- "Direction-aware" easing (right-going swipes faster than left-going,
  etc.). Spring curve is symmetric.
- Animated number morph between pills.

## Current state

`quickshell/bar/modules/Workspaces.qml` (single file, 99 lines):

- `RowLayout` with `Repeater { model: root.items }`.
- Each delegate `Rectangle pill`:
  - `Layout.preferredWidth: isActive ? 40 : Math.max(label.implicitWidth + 16, Theme.pillHeight)`
  - `color: litUp ? Theme.primaryContainer : "transparent"` (litUp = isActive || hover)
  - `Behavior on Layout.preferredWidth { NumberAnimation 300 InOutQuad }`
  - `Behavior on color { ColorAnimation 250 }`
  - `Behavior on opacity { NumberAnimation 250 }`
  - Label color also Behavior 250ms.

So each pill animates independently. There's no shared background that
slides between pills. That's what this work adds.

## Architecture

Wrap the existing `RowLayout` in an outer `Item`. Inside that Item, place
TWO siblings:

1. **`Rectangle indicator`** — the sliding capsule. `z: 0`. Its `x` and
   `width` are bound to the current active pill's geometry.
2. **`RowLayout row`** — exactly the existing layout, but each pill
   (a) loses its `primaryContainer` background (becomes transparent) and
   (b) gains a thin inner `Rectangle hoverBg` that animates on hover.

The outer Item's implicit size matches `row.implicitWidth` /
`row.implicitHeight` so it doesn't disturb the bar's right-cluster layout.

```
Item (root)
├── Rectangle indicator   (z:0)  ← Spring follows active pill geometry
└── RowLayout row         (z:1)
    └── Repeater
        └── Rectangle pill (transparent bg)
            ├── Rectangle hoverBg (transparent ↔ surfaceContainerHigh)
            └── Text label (color animates)
```

## How the indicator finds the active pill

The pill delegate knows its own position relative to `row` via
`x`/`width` (Layout properties). Each pill, on its `isActive` becoming
true, writes its geometry into two root-level properties:

```qml
property real activePillX:     0
property real activePillWidth: 0

// In delegate (executed when isActive flips true):
onIsActiveChanged: if (isActive) {
    root.activePillX     = pill.x
    root.activePillWidth = pill.width
}
```

`pill.x` is the pill's x coordinate inside `row`. Since `indicator` and
`row` share the same parent (Item root) and `row` itself has
`anchors.fill: parent` (or equivalent), pill.x already maps to the same
coordinate space as indicator.x. No `mapToItem` gymnastics needed.

`indicator.x` and `indicator.width` `Behavior`s drive the spring
animation. The actual x/width values are reactive — they update
whenever the pill writes — and the Spring takes care of interpolation.

**Edge case: initial layout.** On first render, `Layout.preferredWidth`
bindings haven't run yet; pill.x and pill.width are 0 until the layout
positions them. `Component.onCompleted` of the active pill fires AFTER
its first layout pass, so we also write inside that hook to seed the
initial indicator position.

**Edge case: active width changes while staying active.** When the
active pill's *own* width changes (the existing
`Layout.preferredWidth: isActive ? 40 : tight` already animates the
shrink/grow on isActive flips), the pill's `onWidthChanged` should also
re-publish:

```qml
onWidthChanged: if (isActive) root.activePillWidth = width
onXChanged:     if (isActive) root.activePillX     = x
```

This keeps the indicator glued to the active pill even as
`Layout.preferredWidth` animates.

**Edge case: no active workspace.** If `Hyprland.focusedWorkspace` is
null briefly, no pill has `isActive: true`. The indicator stays at its
last position (looks frozen for ~ms). Once an active pill exists, the
spring picks up. Acceptable.

## Spring animation

```qml
Rectangle {
    id: indicator
    x:      root.activePillX
    width:  root.activePillWidth
    height: Theme.pillHeight
    y:      (row.height - height) / 2     // vertically centered if row taller
    radius: 15                              // matches pill radius
    color:  Theme.primaryContainer

    Behavior on x     { SpringAnimation { spring: 2.5; damping: 0.25; epsilon: 0.5 } }
    Behavior on width { SpringAnimation { spring: 2.5; damping: 0.25; epsilon: 0.5 } }
}
```

- `spring: 2.5` — moderate stiffness (low = slow rubbery; high = stiff
  snap).
- `damping: 0.25` — slightly under-damped so it lands with a tiny visible
  rebound. Settle time roughly 300-400 ms.
- `epsilon: 0.5` — animation stops when within 0.5 px of target. Keeps
  GPU idle when settled.

If the rebound feels too bouncy in practice, bump `damping` to 0.35
(critically damped feel, no overshoot).

## Pill changes

Each delegate loses its current color/animation triplet and gets a thin
hover sub-rect:

```qml
Rectangle {
    id: pill
    ...
    color: "transparent"   // ← was primaryContainer when litUp
    // Remove: Behavior on color (no longer needed on pill itself)
    // Keep:   Behavior on Layout.preferredWidth (still animates the shrink/grow)
    // Keep:   Behavior on opacity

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
        // existing label
        color: pill.isActive ? Theme.fgPrimaryContainer : Theme.fgSurface
        Behavior on color { ColorAnimation { duration: 250 } }
    }

    // Existing MouseArea stays.

    onIsActiveChanged: if (isActive) { root.activePillX = x; root.activePillWidth = width }
    onWidthChanged:    if (isActive) root.activePillWidth = width
    onXChanged:        if (isActive) root.activePillX     = x
    Component.onCompleted: if (isActive) { root.activePillX = x; root.activePillWidth = width }
}
```

`hoverBg` is **gated on `!pill.isActive`** so hovering the active pill
doesn't overlay an extra grey on top of the primaryContainer indicator
(would look muddy).

## File layout after change

```qml
import QtQuick
import QtQuick.Layouts
import Quickshell.Hyprland
import ".."

Item {
    id: root
    readonly property int persistentCount: 5
    property var items: ...        // unchanged
    property real activePillX:     0
    property real activePillWidth: 0

    implicitWidth:  row.implicitWidth
    implicitHeight: row.implicitHeight

    Rectangle { id: indicator;  ... spring bindings ... }

    RowLayout {
        id: row
        spacing: 3
        anchors.fill: parent

        Repeater { model: root.items; delegate: <pill rectangle> }
    }
}
```

The root used to be a `RowLayout`; now it's an `Item` with explicit
`implicitWidth`/`implicitHeight` mirroring the row. The bar's existing
`Workspaces {}` placement in `Bar.qml` is unchanged — it just sees a
slightly different root type, but with the same sizing semantics.

## Validation

Per [[quickshell-machine-gotchas]]:

1. `qs -c bar 2>/tmp/qs.log` clean — no `Cannot animate non-existent
   property` (would point to a property typo on indicator), no Binding
   loop (the `activePillX` write loops are guarded by `if (isActive)`).
2. `hyprctl layers -j | jq` — `qs-bar` surface size unchanged (the
   workspace cluster width is still driven by the same `row.implicitWidth`).
3. Manual: click workspace 1, then 5 — capsule should slide left-to-right
   with a soft spring landing. Click 5 → 3 → 1 rapidly — animation
   chains, no jitter.
4. Use a Hyprland keyboard shortcut to switch — verify the indicator
   responds the same way (it should, since the underlying signal is
   `Hyprland.workspaces.values`'s `active` flag changing).
5. Hover workspace 4 while 1 is active — pill 4 gets a faint grey
   background (hoverBg). Indicator stays at pill 1. Move cursor off →
   grey fades.
6. Switch monitors / multiple bars (skip — single monitor here).

## Risk register

- **Binding loop on activePillX**: `pill.x` depends on RowLayout layout
  pass. If pill.x change triggers root.activePillX change, which somehow
  drives anything that drives row layout... it shouldn't, since
  indicator is OUTSIDE the row. But verify via stderr after first
  reload.
- **First-frame glitch**: on initial `qs -c bar`, activePillX/Width
  default to 0 — indicator briefly renders at 0,0 with width 0 (invisible
  due to width=0). The Spring engages on the first real assignment.
  Acceptable.
- **Workspace 5+ created later**: if user creates ws 7, the Repeater
  adds a delegate at position k. The new pill's `Component.onCompleted`
  with `if (isActive)` won't fire if ws 7 isn't initially active.
  Switching TO ws 7 triggers `onIsActiveChanged`, which seeds the
  indicator correctly. Fine.
- **Persistent placeholders being active**: if workspace 1 exists in
  Hyprland but workspaces 2-5 are persistent placeholders, only the
  ws 1 pill has `isActive`. Indicator pins to ws 1. Switching to a
  placeholder via click runs `Hyprland.dispatch("workspace 2")`, which
  realises ws 2 and flips its `active`. Standard flow.

## Out-of-scope follow-ups

- Per-monitor differing active indicators (when this machine gets
  multi-monitor).
- Direction-aware easing (right-going faster).
- Number scale/morph animation on top of the slide.
- A "trail" / ghost indicator for ultra-fast switches.

## Linked memories

- [[quickshell-machine-gotchas]] — animation property errors, ObjectModel access
- [[quickshell-bar-migration]] — overall bar architecture
- [[quickshell-qt611-repeater-sizing]] — Repeater + implicit-size gotcha (doesn't apply here since we use Layout positioner inside RowLayout, and indicator size is data-driven not layout-driven)
