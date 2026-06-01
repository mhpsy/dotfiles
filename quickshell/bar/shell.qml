//@ pragma UseQApplication
// QApplication mode is required for SystemTrayItem.display() — that path
// uses Qt's platform-menu (QMenu) API which only exists under QApplication.
//
// TOP-anchored bar + a single morphing popup blob — quickshell-native
// replacement for waybar.
//
// Architecture:
//
//   * ONE bar surface (WlrLayershell, Top layer, TOP-anchored, full width,
//     fixed implicitHeight=Theme.barHeight). exclusionMode: Normal + an
//     exclusiveZone publishes the bar's footprint so client windows tile
//     below it.
//
//   * ONE popup surface (Overlay layer, TOP-anchored, full width, fixed
//     implicitHeight=maxH). All popups share this surface; inside lives a
//     `blob` Item whose x / width / height / content morph between popups
//     based on PopupState.currentPopup. mask follows blob's bbox, so
//     closed → bbox 0 → entire surface click-through.
//
//     Moving the pointer directly from one pill to another never visits
//     state="" (closeTimer is stopped by every openXxx), so the blob
//     slides + resizes smoothly between pills instead of close→open.
//
//   * implicitHeight on both surfaces is bound to constants — never to
//     content. Animating wlroots layer-surface size triggers per-frame
//     reconfigure + visible jitter.
//
//   * Inside the blob, `state` ("open"/"closed") follows currentPopup.
//     Transitions use different curves per direction:
//       open  → 500ms M3 expressive with overshoot (snappy emergence)
//       close → 160ms bezier with y₂>1 (pop-back bounce)
//     Qt auto-reverses partial transitions on state flips → mid-open
//     hover-out goes straight to snappy close from current value.
//
//   * Metaball outline (top-anchored variant): clipper is wider than the
//     body by `fillet` on each side. Strip (continuous-with-bar) sits at
//     the TOP of the clipper; body occupies the rest. The two L-notches
//     between strip and body are filled by CONCAVE arcs (Counterclockwise
//     PathArc → arc bulges into the body), so the popup looks like it's
//     flowing down out of the bar.
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import "."

