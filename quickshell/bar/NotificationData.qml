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
// No toast banners (v1): new notifications are stored silently. No persistence:
// the list empties on quickshell restart.
Singleton {
    id: root

    // Forward-prep for a future toast feature; toggled by the pill's right-click.
    // Has no functional effect yet (nothing to suppress without toasts).
    property bool dnd: false

    // [{ notif: Notification, time: <ms epoch> }, ...] — insertion order.
    property var entries: []

    // Newest-first view the card renders.
    readonly property var list: root.entries.slice().reverse()
    readonly property int count: root.entries.length

    function _remove(notif) {
        root.entries = root.entries.filter((e) => e.notif !== notif)
    }

    // Dismiss one notification — dismiss() emits `closed`, which _remove()s it.
    function dismiss(notif) { if (notif) notif.dismiss() }

    function clearAll() {
        const es = root.entries.slice()
        for (let i = 0; i < es.length; i++) es[i].notif.dismiss()
    }

    function toggleDnd() { root.dnd = !root.dnd }

    NotificationServer {
        id: server
        bodySupported:    true
        imageSupported:   true
        actionsSupported: false   // v1: no action buttons
        keepOnReload:     false   // v1: no persistence

        onNotification: function (notif) {
            // Keep the object alive after the sending app is done with it.
            notif.tracked = true

            const existing = root.entries.find((e) => e.notif === notif)
            if (existing) {
                // Same object re-fired (replaces_id) — just refresh its time.
                existing.time = Date.now()
                root.entries = root.entries.slice()
            } else {
                notif.closed.connect(function () { root._remove(notif) })
                root.entries = root.entries.concat([{ notif: notif, time: Date.now() }])
            }
        }
    }
}
