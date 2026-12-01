import QtQuick
import qs.Commons
import qs.Ui

// Two-line device row showing name + live status. Pending state is owned
// by the panel so it survives rows moving between sections.
// Used by ConnectedDeviceList.qml and DeviceListDelegate.qml; every action and
// cursor write goes through `panel` (Panel.qml).
ListItem {
    id: row

    required property var panel
    required property var dev
    required property int rowIndex
    required property string sectionName
    required property bool isDiscovered
    readonly property bool isConnected: dev && dev.connected
    readonly property int devState: dev && dev.state !== undefined ? dev.state : -1
    readonly property string action: panel.pendingAction(dev ? dev.address : "")
    readonly property string actionTooltip: {
        if (!dev)
            return "";

        if (isConnected)
            return "Disconnect";

        if (isDiscovered)
            return "Pair";

        return "Connect";
    }
    readonly property bool rowSelected: panel.rowHasCursor(sectionName, rowIndex)
    readonly property bool forgetAvailable: panel.canForget(sectionName) && !isDiscovered
    readonly property bool showForgetButton: panel.showsForgetButton(sectionName, rowIndex) || (forgetAvailable && rowMouse.containsMouse)
    readonly property string statusText: {
        if (!dev)
            return "";

        if (action === "forgetting")
            return "Forgetting…";

        if (action === "disconnecting" || devState === 2)
            return "Disconnecting…";

        if (isConnected) {
            if (dev.batteryAvailable)
                return Math.round(dev.battery * 100) + "%";

            return sectionName === "connected" ? "" : "Connected";
        }
        if (action === "connecting" || devState === 3 || dev.pairing === true)
            return "Connecting…";

        if (isDiscovered)
            return "";

        return "";
    }
    readonly property color statusColor: {
        if (isConnected)
            return panel.bar.foreground;

        if (action !== "" || devState === 3 || dev.pairing === true)
            return panel.bar.foreground;

        return Style.tertiaryText(panel.bar.foreground);
    }

    hasCursor: rowSelected && !panel.actionFocused
    current: isConnected
    foreground: panel.bar.foreground
    // Reserve the end band on every row that can ever show the forget
    // button: collapsing it until the cursor arrives handed its width to
    // the name, which re-truncated as the cursor moved.
    endIconVisible: forgetAvailable
    implicitHeight: Math.max(deviceIcon.implicitHeight, info.implicitHeight, forgetBtn.implicitHeight) + Style.spacing.rowPaddingX

    MouseArea {
        id: rowMouse

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: row.dev ? Qt.PointingHandCursor : Qt.ArrowCursor
        onContainsMouseChanged: {
            if (containsMouse) {
                panel.cursorActive = true;
                panel.focusSection = row.sectionName;
                panel.selectedIndex = row.rowIndex;
                panel.actionFocused = false;
            }
        }
        onClicked: function(mouse) {
            var dev = panel.deviceFor(row);
            if (!dev)
                return ;

            if (mouse.button === Qt.RightButton) {
                if (row.isConnected)
                    panel.disconnectDevice(dev);
                else if (!row.isDiscovered)
                    panel.requestForgetDevice(dev);
                return ;
            }
            if (row.isConnected)
                panel.disconnectDevice(dev);
            else
                panel.connectDevice(dev);
        }
    }

    PanelToolTip {
        visible: row.actionTooltip !== "" && rowMouse.containsMouse && !panel.actionFocused
        text: row.actionTooltip
        fontFamily: panel.bar.fontFamily
    }

    icon: Text {
        id: deviceIcon

        anchors.centerIn: parent
        text: row.isConnected ? "󰂱" : "󰂯"
        color: row.statusColor
        font.family: panel.bar.fontFamily
        font.pixelSize: Style.font.heading
    }

    content: Column {
        id: info

        width: parent.width
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(1)

        Text {
            text: panel.deviceLabel(row.dev) || "Device"
            color: panel.bar.foreground
            font.family: panel.bar.fontFamily
            font.pixelSize: Style.font.body
            elide: Text.ElideRight
            width: parent.width
        }

        // The status line opens and closes over the shared motion timing
        // instead of snapping the row to two lines. It keeps showing its
        // last text while it closes.
        Text {
            id: statusLine

            property string shownText: ""

            Component.onCompleted: shownText = row.statusText
            height: row.statusText !== "" ? implicitHeight : 0
            visible: height > 0
            clip: true
            text: shownText
            color: row.statusColor
            font.family: panel.bar.fontFamily
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
            width: parent.width

            Connections {
                function onStatusTextChanged() {
                    if (row.statusText !== "")
                        statusLine.shownText = row.statusText;

                }

                target: row
            }

            Behavior on height {
                NumberAnimation {
                    duration: Style.animationDuration
                    easing.type: Easing.OutCubic
                }

            }

        }

    }

    endIcon: Item {
        id: forgetSlot

        width: Math.max(Style.space(22), forgetBtn.implicitWidth)
        implicitHeight: forgetBtn.implicitHeight

        PanelActionButton {
            id: forgetBtn

            anchors.centerIn: parent
            visible: row.showForgetButton
            iconText: "󰅙"
            tooltipText: "Forget device"
            // Destructive action: hoverColor is PanelActionButton's semantic override.
            hoverColor: panel.bar.urgent
            foreground: panel.bar.foreground
            fontFamily: panel.bar.fontFamily
            hasCursor: row.rowSelected && panel.actionFocused
            onHovered: function(isHovered) {
                if (!isHovered) {
                    if (rowMouse.containsMouse)
                        panel.actionFocused = false;

                    return ;
                }
                panel.cursorActive = true;
                panel.focusSection = row.sectionName;
                panel.selectedIndex = row.rowIndex;
                panel.actionFocused = true;
            }
            onClicked: {
                var dev = panel.deviceFor(row);
                if (!dev)
                    return ;

                panel.requestForgetDevice(dev);
            }
        }

    }

}
