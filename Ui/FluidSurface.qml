import "../fx/Squircle.js" as Squircle
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons

// One fluid field per output, shared by every Button on that output. Each
// PanelWindow is born with a fixed screen from Variants: changing the screen of
// a live PanelWindow can re-enter Quickshell's unmap/remap lifecycle and leave
// its backing QQuickWindow null while it is still being completed.
Scope {
    id: root

    property bool suppressed: false
    readonly property bool effectsEnabled: Style.fluidEffectsEnabled

    Variants {
        model: root.effectsEnabled ? Quickshell.screens : []

        delegate: Component {
            PanelWindow {
                id: surface

                required property var modelData
                property var maskEntries: []
                property string maskSignature: ""
                property bool hasMask: false
                readonly property string outputScreenName: String(modelData.name || "")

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
                    var entries = outputScreenName ? FluidField.snapshotsForScreen(outputScreenName) : [];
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

                screen: modelData
                visible: hasMask && !root.suppressed && !screenMove.remapping
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                surfaceFormat.opaque: false
                // Chrome/background surfaces are below this on Top; button-containing
                // windows are Overlay, so their borders, icons, and labels compose above
                // the shared field without requiring per-button shaders.
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.namespace: "omarchy-button-fluid-field"
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                onOutputScreenNameChanged: refreshMask()
                onWidthChanged: refreshMask()
                onHeightChanged: refreshMask()
                Component.onCompleted: refreshMask()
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
                    property real uScale: 4
                    // Absolute warp cells across the surface height. Below ~1 the warp
                    // field spans less than one lattice cell and degenerates into a shear.
                    property real uWarpScale: 4
                    // How strongly the first coarse warp bends the second warp
                    // lookup. Higher values create tighter curls and folds.
                    property real uWarpFold: 2.5
                    // How far that completed warp displaces the fine detail
                    // field. Higher values make the motion more turbulent.
                    property real uWarpAmount: 3.5
                    // Palette cycles across the field. Higher values produce
                    // more numerous, narrower ribbons of colour.
                    property real uBands: 1.4
                    // Additive pale highlights along field crests. Zero turns
                    // the sheen off; this does not change cutout opacity.
                    property real uSheen: 0.18
                    // Keep the fBm field continuous while spreading its dense middle over
                    // the palette. Zero collapses smoothstep's edges and creates flat,
                    // single-colour regions instead of mixed control-sized cutouts.
                    property real uEqualize: 0.35
                    // The film sits at 20% opacity over dark chrome, which desaturates it;
                    // lift both so the accents still read as colour rather than grey.
                    property real uSaturation: 1
                    property real uBrightness: 0.4
                    property real uHoverStrength: 1
                    property real uSelectedStrength: 1
                    property color uHoverStop0: Util.alpha(Color.accent1, 0)
                    property color uHoverStop1: Color.accent1
                    property color uHoverStop2: Color.accent2
                    property color uSelectedStop0: "#ffffff"
                    property color uSelectedStop1: Color.color1
                    property color uSelectedStop2: Color.accent1
                    property color uSelectedStop3: Color.accent2
                    // Cumulative band boundaries.
                    // Hover    : 70% clear, 15% accent1, 15% accent2
                    // Selected : 5% white, 2.5% color1, 46.25% accent1,
                    //            46.25% accent2
                    property vector2d uHoverSplits: Qt.vector2d(0.7, 0.85)
                    property vector3d uSelectedSplits: Qt.vector3d(0.05, 0.075, 0.5375)
                    property var uMask: maskTexture
                    property real phase: 0

                    anchors.fill: parent
                    opacity: 1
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

        }

    }

}
