import QtQuick
import QtQuick.Layouts

// System detail - concise CPU/memory guidance with btop as the deeper view.
Item {
    id: body
    required property var root
    required property var shell
    width: parent ? parent.width : 0

    signal close()

    implicitHeight: col.implicitHeight + 8

    // Only one focusable thing (the BTOP button). Keep the contract so
    // OmniMenu's forwarder doesn't think the body refuses to handle keys.
    property int kbdIndex: 0
    readonly property int _kbdMax: 1

    function kbdHandle(event) {
        const k = event.key;
        if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space || k === Qt.Key_B) {
            body._launch();
            return true;
        }
        return false;
    }
    function _launch() {
        if (body.shell) body.shell.run("omarchy-launch-or-focus-tui btop");
        body.close();
    }
    Column {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 6
        spacing: 10

        Repeater {
            model: [
                { label: "CPU", value: body.shell ? Math.round(body.shell.systemStateModel.cpuVal) : 0 },
                { label: "MEM", value: body.shell ? Math.round(body.shell.systemStateModel.memVal) : 0 }
            ]
            delegate: Item {
                required property var modelData
                width: col.width
                height: 32

                Text {
                    id: lbl
                    anchors.left: parent.left
                    anchors.top: parent.top
                    text: modelData.label
                    color: body.root.inkDeep
                    font.family: body.root.mono
                    font.pixelSize: 10
                    font.letterSpacing: 2
                }
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.topMargin: 22
                    height: 3
                    color: Qt.rgba(body.root.ink.r, body.root.ink.g, body.root.ink.b, 0.14)
                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: parent.width * Math.max(0, Math.min(1, modelData.value / 100))
                        color: body.root.ink
                        Behavior on width { NumberAnimation { duration: body.root.animationDuration; easing.type: Easing.InOutCubic } }
                    }
                }
                Text {
                    id: valLbl
                    anchors.right: parent.right
                    anchors.top: parent.top
                    text: Math.round(modelData.value) + "%"
                    color: body.root.ink
                    font.family: body.root.mono
                    font.pixelSize: 10
                    font.letterSpacing: 1.5
                    font.weight: Font.Medium
                }
            }
        }

        QuickButton {
            root: body.root
            width: parent.width
            glyph: "󰘚"
            label: "OPEN BTOP"
            selected: body.kbdIndex === 0
            onClicked: body._launch()
        }
    }
}
