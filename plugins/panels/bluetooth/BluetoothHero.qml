import QtQuick
import qs.Commons
import qs.Ui

// Hero row of the Bluetooth panel: adapter icon, title and rotating status
// line, and the power switch that is the "header" cursor target. Owns the
// PhraseSwap behind the status text; Panel.qml reads it through `phrase`.
Item {
    id: hero

    required property var panel
    readonly property string phrase: heroPhrases.current

    // ---------- Hero: Bluetooth icon · status ----------
    width: parent.width
    implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, powerSwitch.implicitHeight)

    PhraseSwap {
        id: heroPhrases

        target: heroStatus
        active: panel.rotatingPhrases
        running: panel.opened
        phrases: ["Untangling wires", "Streaming vikings", "Pairing mysteries", "Herding headsets", "Taming radios", "Summoning speakers", "Wrangling codecs", "Polishing packets"]
    }

    // Status only — the switch owns toggling, mouse and keyboard alike.
    Text {
        id: heroIcon

        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: panel.icon
        color: panel.bar.foreground
        font.family: panel.bar.fontFamily
        font.pixelSize: Style.font.display
        opacity: panel.adapter && panel.adapter.enabled ? 1 : 0.5
    }

    // Compact on/off switch on the trailing edge of the hero, and the
    // header's only cursor target.
    ToggleSwitch {
        id: powerSwitch

        visible: !!panel.adapter
        checked: !!panel.adapter && panel.adapter.enabled
        hasCursor: panel.headerHasCursor
        foreground: panel.bar.foreground
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        onHovered: function(on) {
            if (on)
                panel.setHeaderCursor();

        }
        onToggled: panel.toggleBluetooth()

        PanelToolTip {
            visible: powerSwitch.containsMouse
            text: panel.toggleHint
            fontFamily: panel.bar.fontFamily
        }

    }

    Column {
        id: heroLabels

        anchors.left: heroIcon.right
        anchors.leftMargin: Style.space(16)
        anchors.right: parent.right
        anchors.rightMargin: powerSwitch.visible ? powerSwitch.width + Style.space(12) : 0
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(2)

        Text {
            text: "Bluetooth"
            color: panel.bar.foreground
            font.family: panel.bar.fontFamily
            font.pixelSize: Style.font.title
            font.bold: true
            elide: Text.ElideRight
            width: parent.width
        }

        Text {
            id: heroStatus

            text: panel.heroStatusText.toUpperCase()
            color: Style.tertiaryText(panel.bar.foreground)
            font.family: panel.bar.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
            font.letterSpacing: Style.sectionHeaderSpacing
            elide: Text.ElideRight
            width: parent.width
        }

    }

}
