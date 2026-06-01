import QtQuick
import QtQuick.Layouts
import "."
import "./modules"

// Bar root is a transparent Item that fills the layer-shell surface; the
// actual bar background is an inset Rectangle (`bg`) with horizontal
// barSideMargins, so the bar floats free from the screen edges. RowLayouts
// anchor to `bg` (not the root), and use Theme.barInnerPad so module
// content sits comfortably inside the rounded box.
//
// Layout follows waybar: workspaces CENTER, info modules LEFT, status /
// system modules RIGHT.
Item {
    id: root

    // Name of the screen this bar instance lives on (set by shell.qml from
    // the layer-shell surface's screen). Used to tell PopupState which
    // screen's popup should open.
    property string barScreen: ""

    // Any pointer activity on this bar claims the popup for this screen.
    // Pill opens are always preceded by a hover, so this reliably tracks
    // the focused bar.
    HoverHandler {
        onHoveredChanged: if (hovered) PopupState.popupScreenName = root.barScreen
    }

    Rectangle {
        id: bg
        anchors {
            fill:        parent
            leftMargin:  Theme.barSideMargin
            rightMargin: Theme.barSideMargin
        }
        // ~85% opaque surface — lets a bit of wallpaper bleed through without
        // hurting text contrast. opacity is set on the COLOR (alpha) rather
        // than the whole Rectangle so child modules (text/pills) stay 100%
        // legible.
        color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.6)
    }

    // ---- LEFT: time + content modules ----
    RowLayout {
        anchors {
            left:           bg.left
            leftMargin:     Theme.barInnerPad
            verticalCenter: bg.verticalCenter
        }
        spacing: Theme.gap

        Clock {}
        DatePill {}
        SpecialButton { name: "entertainment"; icon: "";    label: "DOCS" }
        SpecialButton { name: "drawer";        icon: ""; label: "DEV"  }
        SpecialButton { name: "chat";          icon: "";   label: "CHAT" }
        Launcher {}
        Weather {}
        Quotes {}
        Media {}
        ActiveWindow { Layout.maximumWidth: 360 }
    }

    // ---- CENTER: workspaces ----
    RowLayout {
        anchors {
            horizontalCenter: bg.horizontalCenter
            verticalCenter:   bg.verticalCenter
        }
        spacing: Theme.gap

        Workspaces {}
    }

    // ---- RIGHT: status / system modules ----
    RowLayout {
        anchors {
            right:          bg.right
            rightMargin:    Theme.barInnerPad
            verticalCenter: bg.verticalCenter
        }
        spacing: Theme.gap

        Updates {}
        Caffeine {}
        Brightness {}
        Wallpaper {}
        Audio {}
        Bluetooth {}
        Battery {}
        Network {}
        SystemMonitor {}
        Usage {}
        Tray {}
        Notification {}
        Exit {}
    }
}
