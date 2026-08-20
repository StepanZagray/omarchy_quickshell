import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Ui

// Isolated rendering fixture for the shared tooltip chrome. The left tooltip
// exercises PanelToolTip's popup host; the right one is the exact visual used
// directly by the bar.
ShellRoot {
    id: root

    readonly property var captureScreen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null

    PanelWindow {
        screen: root.captureScreen
        color: "#171920"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "tooltip-unification-visual-test"

        anchors {
            top: true
            right: true
            bottom: true
            left: true
        }

        Item {
            id: popupAnchor

            x: 340
            y: 330
            width: 180
            height: 32

            PanelToolTip {
                visible: true
                text: "Panel tooltip"
                delay: 0
                timeout: -1
            }
        }

        TooltipBubble {
            x: 720
            y: 330
            text: "Bar tooltip"
        }

        mask: Region {
        }
    }
}
