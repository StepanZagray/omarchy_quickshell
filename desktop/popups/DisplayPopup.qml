import QtQuick
import "../quick"

CardWindow {
    id: displayPopup
    required property var root

    theme: root
    revealed: root.displayState.displayVisible
    cardWidth: 480
    layerNamespace: "omarchy-display"

    onDismiss: root.displayState.displayVisible = false
    onKeyPressed: function(event) {
        if (event.key === Qt.Key_Q) {
            displayPopup.dismiss();
            event.accepted = true;
            return;
        }
        event.accepted = displayBody.kbdHandle(event);
    }

    Column {
        width: parent.width
        spacing: 12
        transform: Translate {
            y: (1 - displayPopup.contentReveal) * -displayPopup.contentTravel
        }

        PopupHeader {
            root: displayPopup.root
            title: "DISPLAY"
            subtitle: Math.round(displayPopup.root.displayState.warmthK) + "K  ·  BR "
                      + displayPopup.root.displayState.brightnessPct + "  ·  γ "
                      + Math.round(displayPopup.root.displayState.gammaPct) + "  ·  "
                      + displayPopup.root.displayState.monitorRate.toFixed(0) + "HZ"
            rightContent: CalendarChevron {
                root: displayPopup.root
                text: displayPopup.root.icoRefresh
                restColor: displayPopup.root.inkDeep
                font.pixelSize: 22
                onTriggered: displayPopup.root.displayState.resetDisplay()
            }
        }

        QuickDisplayBody {
            id: displayBody
            root: displayPopup.root
            shell: displayPopup.root
            showSummary: false
            closeAfterBlank: false
            onClose: displayPopup.dismiss()
        }

        PopupFooter {
            root: displayPopup.root
            text: "↑↓ ROW · ←→ ADJUST · 1-4 PRESET · R RESET · B BLANK · E EDIT · ESC"
        }
    }
}
