import "../fx"
import QtQuick
import qs.Commons

Item {
    id: root

    property var bar: null
    property string text: ""
    property string fontFamily: bar ? bar.fontFamily : Style.font.family
    property real fontSize: Style.font.body
    property int fontWeight: Font.Normal
    property int textRenderType: Text.NativeRendering
    property color foreground: bar ? bar.barForeground : Color.foreground
    property color activeColor: bar ? bar.urgent : Color.urgent
    property bool active: false
    property real horizontalMargin: 8.5
    property real leftMargin: horizontalMargin
    property real rightMargin: horizontalMargin
    property real verticalPadding: 6
    property real fixedWidth: -1
    property real fixedHeight: -1
    property real minimumHorizontalExtent: Style.space(16)
    property real textRotation: 0
    property bool keepSpace: false
    property bool dimmed: false
    property bool concealed: false
    property bool interactive: true
    property bool pressable: true
    property bool useActiveColor: true
    property bool maintainIndicatorReveal: false
    property bool labelVisible: true
    property bool hasVisualContent: text !== ""
    property var revealHost: bar
    property string tooltipText: ""
    property var registeredBar: null
    property real hitSlop: 0
    property real contentHorizontalPadding: 0
    property real contentTopPadding: Style.space(3)
    property real contentBottomPadding: Style.space(3)
    property real labelOffsetY: 0
    readonly property bool vertical: bar ? bar.vertical : false
    readonly property int barSize: bar ? bar.barSize : Style.bar.sizeHorizontal
    readonly property real scaledHorizontalMargin: Style.spaceReal(horizontalMargin)
    readonly property real scaledLeftMargin: Style.spaceReal(leftMargin)
    readonly property real scaledRightMargin: Style.spaceReal(rightMargin)
    readonly property real scaledVerticalPadding: Style.spaceReal(verticalPadding)
    readonly property bool tooltipHovered: visible && interactive && !concealed && mouseArea.containsMouse
    readonly property var visualTheme: bar && bar.shell && bar.shell.chromeTheme ? bar.shell.chromeTheme : fallbackVisualTheme
    readonly property alias contentItem: buttonSurface
    // Width of the painted label, for bar chrome that wants to line up with the
    // text rather than with the slot it sits in. Zero on icon-only buttons.
    readonly property real labelWidth: label.visible ? label.implicitWidth : 0

    signal pressed(int button)
    signal wheelMoved(int delta)

    function triggerPress(button) {
        if (root.bar)
            root.bar.hideTooltip(root);

        root.pressed(button);
    }

    function hideOwnTooltip() {
        if (root.bar)
            root.bar.hideTooltip(root);

    }

    function syncClickRegistration() {
        if (registeredBar && registeredBar.unregisterClickTarget)
            registeredBar.unregisterClickTarget(root);

        registeredBar = root.bar;
        if (registeredBar && registeredBar.registerClickTarget)
            registeredBar.registerClickTarget(root);

    }

    onBarChanged: syncClickRegistration()
    onVisibleChanged: {
        if (!visible) {
            hideOwnTooltip();
        }
    }
    onInteractiveChanged: {
        if (!interactive) {
            hideOwnTooltip();
        }
    }
    onConcealedChanged: {
        if (concealed) {
            hideOwnTooltip();
        }
    }
    Component.onCompleted: syncClickRegistration()
    Component.onDestruction: {
        if (registeredBar && registeredBar.unregisterClickTarget) {
            registeredBar.unregisterClickTarget(root);
        }
    }
    visible: hasVisualContent || keepSpace
    opacity: !hasVisualContent || concealed ? 0 : (dimmed ? 0.45 : 1)
    implicitWidth: fixedWidth > 0 ? (vertical ? fixedWidth : Math.max(minimumHorizontalExtent, fixedWidth)) : (vertical ? barSize : Math.max(minimumHorizontalExtent, label.implicitWidth + scaledLeftMargin + scaledRightMargin))
    implicitHeight: fixedHeight > 0 ? fixedHeight : (vertical ? Math.max(12, label.implicitHeight + scaledVerticalPadding * 2) : barSize)
    layer.enabled: itemGlitch.active
    layer.smooth: false

    QtObject {
        id: fallbackVisualTheme

        readonly property int animationDuration: Style.animationDuration
        readonly property color accent: Color.accent
        readonly property color ink: Color.foreground
    }

    Glitch {
        id: itemGlitch

        anchors.fill: parent
        root: root.visualTheme
    }

    SquircleSurface {
        id: buttonSurface

        anchors.fill: parent
        anchors.leftMargin: root.contentHorizontalPadding
        anchors.rightMargin: root.contentHorizontalPadding
        anchors.topMargin: root.contentTopPadding
        anchors.bottomMargin: root.contentBottomPadding
        color: mouseArea.containsMouse ? Qt.rgba(root.visualTheme.ink.r, root.visualTheme.ink.g, root.visualTheme.ink.b, 0.08) : "transparent"
        radius: root.bar && root.bar.shell ? root.bar.shell.contentCornerRadius : 16
        power: root.bar && root.bar.shell ? root.bar.shell.contentCornerPower : 4

        Behavior on color {
            ColorAnimation {
                duration: root.visualTheme.animationDuration
                easing.type: Easing.InOutCubic
            }

        }

    }

    OpticalGlyph {
        id: label

        visible: root.labelVisible
        anchors.horizontalCenter: root.contentItem.horizontalCenter
        anchors.horizontalCenterOffset: (root.scaledLeftMargin - root.scaledRightMargin) / 2
        // Share the hover surface's box rather than centering the line box in
        // it: anchors.centerIn rounds the centering offset to a whole pixel, so
        // a 15px line box in a 20px surface lands half a pixel high and drags
        // the painted glyph a full row off center.
        y: root.contentItem.y + root.labelOffsetY
        height: root.contentItem.height
        text: root.text
        color: root.active && root.useActiveColor ? root.activeColor : root.foreground
        fontFamily: root.fontFamily
        fontSize: root.fontSize
        fontWeight: root.fontWeight
        renderType: root.textRenderType
        rotation: root.textRotation
        centerPaintedVertically: true

        Behavior on color {
            ColorAnimation {
                duration: Math.round(Style.animationDuration * 0.53)
            }

        }

    }

    MouseArea {
        id: mouseArea

        anchors.fill: parent
        anchors.margins: -root.hitSlop
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        enabled: root.interactive
        hoverEnabled: true
        cursorShape: root.pressable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onEntered: {
            itemGlitch.fire(mouseX, mouseY);
            if (root.bar)
                root.bar.showTooltip(root, root.tooltipText);

            if (root.maintainIndicatorReveal && root.revealHost && root.revealHost.setIndicatorItemHovered)
                root.revealHost.setIndicatorItemHovered(true);

        }
        onExited: {
            if (root.bar)
                root.bar.hideTooltip(root);

            if (root.maintainIndicatorReveal && root.revealHost && root.revealHost.setIndicatorItemHovered)
                root.revealHost.setIndicatorItemHovered(false);

        }
        onClicked: function(mouse) {
            if (root.pressable)
                root.triggerPress(mouse.button);

        }
        onWheel: function(wheel) {
            root.wheelMoved(wheel.angleDelta.y);
        }
    }

    Behavior on opacity {
        NumberAnimation {
            duration: Math.round(Style.animationDuration * 0.47)
            easing.type: Easing.OutCubic
        }

    }

    layer.effect: HoverGlitchEffect {
        beat: itemGlitch.beat
        quality: itemGlitch.quality
        duration: itemGlitch.dur
        seed: itemGlitch.seed
        originX: itemGlitch.ox
        originY: itemGlitch.oy
        splitStrength: itemGlitch.split
        accentMix: itemGlitch.accentMix
        accent: itemGlitch.accent
    }

}
