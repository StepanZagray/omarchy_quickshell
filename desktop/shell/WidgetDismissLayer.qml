import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: dismissLayer

    required property var root
    property string shellScreenName: ""
    readonly property string activeScreen: root.chromeState.popupAnchorScreen || root.chromeState.focusedScreenName()
    readonly property bool widgetOpen: root.calendarState.calendarVisible || root.mediaState.mediaVisible || root.powerMenuVisible

    visible: false
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: clickRegion
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "omarchy-widget-dismiss"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    Region {
        id: clickRegion

        x: 0
        y: 0
        width: dismissLayer.width
        height: dismissLayer.height
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.001)

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            preventStealing: true
            onPressed: {
                dismissLayer.root.calendarState.calendarVisible = false;
                dismissLayer.root.mediaState.mediaVisible = false;
                dismissLayer.root.powerMenuVisible = false;
                mouse.accepted = true;
            }
        }

    }

}
