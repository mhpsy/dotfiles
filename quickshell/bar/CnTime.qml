pragma Singleton
import QtQuick
import Quickshell

// Pins all displayed clock/date values to China Standard Time (Asia/Shanghai,
// UTC+8, no DST) regardless of the system timezone.
//
// Qt 6.11's QML JS engine silently ignores the timeZone option on
// Date.toLocaleString (same limitation that forced ClockCard's world clocks
// to shell out via TZ=). So instead we shift the epoch by the delta between
// UTC+8 and the current local offset: the returned Date's *local* getters and
// Qt.formatDateTime then read as Beijing wall time.
//
// NOTE: the returned Date has a deliberately wrong epoch — never call
// .getTime() on it for a real UNIX timestamp; use the original Date for that.
Singleton {
    function at(d) {
        return new Date(d.getTime() + (480 + d.getTimezoneOffset()) * 60000)
    }
}
