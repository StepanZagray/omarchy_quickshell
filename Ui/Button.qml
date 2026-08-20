// Canonical panel button. Persistent selection and active state use the accent
// wash; hover, keyboard cursor, and focus use accent content and outline only.
// This keeps the current value stronger than the user's temporary target.

import QtQuick
import QtQuick.Controls
import Quickshell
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
    // Colors. Defaults track the theme; per-instance overrides are honored.
    property color foreground: Color.foreground
    property color background: Style.normalFillFor(root.foreground, root.accent)
    // Content accent: icon and label when the button is lit.
    property color accent: Color.accent1
    // Outline accent, deliberately separate. One shared `accent` drove content,
    // border and fill together, so tinting the text also tinted the outline.
    property color borderAccent: Color.accent2
    property color separator: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.18)
    // Sizing.
    property string fontFamily: Style.font.family
    property real fontSize: Style.font.body
    property real iconSize: Style.font.icon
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
    readonly property bool hot: mouseArea.containsMouse || hasCursor
    readonly property bool _showFocusRing: focusable && activeFocus
    readonly property bool targeted: hot || _showFocusRing
    readonly property bool filled: selected || active
    readonly property bool lit: filled || targeted
    readonly property int animationDuration: shell && shell.chromeTheme
        ? shell.chromeTheme.animationDuration : Style.animationDuration
    readonly property color _litFill: Util.alpha(root.accent, 0.20)
    readonly property color _contentColor: root.lit ? root.accent : root.foreground
    readonly property var _tooltipBorderSpec: Border.localOrSurfaceSpec("tooltip", "border", root.tooltipBorder, Color.tooltip.border, Math.max(1, Style.normalBorderWidth))
    property color _borderColor: root.lit ? root.borderAccent : root.separator
    property real _borderWidth: root.lit ? 2 : 1
    readonly property real _reservedBorderTop: bordered ? 2 : 0
    readonly property real _reservedBorderRight: bordered ? 2 : 0
    readonly property real _reservedBorderBottom: bordered ? 2 : 0
    readonly property real _reservedBorderLeft: bordered ? 2 : 0
    readonly property real _reservedContentLeftInset: _reservedBorderLeft + leftPadding
    // Fluid-field seam. The button paints no shader of its own; it publishes a
    // screen-space rect and the one FluidSurface cuts that shape out of the
    // shared field. Coverages are animated here so the cross-fade lives with
    // the state that drives it.
    readonly property var _fluidWindow: root.QsWindow.window
    readonly property var _fluidScreen: _fluidWindow ? _fluidWindow.screen : null
    property real _fluidHover: root.targeted && !root.filled ? 1 : 0
    property real _fluidSelected: root.filled ? 1 : 0

    // Window-local origin of this button, expressed on its monitor. Quickshell
    // layer surfaces have no x/y property, but their placement is fully
    // determined by which edges they anchor to plus their margins, so the
    // origin is derivable. Non-anchored windows (popups) fall back to the
    // window's own reported position.
    function _fluidWindowOrigin(window) {
        var win = window || root._fluidWindow;
        var screen = win ? win.screen : null;
        if (!win || !screen)
            return null;

        var anchors = win.anchors;
        if (!anchors)
            return Qt.point(Number(win.x) || 0, Number(win.y) || 0);

        var margins = win.margins;
        var left = margins ? Number(margins.left) || 0 : 0;
        var right = margins ? Number(margins.right) || 0 : 0;
        var top = margins ? Number(margins.top) || 0 : 0;
        var bottom = margins ? Number(margins.bottom) || 0 : 0;
        var originX = anchors.left ? left : screen.width - win.width - right;
        var originY = anchors.top ? top : screen.height - win.height - bottom;
        return Qt.point(originX, originY);
    }

    // Called by FluidSurface while repainting its cutout mask. Returning
    // null means "not on that monitor, or nothing to draw".
    function fluidMaskSnapshot(screenName) {
        if (!root.visible || root.width <= 0 || root.height <= 0)
            return null;

        var coverage = Math.max(root._fluidHover, root._fluidSelected);
        if (coverage <= 0.001)
            return null;

        var screen = root._fluidScreen;
        if (!screen || String(screen.name || "") !== String(screenName || ""))
            return null;

        var origin = root._fluidWindowOrigin(root._fluidWindow);
        if (!origin)
            return null;

        var local = root.mapToItem(null, 0, 0);
        if (!local)
            return null;

        var inset = root.bordered ? root._borderWidth : 0;
        // Clip to the containing window so a button scrolled out of a panel
        // does not leak its cutout across the rest of the screen.
        var win = root._fluidWindow;
        return {
            "x": origin.x + local.x + inset,
            "y": origin.y + local.y + inset,
            "width": Math.max(0, root.width - inset * 2),
            "height": Math.max(0, root.height - inset * 2),
            "radius": Math.max(0, root.radius - inset),
            "power": root.cornerPower,
            "hover": root._fluidHover,
            "selected": root._fluidSelected,
            "clipX": origin.x,
            "clipY": origin.y,
            "clipWidth": win ? win.width : screen.width,
            "clipHeight": win ? win.height : screen.height
        };
    }

    Component.onCompleted: FluidField.registerButton(root)
    Component.onDestruction: FluidField.unregisterButton(root)
    // Any of these changes the shape or the colour of this button's cutout.
    on_FluidHoverChanged: FluidField.buttonChanged()
    on_FluidSelectedChanged: FluidField.buttonChanged()
    onVisibleChanged: FluidField.buttonChanged()
    onWidthChanged: FluidField.buttonChanged()
    onHeightChanged: FluidField.buttonChanged()

    Behavior on _fluidHover {
        NumberAnimation {
            duration: root.animationDuration
            easing.type: Easing.OutCubic
        }
    }

    Behavior on _fluidSelected {
        NumberAnimation {
            duration: root.animationDuration
            easing.type: Easing.OutCubic
        }
    }

    signal clicked()
    signal rightClicked()
    signal hovered(bool isHovered)

    leftPadding: horizontalPadding
    rightPadding: horizontalPadding
    topPadding: verticalPadding
    bottomPadding: verticalPadding
    activeFocusOnTab: focusable
    Keys.onReturnPressed: {
        if (focusable) {
            root.clicked();
        }
    }
    Keys.onEnterPressed: {
        if (focusable) {
            root.clicked();
        }
    }
    Keys.onSpacePressed: {
        if (focusable) {
            root.clicked();
        }
    }
    // Reserve the largest border any visual state can paint. Otherwise a
    // borderless idle button grows by a pixel per side on hover/focus and
    // relayouts neighboring controls.
    implicitWidth: row.implicitWidth + horizontalPadding * 2 + _reservedBorderLeft + _reservedBorderRight
    implicitHeight: row.implicitHeight + verticalPadding * 2 + _reservedBorderTop + _reservedBorderBottom
    opacity: enabled ? 1 : 0.4
    radius: shell ? shell.contentCornerRadius : Style.cornerRadius
    color: root.filled ? root._litFill : (root.targeted ? "transparent" : root.background)
    borderSpec: bordered ? Border.flat(root._borderColor, root._borderWidth) : Border.none()

    ToolTip {
        visible: root.tooltipText !== "" && mouseArea.containsMouse
        text: root.tooltipText
        delay: 400
        padding: 0

        background: BorderSurface {
            color: root.tooltipBackground
            borderSpec: root._tooltipBorderSpec
            radius: 0
        }

        contentItem: Text {
            text: root.tooltipText
            color: root.tooltipForeground
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            leftPadding: Border.left(root._tooltipBorderSpec) + Style.spacing.controlPaddingX
            rightPadding: Border.right(root._tooltipBorderSpec) + Style.spacing.controlPaddingX
            topPadding: Border.top(root._tooltipBorderSpec) + Style.spacing.controlPaddingY
            bottomPadding: Border.bottom(root._tooltipBorderSpec) + Style.spacing.controlPaddingY
        }

    }

    Row {
        id: row

        anchors.verticalCenter: parent.verticalCenter
        anchors.left: root.leftAlign ? parent.left : undefined
        anchors.leftMargin: root.leftAlign ? root._reservedContentLeftInset : 0
        anchors.horizontalCenter: root.leftAlign ? undefined : parent.horizontalCenter
        spacing: Style.spacing.controlGap

        Text {
            visible: root.iconText !== ""
            text: root.iconText
            color: root._contentColor
            font.family: root.fontFamily
            font.pixelSize: root.iconSize
            rotation: root.iconSpinning ? 0 : root.iconRotation
            transformOrigin: Item.Center
            anchors.verticalCenter: parent.verticalCenter

            RotationAnimation on rotation {
                from: 0
                to: 360
                duration: 900
                loops: Animation.Infinite
                running: root.iconSpinning
            }

        }

        Text {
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
        }

    }

    Behavior on _borderColor {
        ColorAnimation {
            duration: root.animationDuration
        }
    }

    Behavior on _borderWidth {
        NumberAnimation {
            duration: root.animationDuration
            easing.type: Easing.InOutCubic
        }
    }

}
