import QtQuick
import "../quick"

CardWindow {
    id: systemPopup
    required property var root

    theme: root
    revealed: root.systemStateModel.systemVisible
    cardWidth: 320
    layerNamespace: "omarchy-system"

    function openBtop() {
        systemPopup.root.run("omarchy-launch-or-focus-tui btop");
        systemPopup.root.systemStateModel.systemVisible = false;
    }

    onDismiss: systemPopup.root.systemStateModel.systemVisible = false
    onKeyPressed: function(event) {
        if (event.key === Qt.Key_Q) {
            systemPopup.root.systemStateModel.systemVisible = false;
            event.accepted = true;
        } else if (event.key === Qt.Key_B) {
            systemPopup.openBtop();
            event.accepted = true;
        }
    }

    Column {
        width: parent.width
        spacing: 10
        transform: Translate {
            y: (1 - systemPopup.contentReveal) * -systemPopup.contentTravel
        }

        PopupHeader {
            root: systemPopup.root
            title: "SYSTEM"
            subtitle: "CPU " + Math.round(systemPopup.root.systemStateModel.cpuVal) + "% - MEM " + Math.round(systemPopup.root.systemStateModel.memVal) + "%"
        }

        Repeater {
            model: [
                { label: "CPU", value: Math.round(systemPopup.root.systemStateModel.cpuVal) },
                { label: "MEM", value: Math.round(systemPopup.root.systemStateModel.memVal) }
            ]

            delegate: Item {
                required property var modelData
                width: parent.width
                height: 32

                Text {
                    id: lineLabel
                    anchors.left: parent.left
                    anchors.top: parent.top
                    text: modelData.label
                    color: systemPopup.root.inkDeep
                    font.family: systemPopup.root.mono
                    font.pixelSize: 10
                    font.letterSpacing: 2
                }

                Text {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    text: modelData.value + "%"
                    color: systemPopup.root.ink
                    font.family: systemPopup.root.mono
                    font.pixelSize: 11
                    font.letterSpacing: 1
                    font.weight: Font.Medium
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.topMargin: 22
                    height: 3
                    color: Qt.rgba(systemPopup.root.ink.r, systemPopup.root.ink.g, systemPopup.root.ink.b, 0.14)

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: parent.width * Math.max(0, Math.min(1, modelData.value / 100))
                        color: systemPopup.root.ink
                        Behavior on width { NumberAnimation { duration: systemPopup.animationDuration; easing.type: systemPopup.animationEasing } }
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: systemPopup.root.sep }

        QuickButton {
            root: systemPopup.root
            width: parent.width
            glyph: "󰘚"
            label: "OPEN BTOP"
            onClicked: systemPopup.openBtop()
        }

        PopupFooter {
            root: systemPopup.root
            text: "B OPEN BTOP - ESC"
        }

    }
}
