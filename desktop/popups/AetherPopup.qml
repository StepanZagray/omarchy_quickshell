import QtQuick
import "../quick"

CardWindow {
    id: aetherPopup
    required property var root

    theme: root
    revealed: root.aetherState.aetherVisible
    cardWidth: aetherBody.mode === "wallhaven" ? 580 : 460
    layerNamespace: "omarchy-aether"

    onDismiss: root.aetherState.aetherVisible = false
    onKeyPressed: function(event) {
        if (event.key === Qt.Key_Q && aetherBody.mode !== "wallhaven") {
            aetherPopup.dismiss();
            event.accepted = true;
            return;
        }
        event.accepted = aetherBody.kbdHandle(event);
    }

    Column {
        width: parent.width
        spacing: 12
        transform: Translate {
            y: (1 - aetherPopup.contentReveal) * -aetherPopup.contentTravel
        }

        PopupHeader {
            root: aetherPopup.root
            title: "AETHER"
            subtitle: aetherBody.mode.toUpperCase()
        }

        QuickAetherBody {
            id: aetherBody
            root: aetherPopup.root
            shell: aetherPopup.root
            searchableWallhaven: true
            onClose: aetherPopup.dismiss()
        }

        PopupFooter {
            root: aetherPopup.root
            text: "TAB MODE · ↑↓ SELECT · ↵ APPLY · R REFRESH · ESC"
        }
    }
}
