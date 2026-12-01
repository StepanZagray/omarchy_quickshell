// Canonical panel button. Persistent selection and active state use the accent
// wash; hover, keyboard cursor, and focus use accent content and outline only.
// This keeps the current value stronger than the user's temporary target.

import qs.fx
import QtQuick
import qs.Commons

// Emits `hovered(bool)` so panels with their own keyboard cursor model
// can update state on mouse enter/leave.
BorderSurface {
    id: root

    property var shell: null
    property string text: ""
    property string iconText: ""
    property string tooltipText: ""
    // State flags (see comment above for paint priority).
    property bool selected: false
    property bool active: false
    property bool hasCursor: false
    property bool focusable: false
    property bool bordered: true
    // Form hooks (defaults = the canonical outlined button). Small inline
    // actions (Ui/PanelActionButton) tune these instead of re-implementing
    // the state model.
    property bool restBorder: true
    property real litBorderWidth: 2
    property bool glowEnabled: bordered
    property color targetedFill: "transparent"
    // Colors. Defaults track the theme; per-instance overrides are honored.
    property color foreground: Color.foreground
    property color background: Style.normalFillFor(root.foreground, root.accent)
    property color accent: Color.accent2
    property color separator: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.18)
    // Sizing.
    property string fontFamily: Style.font.family
    property real fontSize: Style.font.body
    property real iconSize: Style.font.icon
    property point iconOffset: Qt.point(0, 0)
    property real letterSpacing: 0.25
    property real iconRotation: 0
    property bool iconSpinning: false
    property real horizontalPadding: Style.spacing.controlPaddingX
    property real verticalPadding: Style.spacing.controlPaddingY
    property bool leftAlign: false
    // Tooltip palette. Auto-rendered if tooltipText is set. Defaults pull
    // from [tooltip] in shell.toml; override per-instance only when a button
    // intentionally wants a tooltip that diverges from the theme.
    property color tooltipBackground: Color.tooltip.background
    property color tooltipForeground: Color.tooltip.text
    property color tooltipBorder: Color.tooltip.border
    readonly property bool iconOnly: iconText !== "" && text === ""
    readonly property bool hot: mouseArea.containsMouse || hasCursor
    readonly property bool _showFocusRing: focusable && activeFocus
    readonly property bool targeted: hot || _showFocusRing
    readonly property bool filled: selected || active
    readonly property bool lit: filled || targeted
    readonly property int animationDuration: shell && shell.chromeTheme ? shell.chromeTheme.animationDuration : Style.animationDuration
    readonly property color _litFill: Util.alpha(root.accent, 0.2)
    readonly property color _contentColor: root.lit ? root.accent : root.foreground
    property color _borderColor: root.lit ? root.accent
        : (root.restBorder ? root.separator : Util.alpha(root.separator, 0))
    property real _borderWidth: root.lit ? root.litBorderWidth : 1
    readonly property real _reservedBorderTop: bordered ? 2 : 0
    readonly property real _reservedBorderRight: bordered ? 2 : 0
    readonly property real _reservedBorderBottom: bordered ? 2 : 0
    readonly property real _reservedBorderLeft: bordered ? 2 : 0
    readonly property real _reservedContentLeftInset: _reservedBorderLeft + leftPadding
    // Neon glow hugging the border whenever the button is lit. Loaded on the
    // first lit moment and kept, so resting buttons pay nothing and the fade
    // out still has an item to run on.
    property bool _glowAwake: false

    signal clicked()
    signal rightClicked()
    signal hovered(bool isHovered)

    onLitChanged: {
        if (lit) {
            _glowAwake = true;
        }
    }
    Component.onCompleted: {
        if (lit) {
            _glowAwake = true;
        }
    }
    leftPadding: horizontalPadding
    rightPadding: horizontalPadding
    topPadding: verticalPadding
    bottomPadding: verticalPadding
    activeFocusOnTab: focusable
    Keys.onReturnPressed: {
        if (focusable)
            root.clicked();

    }
    Keys.onEnterPressed: {
        if (focusable)
            root.clicked();

    }
    Keys.onSpacePressed: {
        if (focusable)
            root.clicked();

    }
    // Reserve the largest border any visual state can paint. Otherwise a
    // borderless idle button grows by a pixel per side on hover/focus and
    // relayouts neighboring controls.
    // Icon-only boxes size from the glyph's natural box; the glyph then fills
    // whatever size the host gives (no loop through the stretched glyph).
    implicitWidth: (iconOnly ? iconGlyph.implicitWidth : row.implicitWidth) + horizontalPadding * 2 + _reservedBorderLeft + _reservedBorderRight
    implicitHeight: (iconOnly ? iconGlyph.implicitHeight : row.implicitHeight) + verticalPadding * 2 + _reservedBorderTop + _reservedBorderBottom
    opacity: enabled ? 1 : 0.4
    radius: shell ? shell.contentCornerRadius : Style.cornerRadius
    color: root.filled ? root._litFill : (root.targeted ? root.targetedFill : root.background)
    borderSpec: bordered ? Border.flat(root._borderColor, root._borderWidth) : Border.none()

    Loader {
        anchors.fill: parent
        // The signed-distance band spans both sides of the silhouette. Keep it
        // above BorderSurface's fill so the inward half is not occluded, then
        // lift the label above it to preserve the content contrast.
        z: 1
        active: root._glowAwake && root.glowEnabled

        sourceComponent: BorderGlow {
            anchors.fill: parent
            radius: root.radius
            inset: root.paintInset
            strokeWidth: root._borderWidth
            color: root.accent
            opacity: root.lit ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: Math.round(root.animationDuration * 0.47)
                    easing.type: Easing.OutCubic
                }

            }

        }

    }

    PanelToolTip {
        visible: root.tooltipText !== "" && mouseArea.containsMouse
        text: root.tooltipText
        panelBackground: root.tooltipBackground
        panelForeground: root.tooltipForeground
        panelBorder: root.tooltipBorder
        fontFamily: root.fontFamily
    }

    Row {
        id: row

        z: 2
        anchors.verticalCenter: parent.verticalCenter
        // Nudge-free: the icon's ink is centred inside its box, so the box
        // itself sits exactly in the content area.
        anchors.verticalCenterOffset: (root._reservedBorderTop + root.topPadding - root._reservedBorderBottom - root.bottomPadding) / 2
        anchors.horizontalCenterOffset: root.leftAlign ? 0 : (root._reservedBorderLeft + root.leftPadding - root._reservedBorderRight - root.rightPadding) / 2
        anchors.left: root.leftAlign ? parent.left : undefined
        anchors.leftMargin: root.leftAlign ? root._reservedContentLeftInset : 0
        anchors.horizontalCenter: root.leftAlign ? undefined : parent.horizontalCenter
        spacing: Style.spacing.controlGap

        // Nerd Font glyphs sit off-centre in their line box, so the icon is
        // placed by its painted ink (Ui/OpticalGlyph), not by the font's box.
        // That is the whole UI's centring contract; no per-icon nudges.
        OpticalGlyph {
            id: iconGlyph

            visible: root.iconText !== ""
            // Icon-only: the glyph's ink is centred in the button's whole
            // content box. With a label it keeps its natural slot.
            width: root.iconOnly ? Math.max(0, root.width - root._reservedBorderLeft - root._reservedBorderRight - root.leftPadding - root.rightPadding) : implicitWidth
            height: root.iconOnly ? Math.max(0, root.height - root._reservedBorderTop - root._reservedBorderBottom - root.topPadding - root.bottomPadding) : Math.max(implicitHeight, labelText.implicitHeight)
            text: root.iconText
            color: root._contentColor
            fontFamily: root.fontFamily
            fontSize: root.iconSize
            centerPaintedVertically: true
            transform: Translate {
                x: root.iconOffset.x
                y: root.iconOffset.y
            }
            rotation: root.iconSpinning ? 0 : root.iconRotation
            transformOrigin: Item.Center
            anchors.verticalCenter: parent.verticalCenter

            // Busy spinner, intentionally slow: one turn per three beats. Not
            // run under reduced motion (a zero-length infinite loop).
            RotationAnimation on rotation {
                from: 0
                to: 360
                duration: Math.round(root.animationDuration * 3)
                loops: Animation.Infinite
                running: root.iconSpinning && root.animationDuration > 0
            }

        }

        Text {
            id: labelText

            visible: root.text !== ""
            text: root.text
            color: root._contentColor
            font.family: root.fontFamily
            font.pixelSize: root.fontSize
            font.letterSpacing: root.letterSpacing
            font.weight: Font.Medium
            anchors.verticalCenter: parent.verticalCenter
        }

    }

    MouseArea {
        id: mouseArea

        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onContainsMouseChanged: root.hovered(containsMouse && root.enabled)
        onClicked: function(mouse) {
            if (root.focusable)
                root.forceActiveFocus();

            if (mouse.button === Qt.RightButton)
                root.rightClicked();
            else
                root.clicked();
        }
    }

    Behavior on color {
        ColorAnimation {
            duration: root.animationDuration
            easing.type: Easing.OutCubic
        }

    }

    Behavior on _borderColor {
        ColorAnimation {
            duration: root.animationDuration
            easing.type: Easing.OutCubic
        }

    }

    // Availability changes (an action becoming unavailable while the panel
    // is open) dim the control on the shared beat instead of on one frame.
    // This is a control inside an open panel, not a panel leaving.
    Behavior on opacity {
        NumberAnimation {
            duration: Math.round(root.animationDuration * 0.47)
            easing.type: Easing.OutCubic
        }

    }

    Behavior on _borderWidth {
        NumberAnimation {
            duration: root.animationDuration
            easing.type: Easing.InOutCubic
        }

    }

}
