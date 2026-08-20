import QtQuick
import Quickshell
import Quickshell.Wayland

// Deterministic render harness for tests/fluid-distribution-test.sh.
// It renders one real fluidDebug.frag stage at a fixed phase and with the
// production QML defaults supplied by the test process.
ShellRoot {
    id: root

    readonly property int requestedStage: parseInt(Quickshell.env("FLUID_TEST_STAGE"))
    readonly property real requestedPhase: Number(Quickshell.env("FLUID_TEST_PHASE"))
    readonly property real requestedEqualize: Number(Quickshell.env("FLUID_TEST_EQUALIZE"))
    readonly property real requestedScale: Number(Quickshell.env("FLUID_TEST_SCALE"))
    readonly property real requestedWarpScale: Number(Quickshell.env("FLUID_TEST_WARP_SCALE"))
    readonly property real requestedWarpFold: Number(Quickshell.env("FLUID_TEST_WARP_FOLD"))
    readonly property real requestedWarpAmount: Number(Quickshell.env("FLUID_TEST_WARP_AMOUNT"))
    readonly property real requestedBands: Number(Quickshell.env("FLUID_TEST_BANDS"))
    readonly property var captureScreen: {
        for (var i = 0; i < Quickshell.screens.length; i++) {
            if (Quickshell.screens[i].name === "HEADLESS-1")
                return Quickshell.screens[i];

        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    PanelWindow {
        screen: root.captureScreen
        color: "black"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "fluid-distribution-test"
        exclusionMode: ExclusionMode.Ignore

        anchors {
            top: true
            right: true
            bottom: true
            left: true
        }

        ShaderEffect {
            property vector2d uSize: Qt.vector2d(width, height)
            property real uTime: requestedPhase
            property real uScale: requestedScale
            property real uWarpScale: requestedWarpScale
            property real uWarpFold: requestedWarpFold
            property real uWarpAmount: requestedWarpAmount
            property real uBands: requestedBands
            property real uSheen: 0.18
            property real uEqualize: requestedEqualize
            property real uStage: requestedStage
            property real uSaturation: 1.55
            property real uBrightness: 1.35
            property vector3d uSplits: Qt.vector3d(0.05, 0.075, 0.5375)
            property color uStop0: "#ffffff"
            property color uStop1: "#f7768e"
            property color uStop2: "#788ce8"
            property color uStop3: "#9f88c3"

            anchors.fill: parent
            blending: false
            fragmentShader: Quickshell.env("FLUID_TEST_SHADER_URL")
        }

        mask: Region {
        }

    }

}
