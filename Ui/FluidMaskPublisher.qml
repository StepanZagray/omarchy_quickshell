import QtQuick
import Quickshell
import qs.Commons

// Publishes one control's screen-space shape to the shared per-output fluid
// field. This item paints nothing: the target remains in its Overlay window,
// so its translucent fill, border, text, and other content compose above the
// single Top-layer shader surface.
Item {
    id: root

    required property Item target
    property real hoverCoverage: 0
    property real selectedCoverage: 0
    property real borderInset: 0
    property real radius: target && target.radius !== undefined ? target.radius : 0
    property real power: target && target.cornerPower !== undefined ? target.cornerPower : 4
    property int animationDuration: Style.animationDuration
    readonly property var targetWindow: target ? target.QsWindow.window : null
    readonly property var targetScreen: targetWindow ? targetWindow.screen : null

    width: 0
    height: 0
    visible: Style.fluidEffectsEnabled && !!target && target.visible

    function windowOrigin(window) {
        var win = window || root.targetWindow;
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

    function fluidMaskSnapshot(screenName) {
        if (!Style.fluidEffectsEnabled || !root.target || !root.target.visible
                || root.target.width <= 0 || root.target.height <= 0)
            return null;

        var coverage = Math.max(root.hoverCoverage, root.selectedCoverage);
        if (coverage <= 0.001)
            return null;

        var screen = root.targetScreen;
        if (!screen || String(screen.name || "") !== String(screenName || ""))
            return null;

        var origin = root.windowOrigin(root.targetWindow);
        var local = root.target.mapToItem(null, 0, 0);
        if (!origin || !local)
            return null;

        var inset = Math.max(0, Number(root.borderInset) || 0);
        var win = root.targetWindow;
        return {
            "x": origin.x + local.x + inset,
            "y": origin.y + local.y + inset,
            "width": Math.max(0, root.target.width - inset * 2),
            "height": Math.max(0, root.target.height - inset * 2),
            "radius": Math.max(0, root.radius - inset),
            "power": root.power,
            "hot": root.hoverCoverage > 0.001 ? 1 : 0,
            "hover": root.hoverCoverage,
            "selected": root.selectedCoverage,
            "clipX": origin.x,
            "clipY": origin.y,
            "clipWidth": win ? win.width : screen.width,
            "clipHeight": win ? win.height : screen.height
        };
    }

    Component.onCompleted: FluidField.registerButton(root)
    Component.onDestruction: FluidField.unregisterButton(root)
    onHoverCoverageChanged: FluidField.buttonChanged()
    onSelectedCoverageChanged: FluidField.buttonChanged()
    onTargetScreenChanged: FluidField.buttonChanged()
    onVisibleChanged: FluidField.buttonChanged()
    onRadiusChanged: FluidField.buttonChanged()
    onPowerChanged: FluidField.buttonChanged()

    Connections {
        target: root.target
        ignoreUnknownSignals: true
        function onVisibleChanged() { FluidField.buttonChanged(); }
        function onWidthChanged() { FluidField.buttonChanged(); }
        function onHeightChanged() { FluidField.buttonChanged(); }
        function onXChanged() { FluidField.buttonChanged(); }
        function onYChanged() { FluidField.buttonChanged(); }
    }

    Behavior on hoverCoverage {
        NumberAnimation {
            duration: root.animationDuration
            easing.type: Easing.OutCubic
        }
    }

    Behavior on selectedCoverage {
        NumberAnimation {
            duration: root.animationDuration
            easing.type: Easing.OutCubic
        }
    }
}
