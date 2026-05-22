pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications

// Quickshell-native notification daemon — replaces swaync. Registers as the
// DBus org.freedesktop.Notifications service via NotificationServer.
//
// We keep our OWN list (`entries`) rather than using server.trackedNotifications
// directly, because freedesktop notifications carry no arrival timestamp and
// the card needs one for relative-time labels. Each entry is { notif, time }.
//
// New notifications also push a toast banner (unless DND is on) — see `toasts`.
// No persistence: both lists empty on quickshell restart.
Singleton {
    id: root

    // Toggled by the pill's right-click. When true, new notifications are
    // stored silently — no toast banner is shown (see onNotification).
    property bool dnd: false

    // [{ notif: Notification, time: <ms epoch> }, ...] — insertion order.
    property var entries: []

    // Newest-first view the card renders.
    readonly property var list: root.entries.slice().reverse()
    readonly property int count: root.entries.length

    // Notifications currently shown as toast banners — a subset of `entries`,
    // kept as a separate list. Capped at maxToasts; the oldest drops when full.
    property var toasts: []
    readonly property int maxToasts: 4

    function _remove(notif) {
        root.entries = root.entries.filter((e) => e.notif !== notif)
        root.toasts  = root.toasts.filter((e) => e.notif !== notif)
    }

    // Drop a toast banner only — the notification itself stays in `entries`
    // (the notification center). Called on toast timeout / toast ✕.
    function removeToast(notif) {
        root.toasts = root.toasts.filter((e) => e.notif !== notif)
    }

    // Dismiss one notification — dismiss() emits `closed`, which _remove()s it.
    function dismiss(notif) { if (notif) notif.dismiss() }

    function clearAll() {
        const es = root.entries.slice()
        for (let i = 0; i < es.length; i++) es[i].notif.dismiss()
    }

    function toggleDnd() { root.dnd = !root.dnd }

    // True if the notification carries a "default" action — i.e. clicking it
    // does something. Consumers use this to decide on a pointing-hand cursor.
    function hasDefault(notif) {
        if (!notif || !notif.actions) return false
        for (let i = 0; i < notif.actions.length; i++)
            if (notif.actions[i].identifier === "default") return true
        return false
    }

    // Invoke the notification's default action, then dismiss it. No-op (and no
    // dismiss) when the notification has no default action.
    function activate(notif) {
        if (!notif || !notif.actions) return
        for (let i = 0; i < notif.actions.length; i++) {
            if (notif.actions[i].identifier === "default") {
                notif.actions[i].invoke()
                notif.dismiss()
                return
            }
        }
    }

    // Resolve a usable Image source for a notification's icon, or "" if none.
    //
    // Quickshell hands named icons back as `image://icon/NAME` URLs in
    // `notif.image`. Feeding those straight to an Image hits Quickshell's icon
    // provider, which renders a magenta/black placeholder (status Ready, not
    // Error) when NAME is missing. So named icons are routed through
    // iconPath(name, true) instead, which validates and returns "" on a miss
    // — letting consumers fall back to the letter block. Inline-image URLs and
    // file paths are used as-is.
    function iconOf(notif) {
        if (!notif) return ""
        const img = notif.image || ""
        if (img !== "") {
            const prefix = "image://icon/"
            if (img.indexOf(prefix) === 0)
                return Quickshell.iconPath(img.substring(prefix.length), true)
            return img
        }
        const ai = notif.appIcon || ""
        if (ai === "") return ""
        if (ai.indexOf("/") === 0 || ai.indexOf("file:") === 0) return ai
        return Quickshell.iconPath(ai, true)
    }

    NotificationServer {
        id: server
        bodySupported:    true
        imageSupported:   true
        actionsSupported: true    // clicking a notification invokes its default action
        keepOnReload:     false   // v1: no persistence

        onNotification: function (notif) {
            // Keep the object alive after the sending app is done with it.
            notif.tracked = true

            // Replacements (replaces_id) mutate the existing Notification
            // object's properties in place — Quickshell does NOT re-emit
            // onNotification for them — so we only handle new notifications.
            notif.closed.connect(function () { root._remove(notif) })
            const entry = { notif: notif, time: Date.now() }
            root.entries = root.entries.concat([entry])

            // Push a toast unless Do-Not-Disturb is on. Keep at most maxToasts;
            // the oldest banner drops (the notification stays in `entries`).
            if (!root.dnd) {
                let t = root.toasts.concat([entry])
                if (t.length > root.maxToasts) t = t.slice(t.length - root.maxToasts)
                root.toasts = t
            }
        }
    }
}
