// Bare on/off switch: a track with a sliding knob and no label. Panel headers,
// hero rows, and other compact controls place it beside their own label so
// every switch in the shell renders the identical thing.
// The caller owns the value: bind `checked` to real state and flip it in
// response to `toggled()`. Services that already track a desired state
// optimistically (see the Tailscale service's `_desired`) get an instant knob
// throw for free, because `checked` is already the optimistic value.
// `busy` marks an operation in flight and swallows further clicks, but leaves
// hover, cursor, and tooltips alone so the control does not flicker every time
// a background refresh runs.
// The cursor is a ring drawn outside the track rather than a state on the
// track itself: themes give normal chrome a stronger border than hover-cursor
// (0.4 vs 0.25 by default), which is right for controls that are borderless at
// rest but would make a bordered track go *fainter* under the cursor. On the
// panel background the ring reads immediately. `cursorRing` follows
// `interactive` — a switch whose surrounding row owns the click owns the
// cursor too.

import QtQuick
import qs.Commons
import qs.fx

// `rounded` keeps the track and knob on the shared content squircle system.
// Callers may still opt out for an intentionally square switch.
Item {
    id: root

    property bool checked: false
    property bool busy: false
    // Off when a surrounding row owns the click and the switch is display-only.
    property bool interactive: true
    // Panel-cursor flag. Same role as Button.hasCursor: panels with their own
    // keyboard cursor bind this to drive the highlight separately from hover.
    property bool hasCursor: false
    // Opt-out for keyboard-driven panels that already route the pointer into
    // their own cursor (onHovered → selectedIndex): false lights the ring
    // from `hasCursor` alone, so hover and the keyboard cursor never light two
    // controls at once. Same contract as Ui/InteractiveContainer.hoverPaints;
    // Ui/ListItem never reads the pointer at all.
    property bool hoverPaints: true
    property bool cursorRing: interactive
    property int cursorPad: Style.space(6)
    property bool rounded: Style.contentCornerRadius > 0
    property color foreground: Color.foreground
    property color accent: Color.accent
    readonly property alias containsMouse: mouse.containsMouse
    readonly property bool hot: hasCursor || (hoverPaints && mouse.containsMouse)
    readonly property var _ringSpec: Border.controlSpec("hover-cursor", root.foreground, root.accent)
    readonly property var _trackSpec: Border.controlSpec(root.checked ? "selected" : "normal", root.foreground, root.accent)
    // Border inks are animated like the fills next to them; widths stay put
    // (BorderSurface never animates width).
    property color _ringInk: root.hot ? Border.color(_ringSpec) : Util.alpha(Border.color(_ringSpec), 0)
    property color _trackInk: Border.color(_trackSpec)
    // `trackHeight` is settable so a compact placement — a switch riding a panel
    // section header, say — can ask for a genuinely smaller control instead of
    // scaling a big one down, which lands the track and knob on fractional pixels
    // and blurs their edges. The derived sizes only carry floors low enough to
    // stay out of an override's way; at the default track height each one is
    // already above its floor, so nothing about the normal switch changes.
    property int trackHeight: Math.max(22, Math.round(Style.spacing.controlHeight * 0.55))
    property int trackWidth: Math.round(trackHeight * 1.9)
    property int knobSize: Math.max(6, Math.round(trackHeight * 0.72))
    property int knobInset: Math.max(1, Math.round((trackHeight - knobSize) / 2))
    readonly property int _pad: cursorRing ? cursorPad : 0

    signal toggled()
    signal hovered(bool isHovered)

    implicitWidth: trackWidth + _pad * 2
    implicitHeight: trackHeight + _pad * 2

    BorderSurface {
        anchors.fill: parent
        visible: root.cursorRing
        color: "transparent"
        radius: Style.contentCornerRadius
        borderSpec: ({
            "color": root._ringInk,
            "widths": root._ringSpec.widths,
            "gradient": root.hot ? root._ringSpec.gradient : ({ "colors": [], "angle": 0, "enabled": false })
        })
    }

    BorderSurface {
        id: track

        width: root.trackWidth
        height: root.trackHeight
        anchors.centerIn: parent
        radius: root.rounded ? height / 2 : 0
        color: root.checked ? Style.selectedFillFor(root.foreground, root.accent) : Style.normalFillFor(root.foreground, root.accent)
        borderSpec: ({
            "color": root._trackInk,
            "widths": root._trackSpec.widths,
            "gradient": root._trackSpec.gradient
        })

        SquircleSurface {
            width: root.knobSize
            height: root.knobSize
            radius: root.rounded ? Style.contentCornerRadius : 0
            power: 4
            x: root.checked ? track.width - width - root.knobInset : root.knobInset
            anchors.verticalCenter: parent.verticalCenter
            color: root.checked ? Style.selectedStateColor(root.foreground, root.accent) : Qt.darker(root.foreground, 1.25)

            Behavior on x {
                NumberAnimation {
                    duration: Math.round(Style.animationDuration * 0.4)
                    easing.type: Easing.OutCubic
                }

            }

            Behavior on color {
                ColorAnimation {
                    duration: Math.round(Style.animationDuration * 0.4)
                    easing.type: Easing.OutCubic
                }

            }

        }

        Behavior on color {
            ColorAnimation {
                duration: Math.round(Style.animationDuration * 0.4)
                easing.type: Easing.OutCubic
            }

        }

    }

    Behavior on _ringInk {
        ColorAnimation {
            duration: Math.round(Style.animationDuration * 0.2)
            easing.type: Easing.OutCubic
        }

    }

    Behavior on _trackInk {
        ColorAnimation {
            duration: Math.round(Style.animationDuration * 0.4)
            easing.type: Easing.OutCubic
        }

    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onContainsMouseChanged: root.hovered(containsMouse)
        onClicked: {
            if (!root.busy) {
                root.toggled();
            }
        }
    }

}
