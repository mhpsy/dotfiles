import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import "."

// A single toast banner (design B: rounded card + bottom countdown bar).
// Lives inside ToastHost's stacking Column — entrance + reposition motion is
// handled by that Column's add/move transitions. This file owns content, the
// 5s countdown, hover-pause, click handling, and its own slide-out exit
// (a Column positioner has no `remove` transition).
Item {
    id: toast
    required property var modelData
    readonly property var  notif:    modelData.notif
    readonly property bool critical: notif.urgency === NotificationUrgency.Critical

    implicitWidth:  320
    implicitHeight: bg.implicitHeight

    // Countdown 1 -> 0 over 5s; drives the progress bar. Critical toasts never
    // count down — they persist until manually dismissed.
    property real progress: 1
    // Set once the slide-out exit has begun, so dismiss() runs only once.
    property bool dismissing: false

    NumberAnimation {
        id: countdown
        target:   toast
        property: "progress"
        from: 1; to: 0
        duration: 5000
        onFinished: toast.dismiss()
    }
    Component.onCompleted: if (!toast.critical) countdown.start()

    // Slide-out + fade exit. The Column has no `remove` transition, so the
    // toast animates its OWN dismissal here, then drops itself from
    // NotificationData.toasts — which destroys this delegate.
    ParallelAnimation {
        id: exitAnim
        NumberAnimation { target: toast; property: "opacity"; to: 0; duration: 200 }
        NumberAnimation {
            target: toast; property: "x"; to: 56; duration: 240
            easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1]
        }
        onFinished: NotificationData.removeToast(toast.notif)
    }

    // Begin dismissal — used by the countdown finishing and the ✕ button.
    function dismiss() {
        if (toast.dismissing) return
        toast.dismissing = true
        countdown.stop()
        exitAnim.start()
    }

    // Pause the countdown while the pointer is anywhere over the toast.
    // HoverHandler reports hover regardless of child MouseAreas.
    HoverHandler {
        id: hover
        // pause()/resume() on a never-started animation (critical toasts never
        // start the countdown) is a documented no-op, but gate it explicitly
        // so the intent is clear.
        onHoveredChanged: {
            if (!toast.critical)
                hover.hovered ? countdown.pause() : countdown.resume()
        }
    }

    Rectangle {
        id: bg
        // toast has no explicit width/height (it's a Column delegate sized by
        // implicit*), so bg drives the size: width tracks toast.width, height
        // falls out of implicitHeight below.
        width:  toast.width
        radius: 13
        // Near-opaque — toasts can land over bright windows; keep text crisp.
        color:  Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.92)
        implicitHeight: rowLayout.implicitHeight + 22

        // body click → trigger the notification's default action
        MouseArea {
            anchors.fill: parent
            cursorShape:  NotificationData.hasDefault(toast.notif)
                          ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked:    NotificationData.activate(toast.notif)
        }

        RowLayout {
            id: rowLayout
            anchors {
                left:  parent.left;  right: parent.right
                top:   parent.top
                leftMargin: 12; rightMargin: 12; topMargin: 11
            }
            spacing: 9

            // app icon: notification image > themed app icon > first-letter block
            Item {
                Layout.preferredWidth:  30
                Layout.preferredHeight: 30
                Layout.alignment:       Qt.AlignTop

                readonly property string img: toast.notif.image || ""
                readonly property string ipath:
                    toast.notif.appIcon
                        ? Quickshell.iconPath(toast.notif.appIcon, true)
                        : ""

                Rectangle {
                    anchors.fill: parent
                    radius:  8
                    color:   Theme.primaryContainer
                    visible: parent.img === "" && parent.ipath === ""
                    Text {
                        anchors.centerIn: parent
                        text:  (toast.notif.appName || "?").charAt(0).toUpperCase()
                        color: Theme.fgPrimaryContainer
                        font.family:    Theme.uiFont
                        font.pixelSize: 13
                        font.bold:      true
                    }
                }
                Image {
                    anchors.fill: parent
                    source:   parent.img !== "" ? parent.img : parent.ipath
                    visible:  (parent.img !== "" || parent.ipath !== "") && status !== Image.Error
                    fillMode: Image.PreserveAspectFit
                    sourceSize.width:  30
                    sourceSize.height: 30
                }
            }

            // text column
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    Layout.fillWidth: true
                    text:           (toast.notif.appName || "通知").toUpperCase()
                    color:          toast.critical ? Theme.error : Theme.primary
                    font.family:    Theme.uiFont
                    font.pixelSize: 9
                    font.weight:    Font.DemiBold
                    elide:          Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text:           toast.notif.summary || toast.notif.appName || "通知"
                    color:          Theme.fgSurface
                    font.family:    Theme.uiFont
                    font.pixelSize: 12
                    font.bold:      true
                    elide:          Text.ElideRight
                }
                Text {
                    Layout.fillWidth:  true
                    visible:           text !== ""
                    text:              (toast.notif.body || "").replace(/\n/g, " ")
                    color:             Theme.fgSurfaceVariant
                    font.family:       Theme.uiFont
                    font.pixelSize:    11
                    wrapMode:          Text.Wrap
                    maximumLineCount:  2
                    elide:             Text.ElideRight
                }
            }

            // dismiss this toast (the notification stays in the center)
            Text {
                Layout.alignment: Qt.AlignTop
                text:           "✕"
                color:          xMA.containsMouse ? Theme.error : Theme.outline
                font.family:    Theme.uiFont
                font.pixelSize: 11
                MouseArea {
                    id: xMA
                    anchors.fill:    parent
                    anchors.margins: -5
                    hoverEnabled:    true
                    cursorShape:     Qt.PointingHandCursor
                    onClicked:       toast.dismiss()
                }
            }
        }

        // countdown progress bar — hidden for critical toasts
        Rectangle {
            visible:        !toast.critical
            anchors.bottom: parent.bottom
            anchors.left:   parent.left
            height: 3
            width:  bg.width * toast.progress
            color:  Theme.primary
            radius: 1.5
        }
    }
}
