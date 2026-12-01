// Top of the network panel: the connection glyph, the connection's name and
// state line (with its rotating "connected" phrases), and the hero actions --
// share QR, speed test, Wi-Fi radio switch.
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Ui

Item {
    id: hero

    // The network Panel whose state this reads and whose actions it calls.
    required property var panel

    width: parent.width
    implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, heroActions.implicitHeight)

    // Status only — the switch owns toggling, mouse and keyboard alike.
    Text {
        id: heroIcon

        text: panel.icon
        color: panel.bar.foreground
        font.family: panel.bar.fontFamily
        font.pixelSize: Style.font.display
        opacity: panel.networkManagerAvailable ? 1 : 0.5
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
    }

    // Sharing belongs to the connected-network hero rather than the scan
    // result row. The radio switch remains beside it as the other hero action.
    RowLayout {
        id: heroActions

        spacing: Style.space(8)
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter

        HeaderIconButton {
            id: qrAction

            visible: panel.canShareWifi
            iconText: "󰐲"
            tooltipText: "Show QR code"
            hasCursor: panel.qrHeaderHasCursor
            onHovered: function(on) {
                if (on)
                    panel.setHeaderCursor(panel.qrHeaderIndex);

            }
            onClicked: panel.summonWifiQr()
        }

        HeaderIconButton {
            id: speedAction

            visible: panel.canRunSpeedTest
            iconText: "󰓅"
            tooltipText: "Run a speed test"
            hasCursor: panel.speedHeaderHasCursor
            onHovered: function(on) {
                if (on)
                    panel.setHeaderCursor(panel.speedHeaderIndex);

            }
            onClicked: panel.summonSpeedTest()
        }

        ToggleSwitch {
            id: powerSwitch

            visible: panel.canToggleWifi
            checked: panel.networking.wifiEnabled
            hasCursor: panel.toggleHeaderHasCursor
            foreground: panel.bar.foreground
            Layout.alignment: Qt.AlignVCenter
            onHovered: function(on) {
                if (on)
                    panel.setHeaderCursor(panel.toggleHeaderIndex);

            }
            onToggled: panel.toggleNetwork()

            PanelToolTip {
                visible: powerSwitch.containsMouse
                text: panel.toggleHint
                fontFamily: panel.bar.fontFamily
            }

        }

    }

    Column {
        id: heroLabels

        anchors.left: heroIcon.right
        anchors.leftMargin: Style.space(14)
        anchors.right: parent.right
        anchors.rightMargin: heroActions.width > 0 ? heroActions.width + Style.space(12) : 0
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(2)

        // Link detail rides inline after the name — "Ethernet (2.5gbit)" —
        // rather than in a pill, which crowded the on/off switch.
        Text {
            id: heroSsid

            readonly property string title: {
                if (panel.info.type === "wifi")
                    return panel.info.ssid || "Wi-Fi";

                if (panel.info.type === "ethernet")
                    return "Ethernet";

                return panel.info.iface || (panel.kind === "disconnected" ? "Disconnected" : "No connection");
            }
            readonly property string detail: panel.headerDetail()

            width: parent.width
            text: heroSsid.detail !== "" ? heroSsid.title + " (" + heroSsid.detail + ")" : heroSsid.title
            color: panel.bar.foreground
            font.family: panel.bar.fontFamily
            font.pixelSize: Style.font.title
            font.bold: true
            elide: Text.ElideRight
        }

        Text {
            id: heroMeta

            width: parent.width
            text: {
                if (panel.internetNotice !== "")
                    return panel.internetNotice;

                if (panel.info.type === "wifi") {
                    if (panel.canDisconnect)
                        return connectionPhrases.current.toUpperCase();

                    if (panel.kind === "disconnected")
                        return "NOT CONNECTED";

                    return "";
                }
                if (panel.info.type === "ethernet")
                    return connectionPhrases.current.toUpperCase();

                if (panel.kind === "disconnected")
                    return "NOT CONNECTED";

                return "";
            }
            visible: text !== ""
            color: panel.internetNotice !== "" ? panel.bar.urgent : Style.tertiaryText(panel.bar.foreground)
            font.family: panel.bar.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
            font.letterSpacing: Style.sectionHeaderSpacing
            elide: Text.ElideRight
        }

    }

    PhraseSwap {
        id: connectionPhrases

        target: heroMeta
        active: panel.internetNotice === "" && (panel.info.type === "ethernet" || (panel.info.type === "wifi" && panel.canDisconnect))
        running: panel.opened
        phrases: ["Wiring bits", "Handling packets", "Sorting frames", "Hauling bytes", "Routing crumbs", "Counting collisions", "Bending light"]
    }

    component HeaderIconButton: PanelActionButton {
        size: Style.space(32)
        fontSize: Style.font.iconLarge
        foreground: hero.panel.bar.foreground
        fontFamily: hero.panel.bar.fontFamily
        Layout.alignment: Qt.AlignVCenter
    }

}
