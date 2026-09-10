// A section container that acknowledges the pointer without being a button:
// nothing at rest, the quiet panel hover wash plus a 1px hover-cursor border
// while the pointer is anywhere inside. Calendar cards are the canonical
// user. Pointer tracking is self-contained; panels with a keyboard-cursor
// model may additionally light the section through `hasCursor`. Sections
// never carry selection ("current") paint — that language belongs to
// Ui/ListItem alone.
import QtQuick
import qs.Commons

BorderSurface {
    id: root

    property color foreground: Color.foreground
    property color accent: Color.accent2
    property color fill: Style.panelHoverFill
    property bool hasCursor: false

    readonly property alias hovered: hoverHandler.hovered
    readonly property bool hot: hoverHandler.hovered || hasCursor

    radius: Style.cornerRadius
    color: hot ? fill : "transparent"
    borderSpec: hot ? Border.controlSpec("hover-cursor", foreground, accent) : Border.none()

    Behavior on color {
        ColorAnimation {
            duration: Math.round(Style.animationDuration * 0.2)
        }

    }

    HoverHandler {
        id: hoverHandler
    }

}
