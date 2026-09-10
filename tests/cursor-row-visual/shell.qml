// Visual fixture for the list-row treatment (Ui/ListItem.qml, signal rail).
// Three fixed rows on an opaque backdrop, one per state: resting, cursored,
// and current. Selection arrives on the bottom row *after* load so the rail
// exercises its real path — Loader activation on the first selection,
// animateInitial glitch-open — instead of being born settled. A second beat
// moves the cursor from the middle row to the top row so cursor release is
// on the second capture.
// Deterministic palette, independent of the theme: foreground is the stock
// ink, accent is a red the backdrop contains none of, so the test can find
// the rail and its gradient bleed by red dominance alone.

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
            WlrLayershell.namespace: "cursor-row-visual"
            WlrLayershell.layer: WlrLayer.Overlay
            exclusionMode: ExclusionMode.Ignore

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            ListItem {
                id: rowTop

                x: 440
                y: 200
                width: 400
                height: 40
                foreground: "#cacccc"
                accent1: "#ff2266"
                accent2: "#ff2266"
            }

            ListItem {
                id: rowMiddle

                x: 440
                y: 260
                width: 400
                height: 40
                foreground: "#cacccc"
                accent1: "#ff2266"
                accent2: "#ff2266"
            }

            ListItem {
                id: rowCurrent

                x: 440
                y: 320
                width: 400
                height: 40
                foreground: "#cacccc"
                accent1: "#ff2266"
                accent2: "#ff2266"
            }

            // Deterministic hover -> rest probe. Its long close duration keeps
            // the disappearing source visible in the first capture so the
            // test can distinguish a retained 3px dot from the 24px active
            // rail geometry.
            Item {
                id: hoverCloseProbe

                x: 1000
                y: 260
                width: 40
                height: 40
                property bool dotShown: true

                IndicatorLine {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    shown: hoverCloseProbe.dotShown
                    hover: hoverCloseProbe.dotShown
                    vertical: true
                    extent: Style.space(24)
                    thickness: Style.space(2)
                    hoverWidth: Style.space(3)
                    hoverHeight: Style.space(3)
                    animationDuration: 1000
                    visualYOffset: 0
                    color: "#ff2266"
                }

                Timer {
                    interval: 500
                    running: true
                    onTriggered: hoverCloseProbe.dotShown = false
                }
            }

            // Standalone instances exercise both orientations used outside
            // ListItem: bar underlines and vertical-bar panel indicators.
            IndicatorLine {
                x: 500
                y: 420
                shown: true
                extent: 100
                visualYOffset: 0
                color: "#ff2266"
            }

            IndicatorLine {
                x: 900
                y: 420
                shown: true
                vertical: true
                extent: 100
                visualYOffset: 0
                color: "#ff2266"
            }

            Timer {
                interval: 150
                running: true
                onTriggered: {
                    rowMiddle.hasCursor = true;
                    rowCurrent.current = true;
                }
            }

            Timer {
                interval: 1400
                running: true
                onTriggered: {
                    rowMiddle.hasCursor = false;
                    rowTop.hasCursor = true;
                }
            }

        }

    }

}
