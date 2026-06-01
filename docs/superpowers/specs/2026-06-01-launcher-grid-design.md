# App Launcher Grid (Quickshell bar) — Design

Date: 2026-06-01
Status: approved

## Goal

Add an application launcher to the Quickshell bar (`quickshell/bar/`): a pill
that, on hover, opens a popup grid of curated favorite apps. Clicking an app
launches it and dismisses the popup. The popup must reuse the existing shared
"morphing blob" so its open/morph/close animation is identical to every other
bar popup (weather, audio, wallpaper, …).

## Decisions (from brainstorming)

- **Form**: launcher pill + grid popup card (same shape as `WallpaperCard`).
- **App source**: curated, hand-maintained list (not a `.desktop` scan).
- **Icons**: real application icons (via `image://icon/` + `DesktopEntries`).
- **Config shape**: hybrid (Approach C) — each list entry is either
  - a string = a desktop-entry id (icon + launch resolved automatically), or
  - an object `{ name, icon, exec }` for custom commands / icon overrides.

## Architecture

Follows the established three-piece module pattern: **pill + Card + Data
singleton**. No new animation code — the popup rides the shared blob in
`shell.qml`.

### New files

**`LauncherData.qml`** (singleton)
- `property var apps` — the curated hybrid list (strings and/or objects).
- Resolves each entry into a uniform shape `{ name, iconUrl, launch() }`:
  - string → `DesktopEntries.heuristicLookup(id)`; use `entry.icon`
    (`"image://icon/" + entry.icon`) and `entry.execute()`.
  - object → `name`, `"image://icon/" + icon`, and launch via a reused
    `Process` running `["bash", "-c", exec + " &"]`.
- Resolution mirrors `WorkspacePreviewCard._resolveEntry` (variant chain on
  `_`/`-`/space) for robustness; entries that fail to resolve fall back to a
  generic icon and are still listed.

**`LauncherCard.qml`** (popup card) — skeleton copied from `WallpaperCard`
- Fixed `implicitWidth` / `implicitHeight` (NEVER bound to content — surface
  jitter rule). Header `Text` "应用", then a `GridLayout` (4 columns) inside a
  `ScrollView` that scrolls past N rows.
- Each tile: `IconImage` (real icon ~40px) + app name `Text` below. Hover
  uses the same 120ms border/background `Behavior` as `WallpaperCard` tiles.
- Click → `LauncherData` launches the app → `PopupState.close()`.

**`modules/Launcher.qml`** (bar pill) — skeleton copied from `modules/Wallpaper.qml`
- Standard pill; FA glyph via `\uXXXX` escape (Write-tool strips raw PUA).
- `active` (= `PopupState.launcherOpen`) → primary color, 200ms ColorAnimation.
- Hover → `PopupState.openLauncher()`; exit → `PopupState.closeLauncher()`.
- `reportAnchor()` on x/width/completed → `PopupState.launcherAnchorX`.

### Modified files

**`PopupState.qml`** — add `launcherAnchorX` / `launcherCardW` / `launcherCardH`,
`readonly property bool launcherOpen`, and `openLauncher()` / `closeLauncher()`
(copied from the wallpaper lines).

**`shell.qml`** — add the two `Binding`s (`launcherCardW`/`launcherCardH`) and a
`LauncherCard` instance in the blob's card stack, copying the `WallpaperCard`
block verbatim (including the 450ms opacity `Behavior` and topMargin slide).

**`Bar.qml`** — place `Launcher {}` in the LEFT `RowLayout`, next to the
existing `SpecialButton`s (DEV / CHAT / DOCS).

## Initial curated list (placeholder — user refines later)

Strings resolved via DesktopEntries, falling back as needed:
`firefox`, `code`, `kitty` (terminal), `thunar`/`nautilus` (files),
`org.telegram.desktop` (chat). Plus one object example to exercise the custom
path, e.g. `{ name: "Files", icon: "system-file-manager", exec: "thunar" }`.

## Animation

The popup's appearance/morph/dismiss is driven entirely by the existing shared
blob (`PopupState.currentAnchorX/W/H` 450ms `[0.38,1.21,0.22,1]` spring + blob
open/close 500/160ms transitions) and the per-card 450ms opacity `Behavior` in
`shell.qml`. In-grid tile hover reuses `WallpaperCard`'s 120ms `Behavior`. This
satisfies "动画和其他模块一样" with zero bespoke animation.

## Verification

No unit tests. Run `qs -c bar` (kill-loop until `pgrep -x qs` empty first),
check stderr for QML errors, `grim` a screenshot, and confirm: pill renders,
hover opens the grid with real icons, click launches + dismisses, animation
matches neighboring popups.
