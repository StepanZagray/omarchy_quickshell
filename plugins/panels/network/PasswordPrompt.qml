// Inline passphrase prompt inside a NetworkRow: the identity field (802.1X
// only), the passphrase field, the connect button, and the "Connecting… /
// Wrong password" status that replaces them. The row places it and owns
// submitCredentials(); the panel owns the typed text.
import QtQuick
import qs.Commons
import qs.Ui

Item {
    id: prompt

    // The network Panel holding passwordText / identityText.
    required property var panel
    // The NetworkRow this prompt belongs to.
    required property var networkRow

    // The row's failure timer hands focus back here once "Wrong password" clears.
    function focusPassphrase() {
        pwField.forceActiveFocus();
    }

    visible: networkRow.isPasswordOpen
    implicitHeight: (idField.visible ? idField.implicitHeight + Style.space(4) : 0) + pwField.implicitHeight + Style.spacing.rowGap
    height: implicitHeight

    TextField {
        id: idField

        visible: networkRow.isEnterprise && !networkRow.isBusy && !networkRow.isFailed
        anchors.left: parent.left
        anchors.right: connectPwBtn.left
        anchors.top: parent.top
        anchors.rightMargin: Style.space(6)
        placeholderText: "Identity (user@domain)"
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        foreground: panel.bar.foreground
        horizontalPadding: Style.spacing.controlGap
        verticalPadding: Style.spacing.controlPaddingY
        enabled: !networkRow.isBusy
        text: networkRow.isPasswordOpen ? panel.identityText : ""
        onAccepted: pwField.forceActiveFocus()
        onTextChanged: {
            if (networkRow.isPasswordOpen && text !== panel.identityText)
                panel.identityText = text;

        }
        Keys.onEscapePressed: panel.cancelPasswordPrompt()
        onVisibleChanged: {
            if (visible)
                Qt.callLater(forceActiveFocus);

        }
        Component.onCompleted: {
            if (visible)
                Qt.callLater(forceActiveFocus);

        }
    }

    TextField {
        id: pwField

        visible: !networkRow.isBusy && !networkRow.isFailed
        anchors.left: parent.left
        anchors.right: connectPwBtn.left
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Style.spacing.rowGap / 2
        anchors.rightMargin: Style.space(6)
        password: true
        placeholderText: "Passphrase"
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        foreground: panel.bar.foreground
        horizontalPadding: Style.spacing.controlGap
        verticalPadding: Style.spacing.controlPaddingY
        enabled: !networkRow.isBusy
        text: networkRow.isPasswordOpen ? panel.passwordText : ""
        onAccepted: networkRow.submitCredentials()
        onTextChanged: {
            if (networkRow.isPasswordOpen && text !== panel.passwordText)
                panel.passwordText = text;

        }
        Keys.onEscapePressed: panel.cancelPasswordPrompt()
        onVisibleChanged: {
            if (visible && !networkRow.isEnterprise)
                Qt.callLater(forceActiveFocus);

        }
        Component.onCompleted: {
            if (visible && !networkRow.isEnterprise)
                Qt.callLater(forceActiveFocus);

        }
    }

    BorderSurface {
        id: statusMsgWrapper

        visible: networkRow.isBusy || networkRow.isFailed
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: Style.spacing.controlHeight
        color: Style.normalFillFor(panel.bar.foreground)
        borderSpec: Border.controlSpec("normal", panel.bar.foreground, Color.accent)
        radius: Style.cornerRadius

        Text {
            anchors.fill: parent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: networkRow.isFailed ? "Wrong password" : "Connecting…"
            color: networkRow.isFailed ? panel.bar.urgent : panel.bar.foreground
            font.family: panel.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
        }

    }

    // 22×22 right-anchored to line up with lockIndicator above. Esc closes
    // the prompt (handled by pwField.Keys.onEscapePressed)
    // so there's no separate cancel button.
    PanelActionButton {
        id: connectPwBtn

        visible: !networkRow.isBusy && !networkRow.isFailed
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        enabled: networkRow.net && pwField.text.length > 0 && (!networkRow.isEnterprise || idField.text.length > 0)
        iconText: "󰄬"
        tooltipText: "Connect"
        foreground: panel.bar.foreground
        fontFamily: panel.bar.fontFamily
        onClicked: networkRow.submitCredentials()
    }

}
