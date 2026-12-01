// A section container that acknowledges the pointer without being a button:
// nothing at rest, the quiet panel hover wash plus a 1px hover-cursor border
// while the pointer is anywhere inside. Calendar cards are the canonical
// user. Pointer tracking is self-contained; panels with a keyboard-cursor
// model may additionally light the section through `hasCursor`. Sections
// never carry selection ("current") paint — that language belongs to
// Ui/ListItem alone.
//
// One highlight on screen: a keyboard-driven panel that already routes the
// pointer into its own cursor (onHovered → selectedIndex, the Ui/ListItem
// contract) sets `hoverPaints: false`, so the section lights from `hasCursor`
// alone and a pointer parked over one section cannot keep it lit while the
// keyboard cursor sits on another. The default keeps standalone sections
// (calendar cards) lighting straight from the pointer.
import QtQuick
import qs.Commons

BorderSurface {
    id: root

    property color foreground: Color.foreground
    property color accent: Color.accent2
    property color fill: Style.panelHoverFill
    property bool hasCursor: false
    // See the header: false = the panel's cursor is the only painter.
    property bool hoverPaints: true

    readonly property alias hovered: hoverHandler.hovered
    readonly property bool hot: (hoverPaints && hoverHandler.hovered) || hasCursor
    readonly property var _hotSpec: Border.controlSpec("hover-cursor", foreground, accent)
    // The stroke keeps its hover-cursor width at rest and only its ink fades,
    // so the border ramps with the wash instead of switching on a frame ahead
    // of it (BorderSurface deliberately never animates width).
    property color _borderInk: hot ? Border.color(_hotSpec) : Util.alpha(Border.color(_hotSpec), 0)

    radius: Style.cornerRadius
    color: hot ? fill : "transparent"
    borderSpec: ({
        "color": _borderInk,
        "widths": _hotSpec.widths,
        "gradient": hot ? _hotSpec.gradient : ({ "colors": [], "angle": 0, "enabled": false })
    })

    Behavior on color {
        ColorAnimation {
            duration: Math.round(Style.animationDuration * 0.2)
            easing.type: Easing.OutCubic
        }

    }

    Behavior on _borderInk {
        ColorAnimation {
            duration: Math.round(Style.animationDuration * 0.2)
            easing.type: Easing.OutCubic
        }

    }

    HoverHandler {
        id: hoverHandler
    }

}
