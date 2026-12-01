// One Wi-Fi network row (see the note below). Owns the row's derived state,
// pointer handling, status line, padlock/forget end slot and the failure
// timer; the passphrase prompt itself is PasswordPrompt.qml.
import QtQuick
import Quickshell.Networking
import qs.Commons
import qs.Ui

// A single Wi-Fi network entry. Collapses to a one-line pill normally;
// expands inline to a passphrase prompt when the user picks a protected
// network we don't have credentials for. Clicking a connected row
// disconnects.
ListItem {
    id: row

    // The network Panel whose state this row reflects and whose actions it calls.
    required property var panel
    required property var net
    required property int index
    readonly property bool isConnected: net && net.connected
    readonly property bool isKnown: !!(net && net.known)
    readonly property bool isProtected: net ? panel.isProtected(net.security) : false
    readonly property bool isEnterprise: net ? (net.security === WifiSecurityType.Wpa2Eap || net.security === WifiSecurityType.WpaEap) : false
    readonly property bool canForget: isKnown && !panel.busy
    readonly property bool isSelected: panel.focusSection === "wifi" && panel.selectedIndex === index
    readonly property bool forgetFocused: !panel.busy && isSelected && panel.wifiActionFocused && canForget
    // Revealed by pointing at the row or landing on it with the keyboard,
    // the way the bluetooth rows do it. Hunting for it inside the padlock's
    // own 22px band is how a forget option goes unfound.
    readonly property bool forgetVisible: canForget && (forgetFocused || rowMouse.containsMouse || (isSelected && panel.cursorActive))
    // Gate on the matching *Kind/*Reason being non-empty so a hidden-SSID
    // row (ssid == "") doesn't match the "" defaults of actionSsid etc.
    readonly property bool isBusy: panel.actionKind !== "" && panel.actionSsid === (net ? net.ssid : "")
    readonly property bool isFailed: panel.failureReason !== "" && panel.failureSsid === (net ? net.ssid : "")
    readonly property bool isPasswordOpen: panel.passwordSsid !== "" && panel.passwordSsid === (net ? net.ssid : "")
    readonly property string statusText: {
        if (!net)
            return "";

        if (isPasswordOpen)
            return "";

        if (isBusy && panel.actionKind === "connect")
            return "Connecting…";

        if (isBusy && panel.actionKind === "disconnect")
            return "Disconnecting…";

        if (isBusy && panel.actionKind === "forget")
            return "Forgetting…";

        if (isFailed)
            return panel.failureReason || "Failed";

        if (isConnected)
            return "Connected";

        return "";
    }
    readonly property color statusColor: {
        if (isFailed)
            return panel.bar.urgent;

        if (isBusy)
            return panel.bar.foreground;

        if (isConnected)
            return panel.bar.foreground;

        return Style.tertiaryText(panel.bar.foreground);
    }
    // The row body is the top band only: an open passphrase prompt grows
    // the row underneath it, so the slot children centre on this height
    // rather than on the row's own (which would drift them down over the
    // prompt).
    readonly property real bodyHeight: Math.max(networkIcon.implicitHeight, networkInfo.implicitHeight, rightAction.implicitHeight) + Style.spacing.rowPaddingX

    function submitCredentials() {
        if (!net || panel.busy || panel.passwordText.length === 0)
            return ;

        if (!isEnterprise)
            return panel.connectWithPassphrase(net.ssid, panel.passwordText);

        if (panel.identityText.length > 0)
            panel.connectEnterprise(net.ssid, panel.identityText, panel.passwordText);

    }

    objectName: "wifi-row:" + (net ? net.ssid : "")
    hasCursor: !panel.busy && panel.cursorActive && isSelected && !panel.wifiActionFocused
    current: isConnected
    foreground: panel.bar.foreground
    // The padlock is always there for protected networks and the forget
    // button comes and goes, so pin the band to both instead of letting it
    // collapse on child count.
    endIconVisible: isProtected || forgetVisible
    implicitHeight: bodyHeight + (isPasswordOpen ? passwordPanel.implicitHeight + Style.spacing.md : 0)
    height: implicitHeight

    MouseArea {
        id: rowMouse

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: row.bodyHeight
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        enabled: !panel.busy
        // Move the cursor here when the mouse enters; mouse leaving doesn't
        // clear it (so the cursor stays where the mouse last was and
        // subsequent j/k pick up from this row).
        onContainsMouseChanged: {
            if (containsMouse) {
                panel.cursorActive = true;
                panel.focusSection = "wifi";
                panel.selectedIndex = row.index;
                panel.wifiActionFocused = false;
            }
        }
        onClicked: {
            if (!row.net)
                return ;

            // Resync cursor in case keyboard nav moved it away while the mouse
            // stayed parked on this row — the click target is unambiguously here.
            panel.cursorActive = true;
            panel.focusSection = "wifi";
            panel.selectedIndex = row.index;
            panel.wifiActionFocused = false;
            if (row.isConnected) {
                panel.disconnectRow(row.net.ssid);
                return ;
            }
            if (row.isProtected && !row.isKnown) {
                panel.openPasswordPrompt(row.net.ssid);
                return ;
            }
            panel.connectKnown(row.net.ssid);
        }
    }

    Timer {
        id: failureTimer

        interval: 2000
        running: row.isFailed && row.isPasswordOpen
        onTriggered: {
            panel.failureSsid = "";
            panel.failureReason = "";
            passwordPanel.focusPassphrase();
        }
    }

    // Inline passphrase prompt — shown when we hit a protected network we
    // don't have saved credentials for, or when a connect fails because the
    // saved passphrase is wrong. Submitting (Enter or the check button) fires
    // connect; Esc cancels back to the row.
    PasswordPrompt {
        id: passwordPanel

        panel: row.panel
        networkRow: row
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: rowMouse.bottom
        anchors.leftMargin: Style.space(10)
        anchors.rightMargin: Style.space(10)
        anchors.topMargin: Style.space(4)
    }

    icon: Text {
        id: networkIcon

        anchors.horizontalCenter: parent.horizontalCenter
        y: (row.bodyHeight - height) / 2
        text: row.net ? panel.wifiIconFor(row.net.signal) : ""
        color: row.statusColor
        font.family: panel.bar.fontFamily
        font.pixelSize: Style.font.title
    }

    content: Column {
        id: networkInfo

        width: parent.width
        y: (row.bodyHeight - height) / 2
        spacing: Style.space(1)

        Text {
            text: row.net ? (row.net.ssid || "Hidden") : ""
            color: panel.bar.foreground
            font.family: panel.bar.fontFamily
            font.pixelSize: Style.font.body
            elide: Text.ElideRight
            width: parent.width
        }

        Text {
            // Signal strength is conveyed by the wifi-bars icon and the
            // right-edge glyph/buttons carry protection or forget affordances,
            // so the second line only carries action status (Connecting…,
            // Connected, Failed, etc.). Collapses to zero height when empty
            // so rows without status keep a tight one-line look.
            text: row.statusText
            visible: row.statusText !== ""
            color: row.statusColor
            font.family: panel.bar.fontFamily
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
            width: parent.width
        }

    }
    // A padlock for protected networks at rest; a forget button in its place

    // whenever the row is under the pointer or the keyboard cursor. The band
    // keeps one width either way so the name beside it never reflows.
    endIcon: Item {
        id: rightAction

        visible: row.isProtected || row.forgetVisible
        width: Math.max(Style.space(22), forgetBtn.implicitWidth)
        implicitHeight: Math.max(lockIndicator.implicitHeight, forgetBtn.implicitHeight)
        y: (row.bodyHeight - height) / 2

        Text {
            id: lockIndicator

            width: parent.width
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignHCenter
            visible: row.isProtected && !row.forgetVisible
            text: "󰌾"
            color: Style.tertiaryText(panel.bar.foreground)
            font.family: panel.bar.fontFamily
            font.pixelSize: Style.font.subtitle
        }

        PanelActionButton {
            id: forgetBtn

            anchors.centerIn: parent
            visible: row.forgetVisible
            iconText: "󰅙"
            tooltipText: "Forget network"
            // Destructive, so it answers in the urgent ink rather than the
            // ordinary accent every other row action uses.
            hoverColor: panel.bar.urgent
            foreground: panel.bar.foreground
            fontFamily: panel.bar.fontFamily
            hasCursor: row.forgetFocused
            onHovered: function(isHovered) {
                if (!isHovered) {
                    if (rowMouse.containsMouse)
                        panel.wifiActionFocused = false;

                    return ;
                }
                panel.cursorActive = true;
                panel.focusSection = "wifi";
                panel.selectedIndex = row.index;
                panel.wifiActionFocused = true;
            }
            onClicked: {
                if (row.net)
                    panel.requestForget(row.net);

            }
        }

    }

}
