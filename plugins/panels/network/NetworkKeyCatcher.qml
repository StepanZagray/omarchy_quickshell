// Keyboard routing for the network panel: the j/k/h/l cursor walk across
// header actions, band, DNS and the Wi-Fi list; Enter, x, Esc, Tab, r and w;
// and handing keys to the forget confirmation while it is open. The panel's
// content is placed inside it as children (see Panel.qml).
import QtQuick
import qs.Ui

PanelKeyCatcher {
    // The network Panel whose cursor state this moves and whose actions it calls.
    required property var panel
    // The forget ConfirmDialog, which owns h/l/Enter/Tab/Esc while open.
    required property var confirm

    // Freeze the cursor model while the inline password prompt is open;
    // the TextField inside owns input until Esc/Enter/Cancel.
    blocked: panel.passwordSsid !== ""
    // `x` forgets the highlighted network. Opt-in because the catcher
    // leaves it off by default; safe here because it only opens the
    // confirmation below.
    deleteKeyEnabled: true
    onMoveRequested: function(dx, dy) {
        // While the confirmation is up it owns the keyboard: h/l walk
        // its two buttons and nothing reaches the panel behind it.
        if (panel.forgetConfirmOpen) {
            if (dx !== 0)
                confirm.toggleSelection();

            return ;
        }
        if (!panel.cursorActive) {
            panel.cursorActive = true;
            if (dy >= 0)
                return ;

        }
        if (dy !== 0) {
            // Vertical order is header ⇄ band ⇄ DNS ⇄ wifi, with the band section
            // dropping out of the chain entirely when it isn't on screen.
            if (panel.focusSection === "header") {
                if (dy > 0) {
                    if (panel.canSelectBand) {
                        panel.focusSection = "band";
                        panel.bandAutoFocused = true;
                    } else {
                        panel.focusSection = "dns";
                    }
                }
            } else if (panel.focusSection === "band") {
                // Automatic on the header line, then the pills -- which collapse
                // away under Automatic, leaving a single row to walk.
                if (dy < 0) {
                    if (!panel.bandAutoFocused) {
                        panel.bandAutoFocused = true;
                    } else if (panel.headerActionCount > 0) {
                        panel.focusSection = "header";
                        panel.headerIndex = 0;
                    }
                } else if (panel.bandAutoFocused && panel.bandPillsVisible) {
                    panel.bandAutoFocused = false;
                } else {
                    panel.focusSection = "dns";
                }
            } else if (panel.focusSection === "dns") {
                // k from DNS moves up into the band section when it's on screen,
                // then the disconnect button; otherwise stays put. j drops into the
                // wifi list if there's anywhere to land.
                if (dy < 0) {
                    if (panel.canSelectBand) {
                        panel.focusSection = "band";
                        panel.bandAutoFocused = !panel.bandPillsVisible;
                    } else if (panel.headerActionCount > 0) {
                        panel.focusSection = "header";
                        panel.headerIndex = 0;
                    }
                } else if (!panel.busy && panel.wifiNetworks.length > 0) {
                    panel.focusSection = "wifi";
                    if (panel.selectedIndex < 0)
                        panel.selectedIndex = 0;

                }
            } else {
                // wifi
                // k from the top row escapes back up to the DNS row rather than
                // wrapping around to the bottom of the list.
                if (dy < 0 && panel.selectedIndex <= 0) {
                    panel.focusSection = "dns";
                    panel.wifiActionFocused = false;
                } else {
                    panel.selectByDelta(dy);
                }
            }
        }
        if (dx !== 0) {
            if (panel.focusSection === "header") {
                panel.selectHeaderByDelta(dx);
            } else if (panel.focusSection === "band") {
                if (!panel.bandAutoFocused)
                    panel.selectBandByDelta(dx);

            } else if (panel.focusSection === "dns")
                panel.selectDnsByDelta(dx);
            else if (panel.focusSection === "wifi")
                panel.selectWifiActionByDelta(dx);
        }
    }
    onActivateRequested: {
        if (panel.forgetConfirmOpen) {
            confirm.activateSelection();
            return ;
        }
        if (panel.cursorActive) {
            if (panel.focusSection === "header")
                panel.activateHeader();
            else if (panel.focusSection === "band")
                panel.activateBand();
            else if (panel.focusSection === "dns")
                panel.activateDns();
            else
                panel.activateSelected();
        }
    }
    onDeleteRequested: {
        if (panel.forgetConfirmOpen)
            return ;

        panel.forgetSelected();
    }
    onCloseRequested: {
        if (panel.forgetConfirmOpen) {
            panel.cancelForget();
            return ;
        }
        panel.close();
    }
    onTabRequested: function(direction) {
        if (panel.forgetConfirmOpen) {
            confirm.toggleSelection();
            return ;
        }
        panel.switchPanel(direction);
    }
    onTextKey: function(t) {
        if (panel.forgetConfirmOpen)
            return ;

        if (t === "r" || t === "R")
            panel.refresh();
        else if (t === "w" || t === "W")
            panel.toggleNetwork();
    }
}
