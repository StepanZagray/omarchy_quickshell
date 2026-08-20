import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import qs.Ui

// Full-screen diagnostic rig for Ui/shaders/fluidDebug.frag.
//
// Sits on the Wayland Background layer, so while it runs it covers the
// wallpaper. It is a scratch tool, not part of the shell: nothing in shell.qml
// references it, and killing it restores the wallpaper.
//
//   qs -p ~/.config/quickshell/fluid-preview          # start
//   qs -p ~/.config/quickshell/fluid-preview kill     # stop
//
// It must be launched with -p, not -c: a top-level ~/.config/quickshell/shell.qml
// exists, and Quickshell ignores subdirectory configs entirely when it does.
//
// The ShaderEffect below is inlined rather than importing Ui/FluidSurface.qml:
// that directory's qmldir declares `module qs.Ui`, which a path import from a
// sibling config cannot satisfy. Its field defaults are kept in sync with
// FluidSurface.qml by hand.
//
// IPC:
//   qs -p ~/.config/quickshell/fluid-preview ipc call fluid film            # finished shader
//   qs -p ~/.config/quickshell/fluid-preview ipc call fluid grid            # all 9 stages at once
//   qs -p ~/.config/quickshell/fluid-preview ipc call fluid stage 4         # one stage, fullscreen
//   qs -p ~/.config/quickshell/fluid-preview ipc call fluid palette hover|selected
//   qs -p ~/.config/quickshell/fluid-preview ipc call fluid set scale 6.0
//   qs -p ~/.config/quickshell/fluid-preview ipc call fluid set bands 1.8
//   qs -p ~/.config/quickshell/fluid-preview ipc call fluid set flow-strength 1.6
//   qs -p ~/.config/quickshell/fluid-preview ipc call fluid set sheen 0.18
//   qs -p ~/.config/quickshell/fluid-preview ipc call fluid set equalize 0.35
//   qs -p ~/.config/quickshell/fluid-preview ipc call fluid set speed 14      # loop seconds
//   qs -p ~/.config/quickshell/fluid-preview ipc call fluid flow              # toggle moving pointer
//   qs -p ~/.config/quickshell/fluid-preview ipc call fluid swatches          # toggle button-size row
//   qs -p ~/.config/quickshell/fluid-preview ipc call fluid hud               # toggle the readout
//   qs -p ~/.config/quickshell/fluid-preview ipc call fluid reload            # re-read the palette
ShellRoot {
    id: root

    // The shared shader, addressed absolutely. A relative Qt.resolvedUrl out of
    // this config directory does not resolve -- Quickshell roots QML URLs at the
    // config dir, so "../Ui/..." silently falls back to its blackhole shader.
    readonly property string qsRoot: Quickshell.env("HOME") + "/.config/quickshell"
    readonly property url stagesUrl: "file://" + qsRoot + "/Ui/shaders/fluidDebug.frag.qsb"

    // "film"  = the finished shader, fullscreen (default)
    // "grid"  = all nine pipeline stages at once
    // "stage" = one stage, fullscreen, chosen by `stage`
    property string mode: "film"
    property int stage: 5
    readonly property var stageLabels: [
        "0 · hash21 — one random value per grid cell",
        "1 · noise — the same, smoothly interpolated",
        "2 · fbm — 4 octaves stacked (clouds)",
        "3 · w1 — the warp field itself (R=x, G=y)",
        "4 · fbm(q + 2.4·w1) — ONE warp: blobs become commas",
        "5 · fbm(q + 3.0·w2) — TWO warps: commas fold over",
        "6 · fract(field × bands + phase) — animated hard seams",
        "7 · triangle-folded — same bands, seams gone",
        "8 · ramp() over stage 7 — the finished film",
        ]

    // Omarchy keeps the live theme under XDG_STATE_HOME, the same place
    // Commons/Color.qml reads it from -- not ~/.config/omarchy.
    readonly property string stateHome: {
        const xdg = Quickshell.env("XDG_STATE_HOME");
        return xdg && xdg.length > 0 ? xdg : Quickshell.env("HOME") + "/.local/state";
    }
    readonly property string colorsPath: stateHome + "/omarchy/current/theme/colors.toml"
    readonly property string themeNamePath: stateHome + "/omarchy/current/theme.name"

    // Live palette, same roles and fallbacks Commons/Color.qml applies.
    property color paper: "#121319"
    property color accent1: "#788CE8"
    property color accent2: "#9F88C3"
    property color color1: "#f7768e"
    property color color2: "#9ece6a"
    readonly property color clearAccent1: Qt.rgba(accent1.r, accent1.g, accent1.b, 0)

    // Hover keeps its three effective colors by repeating accent2 in the final
    // stop. Selected uses all four weighted stops from production.
    property string palette: "selected"
    readonly property color stop0: palette === "hover" ? clearAccent1 : "#ffffff"
    readonly property color stop1: palette === "hover" ? accent1 : color1
    readonly property color stop2: palette === "hover" ? accent2 : accent1
    readonly property color stop3: accent2
    // Hover: 70/15/15. Selected: 5/2.5/46.25/46.25.
    readonly property var paletteSplits: palette === "hover"
        ? Qt.vector3d(0.70, 0.85, 1.0) : Qt.vector3d(0.05, 0.075, 0.5375)

    property bool swatches: true
    property bool hud: true

    // Production renders one surface-sized field and clips button-sized pieces
    // from it. Keep these scale defaults synchronized with FluidSurface.qml;
    // the swatch row below must not rescale the shader per control.
    property QtObject knobs: QtObject {
        property real scale: 64.0
        property real bands: 1.4
        // The warp lattice must stay far coarser than the detail lattice --
        // that ratio is the whole difference between ribbons and static.
        property real warpScale: 10.0
        property real warpFold: 2.5
        property real warpAmount: 3.5
        property real sheen: 0.18
        property real equalize: 0.35
        property real saturation: 1.55
        property real brightness: 1.35
        property real speed: 42.0
    }

    function parseColors(text) {
        const re = /^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*"([^"]+)"/;
        const lines = text.split("\n");
        let accent = "", color4 = "", accent2 = "", color1 = "", c2 = "";
        for (let i = 0; i < lines.length; i++) {
            const m = lines[i].match(re);
            if (!m)
                continue;
            const k = m[1], v = m[2];
            if (k === "background") root.paper = v;
            else if (k === "accent") accent = v;
            else if (k === "color4") color4 = v;
            else if (k === "accent2") accent2 = v;
            else if (k === "color1") color1 = v;
            else if (k === "color2") c2 = v;
        }
        root.accent1 = accent.length > 0 ? accent : (color4.length > 0 ? color4 : root.accent1);
        root.accent2 = accent2.length > 0 ? accent2 : (color1.length > 0 ? color1 : root.accent2);
        root.color1 = color1.length > 0 ? color1 : root.color1;
        root.color2 = c2.length > 0 ? c2 : root.accent2;
    }

    Component.onCompleted: {
        paletteFile.reload();
    }

    FileView {
        id: paletteFile

        path: root.colorsPath
        onLoaded: root.parseColors(paletteFile.text())
    }

    // theme.name is what omarchy updates atomically; watching colors.toml
    // directly races its rm+mv.
    FileView {
        id: themeMarker

        path: root.themeNamePath
        watchChanges: true
        onFileChanged: {
            reload();
            paletteFile.reload();
        }
    }

    IpcHandler {
        target: "fluid"

        function palette(which: string): void {
            root.palette = which === "hover" ? "hover" : "selected";
        }

        function set(name: string, value: real): void {
            if (name === "scale") root.knobs.scale = value;
            else if (name === "bands") root.knobs.bands = value;
            else if (name === "warpscale") root.knobs.warpScale = value;
            else if (name === "warpfold") root.knobs.warpFold = value;
            else if (name === "warpamount") root.knobs.warpAmount = value;
            else if (name === "sheen") root.knobs.sheen = value;
            else if (name === "equalize") root.knobs.equalize = value;
            else if (name === "saturation") root.knobs.saturation = value;
            else if (name === "brightness") root.knobs.brightness = value;
            else if (name === "speed") root.knobs.speed = Math.max(0.1, value);
        }

        function film(): void { root.mode = "film"; }
        function grid(): void { root.mode = "grid"; }

        function stage(n: int): void {
            root.stage = Math.max(0, Math.min(8, n));
            root.mode = "stage";
        }

        // Compatibility alias for old preview commands.
        function swatches(): void { root.swatches = !root.swatches; }
        function hud(): void { root.hud = !root.hud; }
        function reload(): void { paletteFile.reload(); }
    }

    // One pipeline stage of fluidDebug.frag. Shared by the fullscreen stage view
    // and the nine-up grid so they can never drift apart.
    component StageView: ShaderEffect {
        property int stageIndex: 0
        property real fieldScale: root.knobs.scale
        property real fieldBands: root.knobs.bands
        property color paletteStop0: root.stop0
        property color paletteStop1: root.stop1
        property color paletteStop2: root.stop2
        property color paletteStop3: root.stop3

        property vector2d uSize: Qt.vector2d(width, height)
        property real uTime: wp.phase
        property real uScale: fieldScale
        property real uWarpScale: root.knobs.warpScale
        property real uWarpFold: root.knobs.warpFold
        property real uWarpAmount: root.knobs.warpAmount
        property real uBands: fieldBands
        property real uSheen: root.knobs.sheen
        property real uEqualize: root.knobs.equalize
        property real uSaturation: root.knobs.saturation
        property real uBrightness: root.knobs.brightness
        property real uStage: stageIndex
        property color uStop0: paletteStop0
        property color uStop1: paletteStop1
        property color uStop2: paletteStop2
        property color uStop3: paletteStop3
        property vector3d uSplits: root.paletteSplits

        blending: true
        fragmentShader: root.stagesUrl
    }

    PanelWindow {
        id: wp

        // Loop phase in [0,1). Driven here rather than by a NumberAnimation so
        // changing `speed` does not restart the loop.
        property real phase: 0

        color: "transparent"
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "fluid-preview"
        exclusionMode: ExclusionMode.Ignore
        mask: Region {} // fully click-through


        Timer {
            interval: 16
            repeat: true
            running: true
            onTriggered: wp.phase = (wp.phase + 0.016 / root.knobs.speed) % 1.0
        }

        Rectangle {
            anchors.fill: parent
            color: root.paper
        }

        StageView {
            id: field

            anchors.fill: parent
            stageIndex: 8
            visible: root.mode === "film"
            opacity: 0.2
        }

        // One stage, fullscreen. The knobs still apply, so you can watch a
        // single step of the pipeline react to scale, bands, and pointer flow.
        StageView {
            anchors.fill: parent
            visible: root.mode === "stage"
            stageIndex: root.stage
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 48
            visible: root.hud && root.mode === "stage"
            text: root.stageLabels[root.stage]
            color: "#e8ecff"
            font.family: "monospace"
            font.pixelSize: 16
            style: Text.Outline
            styleColor: "#000000"
        }

        // All nine stages at once.
        Grid {
            id: stageGrid

            anchors.fill: parent
            anchors.margins: 24
            // Clear the HUD, which is anchored over the top-left corner.
            anchors.topMargin: root.hud ? 136 : 24
            visible: root.mode === "grid"
            columns: 5
            spacing: 10

            Repeater {
                model: 9

                delegate: Item {
                    required property int index

                    width: (stageGrid.width - stageGrid.spacing * 4) / 5
                    height: (stageGrid.height - stageGrid.spacing) / 2

                    StageView {
                        anchors.fill: parent
                        anchors.bottomMargin: 20
                        stageIndex: parent.index
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        text: root.stageLabels[parent.index]
                        color: "#a9b1d6"
                        font.family: "monospace"
                        font.pixelSize: 12
                        style: Text.Outline
                        styleColor: "#000000"
                    }
                }
            }
        }

        // Real control-sized cutouts from the production-scale field.
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 64
            spacing: 24
            visible: root.swatches && root.mode === "film"

            Repeater {
                model: [
                    { w: 170, label: "hover", hover: true },
                    { w: 170, label: "selected", hover: false },
                    { w: 380, label: "wide hover", hover: true },
                    { w: 38, label: "", hover: true }
                ]

                delegate: Rectangle {
                    required property var modelData

                    width: modelData.w
                    height: 38
                    radius: 8
                    color: modelData.hover ? "transparent" : Qt.rgba(root.accent2.r, root.accent2.g, root.accent2.b, 0.20)
                    border.color: modelData.hover ? root.accent1 : root.accent2
                    border.width: 2

                    // A real cutout: one surface-sized field, clipped to the
                    // swatch and offset so it lines up with the screen. Sizing
                    // the shader to the swatch instead samples the field in the
                    // button's own uv, which is not what production does and
                    // aliases into speckle at a high uScale.
                    Item {
                        id: cutout

                        anchors.fill: parent
                        anchors.margins: 2
                        clip: true

                        StageView {
                            width: wp.width
                            height: wp.height
                            x: -cutout.mapToItem(null, 0, 0).x
                            y: -cutout.mapToItem(null, 0, 0).y
                            stageIndex: 8
                            paletteStop0: modelData.hover ? root.clearAccent1 : root.color2
                            paletteStop1: root.accent1
                            paletteStop2: root.accent2
                            uSplits: modelData.hover
                                ? Qt.vector2d(0.70, 0.85) : Qt.vector2d(0.05, 0.525)
                            opacity: 0.2
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: modelData.label
                        color: "#e8ecff"
                        font.pixelSize: 13
                        font.weight: Font.Medium
                    }
                }
            }
        }

        Text {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.margins: 40
            visible: root.hud
            color: "#e8ecff"
            font.family: "monospace"
            font.pixelSize: 13
            style: Text.Outline
            styleColor: "#000000"
            text: "fluid-preview  mode=" + root.mode + (root.mode === "stage" ? "(" + root.stage + ")" : "")
                + "  palette=" + root.palette
                + "  scale=" + root.knobs.scale.toFixed(2)
                + "  bands=" + root.knobs.bands.toFixed(2)
                + "  sheen=" + root.knobs.sheen.toFixed(2)
                + "  equalize=" + root.knobs.equalize.toFixed(2)
                + "  speed=" + root.knobs.speed.toFixed(1) + "s"
                + "\naccent1=" + root.accent1 + "  accent2=" + root.accent2 + "  color2=" + root.color2
                + "\nqs -p ~/.config/quickshell/fluid-preview ipc call fluid set <scale|bands|sheen|equalize|saturation|brightness|speed> <v>"
                + "\nqs -p ~/.config/quickshell/fluid-preview ipc call fluid <film|grid|stage N|palette hover|palette selected>"
                + "\nqs -p ~/.config/quickshell/fluid-preview ipc call fluid <flow|swatches|hud|reload>"
        }
    }

}
