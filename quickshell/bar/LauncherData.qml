pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Curated app-launcher state.
//
//   apps   the hand-maintained favourites list. Each entry is EITHER
//            * a string  -> a desktop-entry id (icon + launch resolved
//              automatically via DesktopEntries), OR
//            * an object { name, icon, exec } -> a custom command; `icon`
//              is an icon-theme name (rendered "image://icon/<icon>") and
//              `exec` is run through `bash -c "<exec> &"`.
//
//   entries  derived [{ name, iconUrl, isCustom, exec, entry }] — the
//            uniform shape LauncherCard renders. Rebuilt whenever `apps`
//            changes; entries that fail to resolve still appear (with a
//            generic icon) so a typo never silently drops an app.
//
// Methods:
//   launch(e)   run entry `e`: desktop entries via entry.execute()
//               (handles Exec field codes + detaches); custom via Process.
Singleton {
    id: root

    // ---- EDIT ME: your favourite apps -------------------------------------
    // Strings are desktop-entry ids; objects are custom commands.
    property var apps: [
        "google-chrome",
        "code",
        "kitty",
        "com.mitchellh.ghostty",
        "discord",
        "org.telegram.desktop",
        "obsidian",
        "org.kde.dolphin",
        // custom-command example: anything without a .desktop entry.
        { name: "btop", icon: "btop", exec: "kitty -e btop" }
    ]
    // -----------------------------------------------------------------------

    property var entries: []

    // heuristicLookup is fuzzy but not exhaustive — desktop ids show up with
    // '_', '-' or spaces inconsistently, so try a small variant chain (same
    // approach as WorkspacePreviewCard._resolveEntry).
    function _resolveEntry(id) {
        if (!id)
            return null
        const variants = [
            id,
            id.replace(/_/g, ' '),
            id.replace(/_/g, '-'),
            id.replace(/-/g, ' ')
        ]
        for (let i = 0; i < variants.length; i++) {
            const e = DesktopEntries.heuristicLookup(variants[i])
            if (e)
                return e
        }
        return null
    }

    function _build() {
        const out = []
        for (let i = 0; i < apps.length; i++) {
            const a = apps[i]
            if (typeof a === "string") {
                const e = _resolveEntry(a)
                out.push({
                    name:     e && e.name ? e.name : a,
                    iconUrl:  e && e.icon ? "image://icon/" + e.icon
                                          : "image://icon/" + a.toLowerCase().replace(/[ _]/g, '-'),
                    isCustom: false,
                    exec:     "",
                    entry:    e
                })
            } else {
                out.push({
                    name:     a.name ? a.name : (a.exec ? a.exec : "?"),
                    iconUrl:  a.icon ? "image://icon/" + a.icon
                                     : "image://icon/application-x-executable",
                    isCustom: true,
                    exec:     a.exec ? a.exec : "",
                    entry:    null
                })
            }
        }
        root.entries = out
    }

    onAppsChanged: _build()
    Component.onCompleted: _build()

    function launch(e) {
        if (!e)
            return
        if (e.isCustom) {
            if (!e.exec)
                return
            customProc.command = ["bash", "-c", e.exec + " &"]
            customProc.running = false
            customProc.running = true
        } else if (e.entry) {
            e.entry.execute()
        }
    }

    Process { id: customProc }
}
