// The shell's list row — the "signal rail" treatment. Contract: rows must NOT
// read `containsMouse` for color/border. Mouse hover updates the panel's
// cursor state at the root; visuals derive from `hasCursor` / `current`.
// That's what guarantees a single highlight on screen at any time across
// keyboard and mouse.
// States:
//   rest    — nothing; the list surface shows through
//   cursor  — the quiet panel hover wash plus the rail in its hover state:
//             active accent/glow, 3px square compact or 4px wide and
//             parent-height minus 32px large
//   current — the charged rail (IndicatorLine — the bar underline turned
//             vertical, same accent1 ink, same glitch palette, same
//             80%-of-content extent) glowing like a lit Button border, plus
//             the row's own accent2 energy bleeding in as a horizontal
//             gradient; the cursor arriving on a current row stretches the
//             rail and brightens the bleed
// `contentColor` is the row's advisory ink — foreground until the row is
// current, then accent. Callers that render text should bind to it.
// LAYOUT. Every row in the shell has the same four bands, left to right:
//   [indicator] [icon slot] [content slot] [end-icon slot]
// Callers fill the slots and never position them:
//   ListItem {
//       icon: Text { anchors.centerIn: parent; text: "󰤨" }
//       content: Column { anchors.verticalCenter: parent.verticalCenter
//                         width: parent.width }
//       endIcon: Text { anchors.centerIn: parent; text: "›" }
//       MouseArea { anchors.fill: parent }  // non-slot children cover the row
//   }
// Slot children are sized by the slot: fill it (`anchors.fill: parent`) or
// centre in it. Both icon slots collapse to zero width when empty, so a row
// without an icon needs no special case. Every horizontal measurement lives
// in the geometry tokens below — edit spacing there, once, for the whole
// shell.
// NOTE: `icon` is a slot name, so a row that also wants a string role for
// its glyph must call it something else — `glyph` is the name already used
// for that in plugins/menu.

// `contentX` / `contentWidth` publish the resolved content band for the rare
// caller that must position something itself.
import qs.fx
import QtQuick
import qs.Commons

