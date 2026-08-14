import QtQuick
import Quickshell
import Quickshell.Wayland

// Click-through, focused-monitor notification stack. Only the cards enter the
// input region; the rest of this layer never blocks desktop interaction.
PanelWindow {
    id: overlay

    required property var root
    property string shellScreenName: ""
    property bool fallbackScreen: false
    readonly property bool activeScreen: root.chromeState.focusedMonitorName.length > 0
                                         ? root.chromeState.focusedMonitorName === shellScreenName
                                         : fallbackScreen

    visible: activeScreen
    color: "transparent"
    implicitWidth: 420
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "omarchy-notifications"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        right: true
    }

    Column {
        id: stack

        anchors.top: parent.top
        anchors.topMargin: overlay.root.barInset + overlay.root.popupAnchorGap
        anchors.right: parent.right
        anchors.rightMargin: overlay.root.chromeState.frameThickness + overlay.root.popupAnchorGap
        width: parent.width - overlay.root.chromeState.frameThickness - overlay.root.popupAnchorGap * 2
        spacing: overlay.root.space2

        Repeater {
            model: overlay.root.notificationModel

            delegate: NotificationCard {
                id: notificationCard

                required property var modelData

                width: stack.width
                root: overlay.root
                notification: modelData
                glitchOriginX: (overlay.screen ? overlay.screen.width : overlay.width)
                               - overlay.width + stack.x + notificationCard.x
                glitchOriginY: stack.y + notificationCard.y
            }
        }
    }

    mask: Region {
        item: stack
    }
}
