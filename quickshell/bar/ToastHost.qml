import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// Toast surface — a fixed-size overlay layer anchored top-right, just below
// the bar. New notifications (when DND is off) appear here as stacked
// banners. The surface size is FIXED — never bind it to content; animating a
// wlroots layer surface causes per-frame reconfigure jitter. `mask` follows
// the toast stack, so empty area stays click-through.
WlrLayershell {
    id: toastSurface
    namespace:     "qs-bar-toast"
    layer:         WlrLayer.Overlay
    exclusionMode: ExclusionMode.Ignore
    keyboardFocus: WlrKeyboardFocus.None
    color:         "transparent"

    anchors { top: true; right: true }
    margins.top:   Theme.barHeight + Theme.barTopMargin + 6
    margins.right: 12
    // Fixed constants. Width = toast (320) + slack for the slide-in overshoot.
    // Height = room for 4 stacked toasts. Never content-bound.
    implicitWidth:  360
    implicitHeight: 560

    mask: Region { item: stack }

    Column {
        id: stack
        anchors { top: parent.top; right: parent.right }
        width:   320
        spacing: 8

        // New toast: slide in from the right + fade in. The x:36 start sits
        // partly past the surface's right edge (implicitWidth 360, Column 320,
        // right-anchored) — the surface boundary clips it, giving a clean
        // slide-in-from-edge. Keep x's start below (360 - 320).
        add: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 240 }
                NumberAnimation {
                    property: "x"; from: 36; to: 0; duration: 320
                    easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1]
                }
            }
        }
        // A toast above was removed: the rest slide up into place.
        // Column only ever changes a child's y; x stays 0.
        //
        // A Column positioner has NO `remove` transition (that exists only on
        // views like ListView). The leaving toast therefore animates its own
        // slide-out inside ToastItem, then drops itself from
        // NotificationData.toasts — which is what triggers this `move`.
        move: Transition {
            NumberAnimation {
                properties: "y"; duration: 280
                easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1]
            }
        }

        Repeater {
            model:    NotificationData.toasts
            delegate: ToastItem {}
        }
    }
}
