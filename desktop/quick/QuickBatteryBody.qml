import QtQuick
import QtQuick.Layouts
import "../fx"

// Battery detail — capacity bar + state line + native power-profile selector.
// Keyboard: arrows / Tab cycle the
// available profiles, Enter sets the focused one.
Item {
    id: body
    required property var root
    required property var shell
    width: parent ? parent.width : 0

    signal close()

    implicitHeight: col.implicitHeight + 8

    readonly property bool hasProfile: body.shell && body.shell.powerState.powerProfile.length > 0
                                       && body.shell.powerState.powerProfiles.length > 0
    property int kbdIndex: 0
    readonly property int _kbdMax: hasProfile ? body.shell.powerState.powerProfiles.length : 0

    function _profileGlyph(p) {
        if (p === "performance") return "󱐌";
        if (p === "power-saver") return "󰌪";
        return "󰊚";
    }

    function kbdHandle(event) {
        if (!body.hasProfile) return false;
        const k = event.key;
        const n = body.shell.powerState.powerProfiles.length;
        if (k === Qt.Key_Left || k === Qt.Key_Up) {
            body.kbdIndex = (body.kbdIndex - 1 + n) % n;
            return true;
        }
        if (k === Qt.Key_Right || k === Qt.Key_Down || k === Qt.Key_Tab) {
            body.kbdIndex = (body.kbdIndex + 1) % n;
            return true;
        }
        if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) {
            const name = body.shell.powerState.powerProfiles[body.kbdIndex];
            if (name) body.shell.powerState.setPowerProfile(name);
            return true;
        }
        return false;
    }

    Column {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 6
        spacing: 12

        Item {
            width: parent.width
            height: 28
            SquircleRect {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 10
                root: body.root
                radius: 5
                color: Qt.rgba(body.root.ink.r, body.root.ink.g, body.root.ink.b, 0.10)
                SquircleRect {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width * Math.max(0, Math.min(1,
                        (body.shell ? body.shell.powerState.batVal : 0) / 100))
                    root: body.root
                    radius: 5
                    color: body.shell && body.shell.powerState.batVal <= 10
                           ? body.root.seal
                           : (body.shell && body.shell.powerState.batVal <= 20
                              ? body.root.indigo
                              : body.root.ink)
                    Behavior on width { NumberAnimation { duration: body.root.animationDuration; easing.type: Easing.InOutCubic } }
                    Behavior on color { ColorAnimation  { duration: body.root.animationDuration; easing.type: Easing.InOutCubic } }
                }
            }
        }

        Text {
            width: parent.width
            text: body.shell
                  ? body.shell.powerState.batVal + "%"
                    + "  ·  " + body.shell.powerState.batState.toUpperCase()
                    + (body.shell.powerState.batPower >= 0.05
                        ? "  ·  " + body.shell.powerState.batPower.toFixed(1) + "W"
                        : "")
                  : "—"
            color: body.root.inkDeep
            font.family: body.root.mono
            font.pixelSize: 10
            font.letterSpacing: 2
        }

        Item {
            visible: body.hasProfile
            width: parent.width
            height: visible ? profileCol.implicitHeight : 0

            Column {
                id: profileCol
                width: parent.width
                spacing: 6

                Text {
                    text: "POWER PROFILE"
                    color: body.root.inkDeep
                    font.family: body.root.mono
                    font.pixelSize: 10
                    font.letterSpacing: 2
                }
                Flow {
                    width: parent.width
                    spacing: 8
                    Repeater {
                        model: body.shell ? body.shell.powerState.powerProfiles : []
                        delegate: QuickButton {
                            required property string modelData
                            required property int index
                            root: body.root
                            glyph: body._profileGlyph(modelData)
                            label: modelData.toUpperCase()
                            // Highlight either the currently active profile
                            // (theme = seal) OR the keyboard focus (also
                            // seal). When both match it's still seal.
                            selected: (body.shell && body.shell.powerState.powerProfile === modelData)
                                      || body.kbdIndex === index
                            onClicked: if (body.shell) body.shell.powerState.setPowerProfile(modelData)
                        }
                    }
                }
            }
        }
    }
}
