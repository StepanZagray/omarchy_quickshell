// Wi-Fi band section: the header naming the band, the Automatic switch, and
// the collapsing row of band pills shown while a band is pinned.
import QtQuick
import qs.Commons
import qs.Ui

Column {
    id: bandSelector

    // The network Panel whose band state and cursor this reads and drives.
    required property var panel

    visible: panel.canSelectBand
    width: parent.width
    spacing: Style.space(10)

    // "Automatic" rides on the header line rather than under the pills: it
    // qualifies the whole row, and at header scale it reads as a modifier
    // instead of competing with the band choices for attention.
    Item {
        width: parent.width
        implicitHeight: Math.max(bandHeader.implicitHeight, bandAutoRow.implicitHeight)

        PanelSectionHeader {
            id: bandHeader

            text: panel.bandSectionTitle
            foreground: panel.bar.foreground
            fontFamily: panel.bar.fontFamily
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
        }

        Row {
            id: bandAutoRow

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(6)

            PanelSectionHeader {
                id: bandAutoLabel

                text: "AUTOMATIC"
                foreground: panel.bar.foreground
                fontFamily: panel.bar.fontFamily
                anchors.verticalCenter: parent.verticalCenter
            }

            // Sized off the label rather than the theme's control height so it
            // reads as part of the header, and centred on the label's *glyphs*:
            // PanelSectionHeader carries topPadding to protect Nerd Font
            // overshoot, which pushes its text below its own box centre, so a
            // plain verticalCenter would sit the switch visibly high.
            ToggleSwitch {
                id: bandAutoSwitch

                trackHeight: Math.round(bandAutoLabel.font.pixelSize * 1.2)
                cursorPad: Style.space(3)
                anchors.verticalCenter: bandAutoLabel.verticalCenter
                anchors.verticalCenterOffset: Math.round(bandAutoLabel.topPadding / 2)
                checked: !panel.bandPinned
                busy: panel.bandBusy
                hasCursor: panel.cursorActive && panel.focusSection === "band" && panel.bandAutoFocused
                foreground: panel.bar.foreground
                onToggled: panel.toggleBandAuto()
                onHovered: function(isHovered) {
                    if (!isHovered)
                        return ;

                    panel.cursorActive = true;
                    panel.focusSection = "band";
                    panel.bandAutoFocused = true;
                }

                PanelToolTip {
                    visible: bandAutoSwitch.containsMouse
                    text: panel.bandPinned ? "Let Wi-Fi pick the band" : "Stay on " + panel.bandLabel(panel.bandCurrent)
                    fontFamily: panel.bar.fontFamily
                }

            }

        }

    }

    // Collapsing container. Its height steps and the card eases its own
    // resize around it (KeyboardPanel clips to the animating size), so
    // animating the height here as well would fight that ease. `visible`
    // drops at zero, taking the row out of the Column's spacing.
    Item {
        id: bandPillsClip

        width: parent.width
        clip: true
        visible: height > 0
        height: panel.bandPillsVisible ? bandRow.implicitHeight : 0
        opacity: panel.bandPillsVisible ? 1 : 0

        Row {
            id: bandRow

            readonly property int count: Math.max(1, panel.bandAvailable.length)
            readonly property real cellWidth: (width - spacing * (count - 1)) / count

            width: parent.width
            spacing: Style.space(6)

            // Wrapper takes modelData/index from the Repeater's delegate
            // context, which doesn't bind into nested `component` declarations,
            // and passes them down explicitly -- same shape as the network
            // list delegate.
            Repeater {
                model: panel.bandAvailable

                delegate: Item {
                    required property var modelData
                    required property int index

                    width: bandRow.cellWidth
                    height: bandPill.implicitHeight

                    BandPill {
                        id: bandPill

                        band: modelData
                        slot: index
                        width: parent.width
                    }

                }

            }

        }

        Behavior on opacity {
            NumberAnimation {
                duration: Math.round(Style.animationDuration * 0.47)
                easing.type: Easing.OutCubic
            }

        }

    }

    // One Wi-Fi band pill. `active` (fill) is the band actually in use and
    // `selected` (bold) is the pinned choice; with Automatic on nothing is
    // pinned, so only the live band lights up and the two can no longer read as
    // a contradiction. They land on the same pill once a band is pinned.
    component BandPill: Button {
        id: pill

        required property string band
        required property int slot

        text: bandSelector.panel.bandLabel(band)
        tooltipText: bandSelector.panel.bandTooltip(band)
        fontSize: Style.font.bodySmall
        foreground: bandSelector.panel.bar.foreground
        fontFamily: bandSelector.panel.bar.fontFamily
        horizontalPadding: Style.spacing.controlPaddingX
        verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
        bordered: true
        active: bandSelector.panel.bandCurrent === band
        selected: bandSelector.panel.bandEffective === band
        hasCursor: bandSelector.panel.cursorActive && bandSelector.panel.focusSection === "band" && !bandSelector.panel.bandAutoFocused && bandSelector.panel.bandIndex === slot
        onClicked: bandSelector.panel.setBand(band)
        onHovered: function(isHovered) {
            if (!isHovered)
                return ;

            bandSelector.panel.cursorActive = true;
            bandSelector.panel.focusSection = "band";
            bandSelector.panel.bandIndex = pill.slot;
        }
    }

}