BorderSurface {
    id: root

    // A row the model just inserted eases in (Ui/RowFadeIn); inert unless this
    // row is the view's delegate.
    ListView.onAdd: arrive.restart()
    GridView.onAdd: arrive.restart()

    property bool hasCursor: false
    property bool current: false
    property color foreground: Color.foreground
    property color accent1: Color.accent1
    property color accent2: Color.accent2
    property color fill: Style.panelHoverFill
    readonly property color contentColor: current ? accent2 : foreground
    // ------------------------------------------------------------ slots
    // Deliberately not `default`: inline children (MouseArea, HoverHandler,
    // tooltips) stay parented to the row so they still cover its full width.
    property alias icon: iconSlot.data
    property alias content: contentSlot.data
    property alias endIcon: endSlot.data
    // -------------------------------------------------------- row size
    // Two sizes, because the shell has two kinds of list:
    //   "compact" — the dense rows in bar panels (audio, network, bluetooth,
    //               tailscale, monitor, clipboard, dropdowns)
    //   "large"   — the app launcher and the omarchy menu, where a row is a
    //               primary target rather than a settings line
    // Size drives geometry here and publishes the matching type sizes below;
    // callers bind their fonts to those instead of picking their own.
    property string size: "compact"
    readonly property bool large: size === "large"
    readonly property int iconFontSize: large ? Style.font.iconLarge : Style.font.icon
    readonly property int labelFontSize: large ? Style.font.heading : Style.font.body
    readonly property int detailFontSize: large ? Style.font.bodySmall : Style.font.caption
    // Default row height for the size. Callers that must size a row to its
    // own content still set `height` / `implicitHeight` themselves.
    property real rowHeight: large ? Style.space(44) : Style.spacing.panelRowHeight
    // -------------------------------------------------- geometry tokens
    // The one place row spacing is defined. `Style.space()` keeps every
    // value on the shared spacing scale.
    // Left edge to the indicator, and the indicator's own width.
    property real indicatorInset: Style.space(6)
    property real indicatorWidth: Style.space(2)
    // Gap between any two adjacent bands.
    property real slotGap: large ? Style.space(10) : Style.space(8)
    // Icon slots. The leading one is a fixed column so labels line up down
    // the list; the trailing one hugs its content.
    property real iconSlotWidth: large ? Style.space(36) : Style.space(24)
    property real endSlotWidth: endSlot.childrenRect.width
    // Right edge padding after the last band.
    property real endPadding: Style.space(10)
    // Slots collapse when empty, so a row without icons needs no special
    // case. Callers may pin either flag when children come and go.
    property bool iconVisible: iconSlot.children.length > 0
    property bool endIconVisible: endSlot.children.length > 0
    readonly property real _iconBand: iconVisible ? iconSlotWidth + slotGap : 0
    readonly property real _endBand: endIconVisible ? endSlotWidth + slotGap : 0
    // Settable, not readonly: square grid cells (the emoji picker) override
    // both to centre their glyph across the whole cell.
    property real contentX: indicatorInset + indicatorWidth + slotGap + _iconBand
    property real contentWidth: Math.max(0, width - contentX - _endBand - endPadding)
    // The rail chrome loads on a row's first cursor visit or selection and
    // stays for the close animation; rows never touched pay nothing
    // (Ui/Button's glow pattern).
    property bool _railAwake: false
    // The rail's construct intro is for a row *becoming* current or cursor
    // while resident. A row that is created already lit — a delegate rebuilt
    // by model churn (filtering, reorder, a device list refresh) — was lit a
    // frame ago under another delegate, so replaying the intro from zero reads
    // as a flash. Such rows snap to their lit state unless the host opts back
    // in with `introOnCreate: true`.
    property bool introOnCreate: false
    // Evaluated at creation, frozen in Component.onCompleted (a plain
    // assignment breaks the binding) so later state changes cannot touch it.
    property bool _bornLit: (current || hasCursor) && !introOnCreate

    // Rows are content surfaces inside a panel, so they share the content
    // radius token with every other control (Commons/Style.qml).
    radius: Style.cornerRadius
    implicitHeight: rowHeight
    color: (hasCursor && !current) ? fill : "transparent"
    borderSpec: Border.none()
    onCurrentChanged: {
        if (current)
            _railAwake = true;

    }
    onHasCursorChanged: {
        if (hasCursor)
            _railAwake = true;

    }
    Component.onCompleted: {
        _bornLit = _bornLit;
        if (current || hasCursor)
            _railAwake = true;

    }

    // The three content bands, stacked above the rail chrome (declared
    // below at the default z) so the accent bleed never washes over slot
    // content. `z: 1` also puts slot children above the caller's inline
    // children: a row-spanning MouseArea then cannot steal clicks from an
    // interactive end icon, while still receiving everything outside the
    // slots — plain slot Items do not take input themselves.
    Item {
        id: iconSlot

        z: 1
        visible: root.iconVisible
        width: root.iconSlotWidth
        height: parent.height
        x: root.indicatorInset + root.indicatorWidth + root.slotGap
        y: 0
    }

    Item {
        id: contentSlot

        z: 1
        width: root.contentWidth
        height: parent.height
        x: root.contentX
        y: 0
    }

    Item {
        id: endSlot

        z: 1
        visible: root.endIconVisible
        width: root.endSlotWidth
        height: parent.height
        x: Math.max(0, root.width - root.endPadding - width)
        y: 0
    }

    Loader {
        anchors.fill: parent
        active: root._railAwake

        sourceComponent: Item {
            id: selectionChrome

            // SquircleClipHost shadows the `root` id with its own theme-host
            // property, so its bindings read the row through these.
            readonly property real clipRadius: root.radius
            readonly property real bleedOpacity: root.current ? (root.hasCursor ? 1 : 0.8) : 0

            // The rail's energy bleeding into the row, clipped to the same
            // fourth-power squircle silhouette the surface itself paints — a
            // plain Rectangle radius would put circular corners on a
            // superellipse body.
            SquircleClipHost {
                anchors.fill: parent
                radius: selectionChrome.clipRadius
                opacity: selectionChrome.bleedOpacity

                Rectangle {
                    anchors.fill: parent

                    gradient: Gradient {
                        orientation: Gradient.Horizontal

                        GradientStop {
                            position: 0
                            color: Util.alpha(root.accent2, 0.2)
                        }

                        GradientStop {
                            position: 0.5
                            color: Util.alpha(root.accent2, 0.03)
                        }

                        GradientStop {
                            position: 1
                            color: "transparent"
                        }

                    }

                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: Math.round(Style.animationDuration * 0.55)
                        easing.type: Easing.OutCubic
                    }

                }

            }

            // Visually the same mark as the bar underline: accent1 ink, the
            // default glitch palette shares, 2px stroke. Only the
            // orientation and the per-row color plumbing differ. The
            // keyboard/pointer cursor shows the active accent/glow treatment
            // as a 3px square on compact rows, or 4px wide and parent-height
            // minus 32px on large rows.
            // IndicatorLine owns both states and keeps the glitch overflow and
            // glow outside the squircle clip.
            IndicatorLine {
                id: railLine

                vertical: true
                // Read once, when the Loader builds the rail: a row woken by
                // a later state change plays the intro; a row born lit snaps.
                animateInitial: !root._bornLit
                shown: root.current || root.hasCursor
                hover: root.hasCursor && !root.current
                extent: root.height * (root.hasCursor ? 1.1 : 1) - 16
                thickness: Style.space(2)
                hoverWidth: root.large ? Style.space(4) : Style.space(3)
                hoverHeight: root.large ? Math.max(0, root.height - Style.space(32)) : Style.space(3)
                color: root.accent1
                glitchAccent: root.accent2
                visualYOffset: 0
                anchors.left: parent.left
                anchors.leftMargin: Style.space(6)
                anchors.verticalCenter: parent.verticalCenter

                Behavior on extent {
                    NumberAnimation {
                        duration: Math.round(Style.animationDuration * 0.55)
                        easing.type: Easing.OutCubic
                    }

                }

            }

        }

    }

    Behavior on color {
        ColorAnimation {
            duration: Math.round(Style.animationDuration * 0.2)
            easing.type: Easing.OutCubic
        }

    }

    RowFadeIn {
        id: arrive

        target: root
    }
}
