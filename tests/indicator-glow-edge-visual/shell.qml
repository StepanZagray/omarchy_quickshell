// Minimal native-window clipping fixture for Ui/IndicatorLine. All four edge
// bars deliberately put the painted line on their visual inner edge.
// A correct edge-surface host reserves a transparent window gutter beyond
// that edge, allowing BorderGlow to paint into it without moving the line.

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Ui

ShellRoot {
    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            required property var modelData

            screen: modelData
            color: "#101315"
            WlrLayershell.namespace: "indicator-glow-edge-backdrop"
            WlrLayershell.layer: WlrLayer.Background
            exclusionMode: ExclusionMode.Ignore

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

        }

    }

    Variants {
        model: Quickshell.screens

        delegate: EdgeSpillWindow {
            required property var modelData

            screen: modelData
            edge: "top"
            visualThickness: Style.bar.sizeHorizontal
            visualColor: "#20252a"
            reserveSpace: false
            WlrLayershell.namespace: "indicator-glow-top-edge"
            WlrLayershell.layer: WlrLayer.Overlay

            visualData: IndicatorLine {
                x: 500
                y: parent.height - height
                shown: true
                extent: 100
                visualYOffset: 0
                color: "#ff2266"
            }

        }

    }

    Variants {
        model: Quickshell.screens

        delegate: EdgeSpillWindow {
            required property var modelData

            screen: modelData
            edge: "left"
            visualThickness: Style.bar.sizeVertical
            visualColor: "#20252a"
            reserveSpace: false
            WlrLayershell.namespace: "indicator-glow-left-edge"
            WlrLayershell.layer: WlrLayer.Overlay

            visualData: IndicatorLine {
                x: parent.width - width
                y: 420
                shown: true
                vertical: true
                extent: 100
                visualYOffset: 0
                color: "#ff2266"
            }

        }

    }

    Variants {
        model: Quickshell.screens

        delegate: EdgeSpillWindow {
            required property var modelData

            screen: modelData
            edge: "bottom"
            visualThickness: Style.bar.sizeHorizontal
            visualColor: "#20252a"
            reserveSpace: false
            WlrLayershell.namespace: "indicator-glow-bottom-edge"
            WlrLayershell.layer: WlrLayer.Overlay

            visualData: IndicatorLine {
                x: 700
                y: 0
                shown: true
                extent: 100
                visualYOffset: 0
                color: "#ff2266"
            }

        }

    }

    Variants {
        model: Quickshell.screens

        delegate: EdgeSpillWindow {
            required property var modelData

            screen: modelData
            edge: "right"
            visualThickness: Style.bar.sizeVertical
            visualColor: "#20252a"
            reserveSpace: false
            WlrLayershell.namespace: "indicator-glow-right-edge"
            WlrLayershell.layer: WlrLayer.Overlay

            visualData: IndicatorLine {
                x: 0
                y: 560
                shown: true
                vertical: true
                extent: 100
                visualYOffset: 0
                color: "#ff2266"
            }

        }

    }

    // A parked surface must move its transparent gutter offscreen too. If it
    // only moves by visualThickness, this indicator leaks onto the top edge.
    Variants {
        model: Quickshell.screens

        delegate: EdgeSpillWindow {
            required property var modelData

            screen: modelData
            edge: "top"
            visualThickness: Style.bar.sizeHorizontal
            reserveSpace: false
            parked: true
            WlrLayershell.namespace: "indicator-glow-parked-edge"
            WlrLayershell.layer: WlrLayer.Overlay

            visualData: IndicatorLine {
                x: 900
                y: parent.height - height
                shown: true
                extent: 100
                visualYOffset: 0
                color: "#ff2266"
            }

        }

    }

}
