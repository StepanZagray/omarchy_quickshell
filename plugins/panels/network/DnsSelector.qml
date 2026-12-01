// DNS provider section: the header and the four provider pills.
import QtQuick
import qs.Commons
import qs.Ui

Column {
    id: dnsSelector

    // The network Panel whose DNS state and cursor this reads and drives.
    required property var panel

    width: parent.width
    spacing: Style.space(10)

    PanelSectionHeader {
        text: "DNS PROVIDER"
        foreground: panel.bar.foreground
        fontFamily: panel.bar.fontFamily
    }

    Row {
        id: dnsRow

        readonly property int count: 4
        readonly property real cellWidth: (width - spacing * (count - 1)) / count

        width: parent.width
        spacing: Style.space(6)

        DnsProviderPill {
            provider: "DHCP"
            index: 0
            tooltipText: "Use DNS from DHCP"
            width: dnsRow.cellWidth
            onClicked: panel.setDns(provider)
        }

        DnsProviderPill {
            provider: "Cloudflare"
            index: 1
            tooltipText: "Set DNS to Cloudflare"
            width: dnsRow.cellWidth
            onClicked: panel.setDns(provider)
        }

        DnsProviderPill {
            provider: "Google"
            index: 2
            tooltipText: "Set DNS to Google"
            width: dnsRow.cellWidth
            onClicked: panel.setDns(provider)
        }

        DnsProviderPill {
            provider: "Custom"
            index: 3
            tooltipText: "Set custom DNS servers"
            width: dnsRow.cellWidth
            onClicked: panel.setDns(provider)
        }

    }

    // One DNS provider pill. The cursor + current visuals come entirely from
    // ListItem; this component just binds them to the panel's cursor
    // state and renders the label/tooltip/click target.
    component DnsProviderPill: Button {
        id: pill

        required property string provider
        required property int index

        text: provider
        fontSize: Style.font.bodySmall
        foreground: dnsSelector.panel.bar.foreground
        fontFamily: dnsSelector.panel.bar.fontFamily
        horizontalPadding: Style.spacing.controlPaddingX
        verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
        bordered: true
        // Map the panel's domain semantics onto Button's structural props:
        // `current DNS` is the pill's `active` fill; the keyboard cursor lights
        // up `hasCursor`.
        active: dnsSelector.panel.dnsProvider === provider
        hasCursor: dnsSelector.panel.cursorActive && dnsSelector.panel.focusSection === "dns" && dnsSelector.panel.dnsIndex === index
        onHovered: function(isHovered) {
            if (!isHovered)
                return ;

            dnsSelector.panel.cursorActive = true;
            dnsSelector.panel.focusSection = "dns";
            dnsSelector.panel.dnsIndex = pill.index;
        }
    }

}
