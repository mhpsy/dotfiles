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
        // width:0 by default = invisible at startup before any pill seeds.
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
                    onClicked: Hyprland.dispatch("hl.dsp.focus({ workspace = " + modelData.id + " })")
                    onEntered: {
                        PopupState.workspaceAnchorX = pill.mapToItem(null, pill.width / 2, 0).x
                        PopupState.openWorkspace(modelData.id.toString())
                    }
                    onExited: PopupState.closeWorkspace()
                }

                // Publish geometry to the root so the indicator springs to
                // the active pill. Four triggers — flips active, layout
                // x changes, width changes (the Layout.preferredWidth
                // Behavior animates between 40 and the tight value, and
                // the indicator should follow that growth/shrink), and
                // initial completion for seeding the first frame.
                onIsActiveChanged: if (isActive) { root.activePillX = x; root.activePillWidth = width }
                onXChanged:        if (isActive) root.activePillX     = x
                onWidthChanged:    if (isActive) root.activePillWidth = width
                Component.onCompleted: if (isActive) { root.activePillX = x; root.activePillWidth = width }
            }
        }
    }
}
