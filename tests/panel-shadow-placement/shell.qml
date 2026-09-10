// Placement + shadow fixture for the two free-standing panel hosts.
//
// Ui/PanelCard.qml grew its xdg-popup surface by Style.shadow.spill on every
// side and inset the card back into the middle of it; Ui/KeyboardPanel.qml
// turned the shadow on for its full-screen layer-shell card. Both changes move
// (or can move) the card relative to what the anchor asked for, and neither is
// observable from source review — so this fixture stands each host up
// free-standing over a flat, bright backdrop and lets the test read the card's
// real screen rectangle and the darkening around it straight off the capture.
//
// PANEL_SHADOW_HOST selects the case:
//   none           — nothing open; the backdrop baseline the shadow is measured against
//   keyboardpanel  — Ui/KeyboardPanel.qml, card under a mid-bar anchor
//   panelcard      — Ui/PanelCard.qml, card under a mid-bar anchor
//   panelcard-edge — Ui/PanelCard.qml with the anchor near the right screen edge,
//                    where the grown surface has to be clamped by `spill`
//                    rather than by `margin` or the compositor slides it
//
// Everything the test needs to predict the card rectangle is fixed here rather
// than taken from Style: gap, margin and the card size are set explicitly so a
// theme or a live Hyprland `gaps_out` cannot move the expectation.

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Ui

ShellRoot {
    id: shell

    readonly property string host: {
        var value = Quickshell.env("PANEL_SHADOW_HOST");
        return (typeof value === "string" && value.length > 0) ? value : "none";
    }
    readonly property var captureScreen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    // Bright and strongly hued on purpose. The shadow shader emits premultiplied
    // black, so a shadowed backdrop pixel keeps this colour's channel ratios
    // exactly; a card pixel cannot. That lets the test tell "card" from "shadow"
    // by chromaticity instead of by brightness, which is the only way to find
    // the card's true edge when the themed card fill happens to be a near-grey.
    readonly property color backdropColor: "#e0a040"
    readonly property int barHeight: 40
    readonly property int cardW: 400
    readonly property int cardH: 240
    readonly property int gapPx: 12
    readonly property int marginPx: 12
    readonly property int anchorSize: 32
    readonly property int anchorTop: 4
    readonly property int anchorX: host === "panelcard-edge" ? 1230 : 600
    readonly property bool wantPanel: host === "keyboardpanel"
    readonly property bool wantCard: host === "panelcard" || host === "panelcard-edge"

    property bool opened: false

    // Minimal stand-in for plugins/bar/Bar.qml. `shell` stays null on purpose:
    // that is what makes `frameAttached` false in both hosts, which is the case
    // under test. Keeping position "top" keeps the ordinary top-bar geometry.
    property QtObject fakeBar: QtObject {
        id: fakeBar

        property string position: "top"
        // Null on purpose — this is what makes `frameAttached` false.
        property var shell: null
        property int barSize: 40
        property var activePopout: null
        property color barForeground: "#a9b1d6"
        property var clickTargets: []

        function requestPopout(owner) {
            activePopout = owner;
        }

        function releasePopout(owner) {
            if (activePopout === owner)
                activePopout = null;

        }

        function targetBelongsToWindow(target, window) {
            return true;
        }
    }

    function report() {
        var line = "PANELSHADOW host=" + shell.host + " spill=" + Style.shadow.spill + " backdrop=" + shell.backdropColor + " cardColor=" + Color.panels.background + " barH=" + barWindow.height + " anchorX=" + shell.anchorX;
        if (shell.wantPanel)
            line += " frameAttached=" + panel.frameAttached + " visible=" + panel.visible + " cardX=" + panel.cardOrigin.x + " cardY=" + panel.cardOrigin.y + " cardW=" + panel.contentWidth + " cardH=" + panel.contentHeight;
        else if (shell.wantCard)
            line += " frameAttached=" + card.frameAttached + " visible=" + card.visible + " rectX=" + card.anchor.rect.x + " rectY=" + card.anchor.rect.y + " cardX=" + (card.anchor.rect.x + card.shadowSpill) + " cardY=" + (card.anchor.rect.y + card.shadowSpill) + " cardW=" + card.contentWidth + " cardH=" + card.contentHeight + " surfaceW=" + card.width + " surfaceH=" + card.height;
        console.log(line);
    }

    Timer {
        // Long enough for the open transition (Style.animationDuration) plus a
        // couple of anchoring round-trips to settle.
        interval: 60
        running: true
        onTriggered: shell.opened = true
    }

    Timer {
        interval: 900
        running: true
        onTriggered: shell.report()
    }

    // Opaque flat field the shadow is measured against.
    PanelWindow {
        screen: shell.captureScreen
        color: shell.backdropColor
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "panel-shadow-placement-backdrop"
        WlrLayershell.layer: WlrLayer.Background

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        mask: Region {
        }
    }

    // Stand-in bar. Transparent so the backdrop stays uniform everywhere the
    // shadow can land, but a real surface with a real width/height, because
    // both hosts derive the card's perpendicular offset from `anchorWindow`.
    PanelWindow {
        id: barWindow

        screen: shell.captureScreen
        color: "transparent"
        implicitHeight: shell.barHeight
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "panel-shadow-placement-bar"
        WlrLayershell.layer: WlrLayer.Top

        anchors {
            top: true
            left: true
            right: true
        }

        Item {
            id: anchorSlot

            x: shell.anchorX
            y: shell.anchorTop
            width: shell.anchorSize
            height: shell.anchorSize
        }

        mask: Region {
        }
    }

    KeyboardPanel {
        id: panel

        anchorItem: anchorSlot
        bar: shell.fakeBar
        open: shell.opened && shell.wantPanel
        gap: shell.gapPx
        margin: shell.marginPx
        contentWidth: shell.cardW
        contentHeight: shell.cardH

        Text {
            anchors.centerIn: parent
            text: "keyboard panel"
            color: "#a9b1d6"
        }
    }

    PanelCard {
        id: card

        anchorItem: anchorSlot
        bar: shell.fakeBar
        open: shell.opened && shell.wantCard
        // "hover" keeps HyprlandFocusGrab inactive: this fixture runs on sway.
        triggerMode: "hover"
        margin: shell.marginPx
        contentWidth: shell.cardW
        contentHeight: shell.cardH

        Text {
            anchors.centerIn: parent
            text: "panel card"
            color: "#a9b1d6"
        }
    }
}
