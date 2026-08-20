import "../fx/Squircle.js" as Squircle
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons

// The only production fluid ShaderEffect. It follows Hyprland's focused output;
// a Canvas texture marks button cutouts in red (hover) or green (selected).
PanelWindow {
    id: surface

    property bool suppressed: false
    property var maskEntries: []
    property string maskSignature: ""
    property bool hasMask: false
    readonly property string focusedScreenName: Hyprland.focusedMonitor ? String(Hyprland.focusedMonitor.name || "") : ""
    readonly property var targetScreen: {
        var wanted = surface.focusedScreenName;
        for (var i = 0; i < Quickshell.screens.length; i++) {
            if (String(Quickshell.screens[i].name || "") === wanted)
                return Quickshell.screens[i];

        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }
    readonly property string targetScreenName: targetScreen ? String(targetScreen.name || "") : ""

    function rounded(value) {
        return Math.round(Number(value || 0) * 4) / 4;
    }

    function signatureFor(entries) {
        var serial = [];
        for (var i = 0; i < entries.length; i++) {
            var entry = entries[i];
            serial.push([rounded(entry.x), rounded(entry.y), rounded(entry.width), rounded(entry.height), rounded(entry.radius), rounded(entry.power), rounded(entry.hover), rounded(entry.selected), rounded(entry.clipX), rounded(entry.clipY), rounded(entry.clipWidth), rounded(entry.clipHeight)]);
        }
        return JSON.stringify(serial);
    }

    function refreshMask() {
        // Reading revision makes registry changes an explicit dependency even
        // though snapshotsForScreen() intentionally returns a plain JS array.
        var ignoredRevision = FluidField.revision;
        var entries = targetScreenName ? FluidField.snapshotsForScreen(targetScreenName) : [];
        var nextSignature = signatureFor(entries);
        hasMask = entries.length > 0;
        if (nextSignature === maskSignature)
            return ;

        maskSignature = nextSignature;
        maskEntries = entries;
        if (fluidMask.available)
            fluidMask.requestPaint();

    }

    function paintEntry(ctx, entry) {
        ctx.save();
        ctx.beginPath();
        ctx.rect(entry.clipX, entry.clipY, entry.clipWidth, entry.clipHeight);
        ctx.clip();
        ctx.translate(entry.x, entry.y);
        Squircle.traceRect(ctx, 0, entry.radius, entry.power, entry.width, entry.height);
        // Canvas textures are premultiplied. Normalizing RGB by the largest
        // state opacity makes the stored red/green channels equal the two
        // independent coverages, including during their cross-fade.
        var coverage = Math.max(entry.hover, entry.selected);
        if (coverage <= 0.001) {
            ctx.restore();
            return ;
        }
        ctx.fillStyle = Qt.rgba(entry.hover / coverage, entry.selected / coverage, 0, coverage);
        ctx.fill();
        ctx.restore();
    }

    screen: targetScreen
    visible: targetScreen !== null && hasMask && !suppressed && !screenMove.remapping
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    surfaceFormat.opaque: false
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "omarchy-button-fluid-field"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    onTargetScreenNameChanged: refreshMask()
    onWidthChanged: refreshMask()
    onHeightChanged: refreshMask()
    onVisibleChanged: {
        if (visible)
            Qt.callLater(refreshMask);

    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    ScreenMoveRemap {
        id: screenMove

        window: surface
    }

    Canvas {
        id: fluidMask

        anchors.fill: parent
        contextType: "2d"
        renderStrategy: Canvas.Immediate
        onAvailableChanged: {
            if (available)
                surface.refreshMask();

        }
        onPaint: {
            var ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            for (var i = 0; i < surface.maskEntries.length; i++) surface.paintEntry(ctx, surface.maskEntries[i])
        }
    }

    ShaderEffectSource {
        id: maskTexture

        anchors.fill: parent
        sourceItem: fluidMask
        hideSource: true
        live: true
        visible: false
    }

    ShaderEffect {
        id: fluid

        property vector2d uSize: Qt.vector2d(width, height)
        property real uTime: phase
        // Tuned together: the warp lattice must stay far coarser than the
        // detail lattice or the film degrades into turbulent static.
        property real uScale: 64
        // Absolute warp cells across the surface height. Below ~1 the warp
        // field spans less than one lattice cell and degenerates into a shear.
        property real uWarpScale: 10
        property real uWarpFold: 2.5
        property real uWarpAmount: 3.5
        property real uBands: 1.4
        property real uSheen: 0.18
        // The film sits at 20% opacity over dark chrome, which desaturates it;
        // lift both so the accents still read as colour rather than grey.
        property real uSaturation: 1.55
        property real uBrightness: 1.35
        property real uHoverStrength: 1
        property real uSelectedStrength: 1
        property color uHoverStop0: Util.alpha(Color.accent1, 0)
        property color uHoverStop1: Color.accent1
        property color uHoverStop2: Color.accent2
        // Selected reorders the stops: color2 is now a thin 10% seam rather
        // than a third of the ribbon.
        property color uSelectedStop0: Color.color2
        property color uSelectedStop1: Color.accent1
        property color uSelectedStop2: Color.accent2
        // Cumulative band boundaries.
        // Hover    : 70% clear, 15% accent1, 15% accent2
        // Selected : 10% color2, 45% accent1, 45% accent2
        property vector2d uHoverSplits: Qt.vector2d(0.7, 0.85)
        property vector2d uSelectedSplits: Qt.vector2d(0.1, 0.55)
        property var uMask: maskTexture
        property real phase: 0

        anchors.fill: parent
        opacity: 0.2
        blending: true
        fragmentShader: Qt.resolvedUrl("shaders/fluidShader.frag.qsb")

        NumberAnimation on phase {
            from: 0
            to: 1
            duration: 42000
            loops: Animation.Infinite
            running: surface.visible
        }

    }

    // Poll geometry while the field is alive. The signature check prevents a
    // full-screen Canvas upload unless a popup, scroller, or animation actually
    // moved a cutout; Button state changes also refresh immediately via revision.
    Timer {
        interval: 16
        repeat: true
        running: surface.hasMask
        onTriggered: surface.refreshMask()
    }

    Connections {
        function onRevisionChanged() {
            surface.refreshMask();
        }

        target: FluidField
    }

    mask: Region {
    }

}
