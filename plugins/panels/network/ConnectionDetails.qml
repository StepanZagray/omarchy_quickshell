// Connection details grid: ping, packet loss, throughput, transfer totals,
// IP address and gateway (the last two copy on click).
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Ui

Column {
    id: details

    // The network Panel whose `info` and rates this shows.
    required property var panel

    visible: !!panel.info.iface
    width: parent.width
    spacing: Style.spacing.labelGap

    GridLayout {
        width: parent.width
        columns: 4
        columnSpacing: Style.space(20)
        rowSpacing: Style.spacing.labelGap

        // Always mounted: these two used to appear a beat after the panel
        // opened, once the first probe returned, shoving everything below
        // them down. They now hold their place and read "--" until there is
        // a sample.
        InfoLabel {
            text: "Ping"
        }

        DetailValue {
            text: panel.formatPingLatency(panel.internetPingLatency)
            color: panel.internetPingPacketLoss > 0 ? panel.bar.urgent : panel.bar.foreground
        }

        InfoLabel {
            text: "Packet Loss"
        }

        DetailValue {
            text: panel.formatPacketLoss(panel.internetPingPacketLoss)
            color: panel.internetPingPacketLoss > 0 ? panel.bar.urgent : panel.bar.foreground
        }

        InfoLabel {
            text: "Receiving"
        }

        DetailValue {
            text: panel.hasTransferStats ? panel.formatRate(panel.downloadRate) : "--"
        }

        InfoLabel {
            text: "Sending"
        }

        DetailValue {
            text: panel.hasTransferStats ? panel.formatRate(panel.uploadRate) : "--"
        }

        InfoLabel {
            text: "Downloaded"
        }

        DetailValue {
            text: panel.hasTransferStats ? panel.formatBytes(parseFloat(panel.info.rx_bytes || "0")) : "--"
        }

        InfoLabel {
            text: "Uploaded"
        }

        DetailValue {
            text: panel.hasTransferStats ? panel.formatBytes(parseFloat(panel.info.tx_bytes || "0")) : "--"
        }

        InfoLabel {
            text: "IP Address"
        }

        DetailValue {
            text: panel.info.ip || "--"
            copyable: !!panel.info.ip
            tooltipText: "Copy IP"
        }

        InfoLabel {
            text: "Gateway"
        }

        DetailValue {
            text: panel.info.gateway || "--"
            copyable: !!panel.info.gateway
            tooltipText: "Copy gateway"
        }

    }

    component DetailValue: InfoValue {
        property bool copyable: false
        property string tooltipText: "Copy to clipboard"

        Layout.fillWidth: true
        horizontalAlignment: Text.AlignRight

        MouseArea {
            id: valueMouse

            anchors.fill: parent
            enabled: copyable && parent.text !== ""
            hoverEnabled: enabled
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: details.panel.copyToClipboard(parent.text)
        }

        PanelToolTip {
            visible: valueMouse.enabled && valueMouse.containsMouse
            text: tooltipText
            fontFamily: details.panel.bar.fontFamily
        }

    }

    component InfoLabel: Text {
        color: Style.secondaryText(details.panel.bar.foreground)
        font.family: details.panel.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
    }

    component InfoValue: Text {
        color: details.panel.bar.foreground
        font.family: details.panel.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
    }

}
