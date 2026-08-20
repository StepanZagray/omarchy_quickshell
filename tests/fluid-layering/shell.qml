import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Ui

// Production layering fixture: selected state lives on HEADLESS-1 and hover
// state on HEADLESS-2. FluidSurface must create a fixed-screen field for both,
// below each output's Overlay button content.
ShellRoot {
    id: root

    readonly property bool solidMode: Quickshell.env("FLUID_TEST_SOLID") === "1"

    function disableFluidEffects() {
        if (!solidMode || !Style.fluidEffectsEnabled)
            return;

        var overrides = {};
        var current = Style.styleOverrides || {};
        for (var key in current)
            overrides[key] = current[key];
        overrides["fluid-effects"] = "false";
        Style.styleOverrides = overrides;
    }

    Component.onCompleted: Qt.callLater(disableFluidEffects)

    Timer {
        interval: 20
        repeat: true
        running: root.solidMode && Style.fluidEffectsEnabled
        onTriggered: root.disableFluidEffects()
    }

    // Regression fixture for output-edge bleed: the fluid field should remain
    // visible just inside this selected cutout without painting the monitor's
    // physical perimeter.
    QtObject {
        id: edgeMaskPublisher

        property bool visible: true

        function fluidMaskSnapshot(screenName) {
            if (screenName !== "HEADLESS-1")
                return null;

            return {
                "x": 0,
                "y": 300,
                "width": 72,
                "height": 220,
                "radius": 0,
                "power": 4,
                "hot": 0,
                "hover": 0,
                "selected": 1,
                "clipX": 0,
                "clipY": 0,
                "clipWidth": 1920,
                "clipHeight": 1080
            };
        }

        Component.onCompleted: FluidField.registerButton(edgeMaskPublisher)
        Component.onDestruction: FluidField.unregisterButton(edgeMaskPublisher)
    }

    QtObject {
        id: maskPublisher

        property bool visible: true
        property bool swapped: false

        function fluidMaskSnapshot(screenName) {
            if (screenName !== "HEADLESS-1" && screenName !== "HEADLESS-2")
                return null;

            var hovered = (screenName === "HEADLESS-2") !== swapped;
            return {
                "x": 802,
                "y": 492,
                "width": 316,
                "height": 96,
                "radius": 12,
                "power": 4,
                "hot": hovered ? 1 : 0,
                "hover": hovered ? 1 : 0,
                "selected": hovered ? 0 : 1,
                "clipX": 0,
                "clipY": 0,
                "clipWidth": 1920,
                "clipHeight": 1080
            };
        }

        Component.onCompleted: FluidField.registerButton(maskPublisher)
        Component.onDestruction: FluidField.unregisterButton(maskPublisher)
    }

    // Rapidly swap hover and selection between outputs. The old implementation
    // responded by moving one live PanelWindow and reached the
    // ProxyWindowBase::setScreen crash path.
    Timer {
        interval: 40
        repeat: true
        running: true
        onTriggered: {
            maskPublisher.swapped = !maskPublisher.swapped;
            FluidField.buttonChanged();
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: Component {
            PanelWindow {
                required property var modelData

                screen: modelData
                color: "#171920"
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.namespace: "fluid-layering-background"

                anchors {
                    top: true
                    right: true
                    bottom: true
                    left: true
                }

                mask: Region {
                }

            }

        }

    }

    Variants {
        model: Quickshell.screens

        delegate: Component {
            PanelWindow {
                id: overlay

                required property var modelData

                screen: modelData
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "fluid-layering-button"

                anchors {
                    top: true
                    right: true
                    bottom: true
                    left: true
                }

                Button {
                    anchors.centerIn: parent
                    width: 320
                    height: 100
                    iconText: "I"
                    text: overlay.modelData.name === "HEADLESS-1" ? "SELECTED" : "HOVER"
                    selected: overlay.modelData.name === "HEADLESS-1"
                    hasCursor: overlay.modelData.name === "HEADLESS-2"
                    foreground: "white"
                    accent: "white"
                    borderAccent: "white"
                    background: "transparent"
                    fontSize: 40
                    iconSize: 48
                    horizontalPadding: 24
                    verticalPadding: 16
                }

                ToggleSwitch {
                    x: 720
                    y: 700
                    checked: true
                    interactive: false
                    cursorRing: false
                    trackHeight: 64
                    trackWidth: 128
                    knobSize: 48
                    knobInset: 8
                    foreground: "white"
                    accent: "#9f88c3"
                }

                Button {
                    id: languageBadge

                    x: 1030
                    y: 690
                    width: 84
                    height: 84
                    text: "EN"
                    selected: true
                    interactive: false
                    foreground: "white"
                    accent: "#9f88c3"
                    borderAccent: "white"
                    fontSize: 30
                    horizontalPadding: 0
                    verticalPadding: 0
                }

                mask: Region {
                }

            }

        }

    }

    FluidSurface {
    }

}
