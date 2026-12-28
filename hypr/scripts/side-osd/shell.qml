// side-osd — the volume, microphone and brightness bands along the bottom
// edge, a strip's hover away. it runs as its own quickshell instance, from a
// path lucid's updater never touches: that one replaces ~/.config/quickshell
// wholesale, so anything added in there would be gone after an update.
//
// hover the strip and the card rises from the bottom; the wheel moves a band
// in ten percent steps, a click on a band jumps to it, a click on the volume
// knob mutes, a click on the microphone knob toggles the mute. brightness
// follows whatever the machine offers: a real backlight through
// brightnessctl, or ddcutil for a desktop monitor. each screen's strip
// resolves its own ddc bus, so one display's band never moves the other's.
// with neither, its band steps aside and the card shows the sound alone.
//
// while a window is fullscreen on a screen, that screen's strip is dead: an
// empty mask takes it out of the input region and the hover handlers go with
// it, so a game or a film never sees the pointer wake the card. hyprland's
// own fullscreen event keeps the flag live; nothing polls.
//
// the palette (Scheme), the design tokens (Style) and the three providers
// (Volume, Microphone, Brightness) live in their own files beside this one.

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs

ShellRoot {
    id: root

    // a notch of the wheel: ten percent, the step lucid's osd uses
    readonly property int step: 10

    // ── the windows ───────────────────────────────────────────────────────
    // one strip and one card per screen. both windows are fully transparent;
    // only the bands themselves draw, so there is no card to give the
    // surface away when the pointer is elsewhere
    Variants {
        id: perScreenVariants

        model: Quickshell.screens

        // a Scope, not a PanelWindow: a bare window here would map a 100x100
        // surface in the middle of the screen (the white square)
        Scope {
            id: perScreen

            required property var modelData

            property bool shown: false
            readonly property var screen: perScreen.modelData

            // this screen's own brightness device, resolved by its output name
            Brightness {
                id: bright

                screenName: perScreen.screen ? perScreen.screen.name : ""
            }

            // hyprland's view of this screen. a fullscreen client on its
            // active workspace means a game or a film owns the display, and
            // hasFullscreen is kept live by hyprland's fullscreen event
            readonly property var hyprMonitor: Hyprland.monitorFor(perScreen.screen)
            readonly property bool fullscreenUp: !!hyprMonitor
                && !!hyprMonitor.activeWorkspace
                && !!hyprMonitor.activeWorkspace.hasFullscreen

            // a fullscreen client switching on while the card is out: put it
            // away at once, the same as if the pointer had left the strip
            onFullscreenUpChanged: {
                if (perScreen.fullscreenUp)
                    perScreen.shown = false;
            }

            onShownChanged: {
                if (perScreen.shown)
                    bright.read();
            }

            // the strip is the whole trigger: a finger of the bottom edge,
            // centred under the bands. it draws nothing at all — fully
            // transparent, even on hover — so dark wallpapers never show a
            // block where the bands will appear
            PanelWindow {
                id: stripWin

                screen: perScreen.screen
                implicitWidth: Style.dp(280)
                implicitHeight: 12
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "lucid-side-osd"
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                anchors {
                    bottom: true
                }
                margins.bottom: 0

                // fullscreen here: a mask with no area pulls the whole strip
                // out of the surface's input region, so hyprland hands the
                // pointer to the game instead of waking the bands
                mask: perScreen.fullscreenUp ? stripDead : null

                Region {
                    id: stripDead
                }

                Item {
                    anchors.fill: parent

                    HoverHandler {
                        id: stripHover

                        enabled: !perScreen.fullscreenUp

                        onHoveredChanged: {
                            if (hovered)
                                perScreen.shown = true;
                            else if (!cardHover.hovered)
                                perScreen.shown = false;
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: !perScreen.fullscreenUp
                        // the wheel over the strip is the volume, the band
                        // the band lucid puts in the same place
                        onWheel: (wheel) => {
                            if (wheel.angleDelta.y === 0 && wheel.pixelDelta.y === 0)
                                return;

                            const up = wheel.angleDelta.y > 0 || (wheel.angleDelta.y === 0 && wheel.pixelDelta.y > 0);
                            Volume.adjust(up ? root.step : -root.step);
                        }
                    }
                }
            }

            // the card window. it stays mapped, so the rise in and out can be
            // animated, and an empty mask keeps it from taking a click while
            // it is away. the window itself is transparent: the bands are the
            // only thing that draws
            PanelWindow {
                id: cardWin

                screen: perScreen.screen
                implicitWidth: card.width + Style.dp(16)
                implicitHeight: card.height + Style.dp(16)
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "lucid-side-osd"
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                mask: perScreen.shown && !perScreen.fullscreenUp ? null : cardPass
                anchors {
                    bottom: true
                }
                margins.bottom: 6

                Region {
                    id: cardPass
                }

                Item {
                    anchors.fill: parent

                    HoverHandler {
                        id: cardHover

                        enabled: !perScreen.fullscreenUp

                        onHoveredChanged: {
                            if (hovered)
                                perScreen.shown = true;
                            else if (!stripHover.hovered)
                                perScreen.shown = false;
                        }
                    }

                    // a transparent host: no fill, no border, no radius of its
                    // own. it only positions the bands and carries the rise
                    Item {
                        id: card

                        anchors.horizontalCenter: parent.horizontalCenter
                        width: column.implicitWidth
                        height: column.implicitHeight
                        y: perScreen.shown ? Style.dp(8) : cardWin.height

                        Behavior on y {
                            NumberAnimation {
                                duration: 240
                                easing.type: Easing.OutCubic
                            }
                        }

                        Column {
                            id: column

                            anchors.centerIn: parent
                            spacing: Style.dp(14)

                            Band {
                                visible: Microphone.present
                                value: Microphone.percent / 100
                                glyph: Microphone.muted ? "mic_off" : "mic"
                                dim: Microphone.muted

                                onMoved: (v) => Microphone.setPercent(Math.round(v * 100))
                                onBumped: (delta) => Microphone.adjust(delta)
                                onTapped: Microphone.toggleMute()
                            }

                            Band {
                                visible: bright.available
                                value: bright.percent / 100
                                glyph: "brightness_5"

                                onMoved: (v) => bright.setPercent(Math.round(v * 100))
                                onBumped: (delta) => bright.setPercent(bright.percent + delta)
                                onReleased: bright.read()
                            }

                            Band {
                                value: Volume.percent / 100
                                glyph: Volume.muted ? "volume_off" : "volume_up"
                                dim: Volume.muted

                                onMoved: (v) => Volume.setPercent(Math.round(v * 100))
                                onBumped: (delta) => Volume.adjust(delta)
                                onTapped: Volume.toggleMute()
                            }
                        }
                    }
                }
            }
        }
    }
}
