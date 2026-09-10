// Visual fixture for the free-standing card shadow (fx/CardShadow.qml, driven
// by BorderSurface.shadow). One opaque backdrop, one card, nothing else — so
// every pixel outside the card is either backdrop or shadow, and the test can
// read the falloff straight off the capture.
//
// CARD_SHADOW_VISUAL_ON=0 renders the same card with the shadow off, giving the
// baseline the test differences against.

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Ui

ShellRoot {
    id: shell

    readonly property bool shadowOn: Quickshell.env("CARD_SHADOW_VISUAL_ON") === "1"

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            required property var modelData

            screen: modelData
            color: "#3a3a44"
            WlrLayershell.namespace: "card-shadow-visual"
            WlrLayershell.layer: WlrLayer.Overlay
            exclusionMode: ExclusionMode.Ignore

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            BorderSurface {
                anchors.centerIn: parent
                width: 400
                height: 240
                radius: Style.frameCornerRadius
                color: "#171920"
                borderSpec: Border.flat("#66f0f0f4", 1)
                shadow: shell.shadowOn
            }
        }
    }
}