ShellRoot {
    Binding {
        target:   WordData
        property: "active"
        value:    PopupState.wordOpen
    }

    // Anchor the notification daemon so it's alive whenever the shell runs,
    // independent of whether the Notification pill is visible.
    readonly property var _notifAnchor: NotificationData

    // ---- bar surface (TOP) — one instance per connected screen ----
    Variants {
        model: Quickshell.screens

    WlrLayershell {
        id: bar
        required property var modelData
        screen: modelData
        namespace:     "qs-bar"
        layer:         WlrLayer.Top
        exclusionMode: ExclusionMode.Normal
        // Reserve barHeight + (2*topMargin - gapsOut) so the gap below the
        // bar (= gapsOut applied past the reserved zone) ends up equal to
        // the gap above (= barTopMargin). Visual top/bottom symmetric float.
        exclusiveZone: Theme.barHeight + Math.max(0, 2 * Theme.barTopMargin - Theme.gapsOut)
        keyboardFocus: WlrKeyboardFocus.None
        color:         "transparent"

        anchors {
            top:   true
            left:  true
            right: true
        }
        margins.top:    Theme.barTopMargin
        implicitHeight: Theme.barHeight

        Bar {
            anchors.fill: parent
            barScreen:    bar.screen ? bar.screen.name : ""
        }
    }
    }

    // ---- morphing popup surface — one per screen; only the surface whose
    //      screen matches PopupState.popupScreenName ever opens its blob ----
    Variants {
        model: Quickshell.screens

    WlrLayershell {
        id: popupSurface
        required property var modelData
        screen: modelData
        readonly property string screenName: screen ? screen.name : ""
        namespace:     "qs-bar-popup"
        layer:         WlrLayer.Overlay
        exclusionMode: ExclusionMode.Ignore
        // Keyboard focus is conditional: None for every popup EXCEPT network.
        // A permanently-OnDemand layer surface gets keyboard focus the moment
        // the pointer enters its (hover-opened) input region under
        // follow_mouse=1, swallowing keystrokes — the whole bar appears to
        // "kill" the keyboard on hover. Only NetworkCard has a focusable input
        // (wifi password), so only that popup demands focus; everything else
        // stays None and never steals the keyboard. Returns to None on close,
        // handing focus back automatically.
        keyboardFocus: PopupState.currentPopup === "network"
                       ? WlrKeyboardFocus.OnDemand
                       : WlrKeyboardFocus.None
        color:         "transparent"

        // Popup geometry. Top corners are flat (sit flush against the bar);
        // bottom corners are rounded. `pad` is the breathing room around
        // the card (both horizontal padding and the small gap at top).
        readonly property real pad:     12
        readonly property real bottomR: Theme.radius + 2
        // Generous — WordCard with hero + 10 today rows can run ~680px;
        // if the surface is shorter, the popup's rounded bottom corners
        // get clipped by the surface boundary.
        readonly property real maxH:    800

        anchors {
            top:   true
            left:  true
            right: true
        }
        // Popup sits just below the floating bar. Match its top edge to
        // the bar's actual visual bottom (barTopMargin above + barHeight).
        margins.top:    Theme.barHeight + Theme.barTopMargin
        implicitHeight: maxH

        Binding { target: PopupState; property: "weatherCardW";    value: weatherCard.implicitWidth     }
        Binding { target: PopupState; property: "weatherCardH";    value: weatherCard.implicitHeight    }
        Binding { target: PopupState; property: "wordCardW";       value: wordCard.implicitWidth        }
        Binding { target: PopupState; property: "wordCardH";       value: wordCard.implicitHeight       }
        Binding { target: PopupState; property: "audioCardW";      value: audioCard.implicitWidth       }
        Binding { target: PopupState; property: "audioCardH";      value: audioCard.implicitHeight      }
        Binding { target: PopupState; property: "brightnessCardW"; value: brightnessCard.implicitWidth  }
        Binding { target: PopupState; property: "brightnessCardH"; value: brightnessCard.implicitHeight }
        Binding { target: PopupState; property: "updatesCardW";    value: updatesCard.implicitWidth     }
        Binding { target: PopupState; property: "updatesCardH";    value: updatesCard.implicitHeight    }
        Binding { target: PopupState; property: "bluetoothCardW";  value: bluetoothCard.implicitWidth   }
        Binding { target: PopupState; property: "bluetoothCardH";  value: bluetoothCard.implicitHeight  }
        Binding { target: PopupState; property: "networkCardW";    value: networkCard.implicitWidth     }
        Binding { target: PopupState; property: "networkCardH";    value: networkCard.implicitHeight    }
        Binding { target: PopupState; property: "systemCardW";     value: systemCard.implicitWidth      }
        Binding { target: PopupState; property: "systemCardH";     value: systemCard.implicitHeight     }
        Binding { target: PopupState; property: "caffeineCardW";   value: caffeineCard.implicitWidth    }
        Binding { target: PopupState; property: "caffeineCardH";   value: caffeineCard.implicitHeight   }
        Binding { target: PopupState; property: "workspaceCardW";  value: workspaceCard.implicitWidth   }
        Binding { target: PopupState; property: "workspaceCardH";  value: workspaceCard.implicitHeight  }
        Binding { target: PopupState; property: "clockCardW";      value: clockCard.implicitWidth       }
        Binding { target: PopupState; property: "clockCardH";      value: clockCard.implicitHeight      }
        Binding { target: PopupState; property: "dateCardW";       value: dateCard.implicitWidth        }
        Binding { target: PopupState; property: "dateCardH";       value: dateCard.implicitHeight       }
        Binding { target: PopupState; property: "notificationCardW"; value: notificationCard.implicitWidth  }
        Binding { target: PopupState; property: "notificationCardH"; value: notificationCard.implicitHeight }
        Binding { target: PopupState; property: "exitCardW";       value: exitCard.implicitWidth        }
        Binding { target: PopupState; property: "exitCardH";       value: exitCard.implicitHeight       }
        Binding { target: PopupState; property: "windowCardW";     value: windowCard.implicitWidth      }
        Binding { target: PopupState; property: "windowCardH";     value: windowCard.implicitHeight     }
        Binding { target: PopupState; property: "mediaCardW";      value: mediaCard.implicitWidth       }
        Binding { target: PopupState; property: "mediaCardH";      value: mediaCard.implicitHeight      }
        Binding { target: PopupState; property: "usageCardW";      value: usageCard.implicitWidth       }
        Binding { target: PopupState; property: "usageCardH";      value: usageCard.implicitHeight      }
        Binding { target: PopupState; property: "wallpaperCardW";  value: wallpaperCard.implicitWidth   }
        Binding { target: PopupState; property: "wallpaperCardH";  value: wallpaperCard.implicitHeight  }
        Binding { target: PopupState; property: "launcherCardW";   value: launcherCard.implicitWidth    }
        Binding { target: PopupState; property: "launcherCardH";   value: launcherCard.implicitHeight   }

        mask: Region { item: blob }

        Item {
            id: blob

            property real openness: 0

            state: (PopupState.currentPopup !== ""
                    && PopupState.popupScreenName === popupSurface.screenName)
                   ? "open" : "closed"
            states: [
                State { name: "open";   PropertyChanges { blob.openness: 1 } },
                State { name: "closed"; PropertyChanges { blob.openness: 0 } }
            ]
            transitions: [
                Transition {
                    to: "open"
                    NumberAnimation {
                        property: "openness"
                        duration: 500
                        easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1]
                    }
                },
                Transition {
                    to: "closed"
                    NumberAnimation {
                        property: "openness"
                        duration: 160
                        easing.bezierCurve: [0.3, 1.35, 0.35, 1, 1, 1]
                    }
                }
            ]

            anchors.top: parent.top
            // Try to center on the anchor pill; clamp to the bar's side
            // margin band so the popup never spills past the screen edge.
            x: {
                const desired = PopupState.currentAnchorX - width / 2
                const minX = Theme.barSideMargin
                const maxX = parent.width - width - Theme.barSideMargin
                return Math.max(minX, Math.min(maxX, desired))
            }
            width:  PopupState.currentCardW + 2 * popupSurface.pad
            height: (PopupState.currentCardH + 2 * popupSurface.pad) * openness

            clip: true

            // Bar-edge slab: top corners flat (flush against the bar),
            // bottom corners rounded. No metaball — every popup looks the
            // same regardless of which pill it's anchored to.
            Rectangle {
                anchors.fill: parent
                // ~85% opaque — lets a bit of wallpaper bleed through while
                // keeping dense popup text legible. alpha set on the color
                // (not the Rectangle) so child cards stay 100% opaque.
                color:   Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.85)
                topLeftRadius:     0
                topRightRadius:    0
                bottomLeftRadius:  popupSurface.bottomR
                bottomRightRadius: popupSurface.bottomR
            }

            // Card stack — both anchored to TOP of blob (popup grows down
            // from the bar), with topMargin sliding the card up out of
            // view when closed.
            //
            //   open  (offsetScale=0): topMargin = fillet  (rest position)
            //   close (offsetScale=1): topMargin = fillet - (cardH+5+fillet) = -cardH-5
            //                          → card pushed above clipper, fully clipped

            WeatherCard {
                id: weatherCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "weather" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            WordCard {
                id: wordCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                cardOpen:                 PopupState.currentPopup === "word"
                opacity:                  PopupState.currentPopup === "word" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            AudioCard {
                id: audioCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "audio" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            BrightnessCard {
                id: brightnessCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "brightness" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            UpdatesCard {
                id: updatesCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "updates" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            BluetoothCard {
                id: bluetoothCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "bluetooth" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            NetworkCard {
                id: networkCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "network" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            SystemCard {
                id: systemCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "system" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            CaffeineCard {
                id: caffeineCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "caffeine" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            WorkspacePreviewCard {
                id: workspaceCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "workspace" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            ClockCard {
                id: clockCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "clock" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            DateCard {
                id: dateCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "date" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            NotificationCard {
                id: notificationCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "notification" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            ExitCard {
                id: exitCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "exit" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            WindowCard {
                id: windowCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "window" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            MediaCard {
                id: mediaCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "media" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            UsageCard {
                id: usageCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "usage" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            WallpaperCard {
                id: wallpaperCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "wallpaper" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            LauncherCard {
                id: launcherCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "launcher" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            MouseArea {
                anchors.fill:    parent
                hoverEnabled:    true
                acceptedButtons: Qt.NoButton
                onEntered: PopupState.keepOpen()
                onExited:  PopupState.close()
            }
        }
    }
    }

    // ---- toast surface (top-right, below the bar) ----
    ToastHost {}
}
