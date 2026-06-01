pragma Singleton
import QtQuick
import Quickshell

// Shared state for the bar's morphing popup blob.
//
// ONE popup surface in shell.qml hosts ONE clipped Item ("blob") that morphs
// between popups. This singleton drives that morph:
//
//   * `currentPopup` ("" / "weather" / "word" / "audio" / "brightness" / …)
//     selects which card is active.
//   * Per-popup geometry (anchor X / cardW / cardH) is reported externally
//     — pills report their own anchor via mapToItem(null,…); shell.qml
//     binds each card's implicitW/H back into PopupState.
//   * `current*` resolves to whichever source matches `currentPopup`.
//     openXxx() re-binds these with Qt.binding(...) atomically; the
//     Behaviors below animate the change — that IS the morph.
//   * `closeTimer.stop()` in every openXxx means moving the pointer
//     directly from one pill to another never visits state "" — the blob
//     stays open and slides sideways instead.
Singleton {
    id: root

    property string currentPopup: ""

    // When true, hover-out close() is a no-op. Cards set this during
    // multi-step interactions (e.g. NetworkCard password entry) so the
    // popup doesn't dismiss while the user moves the cursor off it.
    property bool pinned: false

    // Name of the screen whose bar the popup belongs to. Set by Bar.qml's
    // HoverHandler whenever the pointer enters a bar — since every pill open
    // is preceded by a hover over that bar, this always reflects the screen
    // the user is interacting with. Each per-screen popup surface shows its
    // blob only when this matches its own screen.
    property string popupScreenName: ""

    // --- per-popup sources (pills + cards write into these) ----------------
    property real weatherAnchorX:     0
    property real wordAnchorX:        0
    property real audioAnchorX:       0
    property real brightnessAnchorX:  0
    property real updatesAnchorX:     0
    property real bluetoothAnchorX:   0
    property real networkAnchorX:     0
    property real systemAnchorX:      0
    property real caffeineAnchorX:    0
    property real workspaceAnchorX:   0
    property real clockAnchorX:       0
    property real dateAnchorX:        0
    property real notificationAnchorX: 0
    property real exitAnchorX:         0
    property real windowAnchorX:       0
    property real mediaAnchorX:        0
    property real usageAnchorX:        0
    property real wallpaperAnchorX:   0
    property real launcherAnchorX:    0
    property real weatherCardW:       0
    property real wordCardW:          0
    property real audioCardW:         0
    property real brightnessCardW:    0
    property real updatesCardW:       0
    property real bluetoothCardW:     0
    property real networkCardW:       0
    property real systemCardW:        0
    property real caffeineCardW:      0
    property real workspaceCardW:     0
    property real clockCardW:         0
    property real dateCardW:          0
    property real notificationCardW:   0
    property real exitCardW:           0
    property real windowCardW:         0
    property real mediaCardW:          0
    property real usageCardW:          0
    property real wallpaperCardW:     0
    property real launcherCardW:      0
    property real weatherCardH:       0
    property real wordCardH:          0
    property real audioCardH:         0
    property real brightnessCardH:    0
    property real updatesCardH:       0
    property real bluetoothCardH:     0
    property real networkCardH:       0
    property real systemCardH:        0
    property real caffeineCardH:      0
    property real workspaceCardH:     0
    property real clockCardH:         0
    property real dateCardH:          0
    property real notificationCardH:   0
    property real exitCardH:           0
    property real windowCardH:         0
    property real mediaCardH:          0
    property real usageCardH:          0
    property real wallpaperCardH:     0
    property real launcherCardH:      0

    // Identifier of the workspace being previewed (e.g. "1", "special:chat").
    // Read by WorkspacePreviewCard to pick which windows to show.
    property string previewWorkspaceName: ""

    // --- resolved values the blob reads ------------------------------------
    property real currentAnchorX: 0
    property real currentCardW:   0
    property real currentCardH:   0

    // Gate on (currentPopup !== "") so the first open snaps geometry
    // instantly (no fly-in from 0,0). Subsequent open→open morphs animate.
    Behavior on currentAnchorX {
        enabled: root.currentPopup !== ""
        NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] }
    }
    Behavior on currentCardW {
        enabled: root.currentPopup !== ""
        NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] }
    }
    Behavior on currentCardH {
        enabled: root.currentPopup !== ""
        NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] }
    }

    // --- module-side "is my popup active?" probes --------------------------
    readonly property bool weatherOpen:    currentPopup === "weather"
    readonly property bool wordOpen:       currentPopup === "word"
    readonly property bool audioOpen:      currentPopup === "audio"
    readonly property bool brightnessOpen: currentPopup === "brightness"
    readonly property bool updatesOpen:    currentPopup === "updates"
    readonly property bool bluetoothOpen:  currentPopup === "bluetooth"
    readonly property bool networkOpen:    currentPopup === "network"
    readonly property bool systemOpen:     currentPopup === "system"
    readonly property bool caffeineOpen:   currentPopup === "caffeine"
    readonly property bool workspaceOpen:  currentPopup === "workspace"
    readonly property bool clockOpen:      currentPopup === "clock"
    readonly property bool dateOpen:       currentPopup === "date"
    readonly property bool notificationOpen: currentPopup === "notification"
    readonly property bool exitOpen:   currentPopup === "exit"
    readonly property bool windowOpen: currentPopup === "window"
    readonly property bool mediaOpen:  currentPopup === "media"
    readonly property bool usageOpen:  currentPopup === "usage"
    readonly property bool wallpaperOpen: currentPopup === "wallpaper"
    readonly property bool launcherOpen:  currentPopup === "launcher"

    Timer {
        id: closeTimer
        interval: 200
        onTriggered: root.currentPopup = ""
    }

    function _open(name, anchor, w, h) {
        closeTimer.stop()
        root.currentAnchorX = Qt.binding(anchor)
        root.currentCardW   = Qt.binding(w)
        root.currentCardH   = Qt.binding(h)
        root.currentPopup   = name
    }

    function openWeather()    { _open("weather",    () => root.weatherAnchorX,    () => root.weatherCardW,    () => root.weatherCardH)    }
    function openWord()       { _open("word",       () => root.wordAnchorX,       () => root.wordCardW,       () => root.wordCardH)       }
    function openAudio()      { _open("audio",      () => root.audioAnchorX,      () => root.audioCardW,      () => root.audioCardH)      }
    function openBrightness() { _open("brightness", () => root.brightnessAnchorX, () => root.brightnessCardW, () => root.brightnessCardH) }
    function openUpdates()    { _open("updates",    () => root.updatesAnchorX,    () => root.updatesCardW,    () => root.updatesCardH)    }
    function openBluetooth()  { _open("bluetooth",  () => root.bluetoothAnchorX,  () => root.bluetoothCardW,  () => root.bluetoothCardH)  }
    function openNetwork()    { _open("network",    () => root.networkAnchorX,    () => root.networkCardW,    () => root.networkCardH)    }
    function openSystem()     { _open("system",     () => root.systemAnchorX,     () => root.systemCardW,     () => root.systemCardH)     }
    function openCaffeine()   { _open("caffeine",   () => root.caffeineAnchorX,   () => root.caffeineCardW,   () => root.caffeineCardH)   }
    // Workspace preview: the pill setting this also writes
    // previewWorkspaceName so the card's content matches what's hovered.
    function openWorkspace(name) {
        root.previewWorkspaceName = name
        _open("workspace", () => root.workspaceAnchorX, () => root.workspaceCardW, () => root.workspaceCardH)
    }
    function openClock() { _open("clock", () => root.clockAnchorX, () => root.clockCardW, () => root.clockCardH) }
    function openDate()  { _open("date",  () => root.dateAnchorX,  () => root.dateCardW,  () => root.dateCardH)  }
    function openNotification() { _open("notification", () => root.notificationAnchorX, () => root.notificationCardW, () => root.notificationCardH) }
    function openExit()   { _open("exit",   () => root.exitAnchorX,   () => root.exitCardW,   () => root.exitCardH)   }
    function openWindow() { _open("window", () => root.windowAnchorX, () => root.windowCardW, () => root.windowCardH) }
    function openMedia() { _open("media", () => root.mediaAnchorX, () => root.mediaCardW, () => root.mediaCardH) }
    function openUsage() { _open("usage", () => root.usageAnchorX, () => root.usageCardW, () => root.usageCardH) }
    function openWallpaper() { _open("wallpaper", () => root.wallpaperAnchorX, () => root.wallpaperCardW, () => root.wallpaperCardH) }
    function openLauncher()  { _open("launcher",  () => root.launcherAnchorX,  () => root.launcherCardW,  () => root.launcherCardH)  }

    // Cancel the pending close — used by the blob's hover overlay so the
    // popup stays visible while the pointer is over its card.
    function keepOpen() { closeTimer.stop() }

    function close()           { if (!root.pinned) closeTimer.restart() }
    // Per-name close aliases for symmetry — all schedule the same timer.
    function closeWeather()    { close() }
    function closeWord()       { close() }
    function closeAudio()      { close() }
    function closeBrightness() { close() }
    function closeUpdates()    { close() }
    function closeBluetooth()  { close() }
    function closeNetwork()    { close() }
    function closeSystem()     { close() }
    function closeCaffeine()   { close() }
    function closeWorkspace()  { close() }
    function closeClock()      { close() }
    function closeDate()       { close() }
    function closeNotification() { close() }
    function closeExit()   { close() }
    function closeWindow() { close() }
    function closeMedia() { close() }
    function closeUsage() { close() }
    function closeWallpaper() { close() }
    function closeLauncher()  { close() }
}
