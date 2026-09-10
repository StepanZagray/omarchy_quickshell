import QtQuick
import "../popups"  // DisplaySlider
import qs.Ui
import qs.Commons

// Display detail — sliders + preset chips + monitor info + actions.
// Reuses the navbar's existing displayRow state so the embedded panel
// and the standalone popup track the same selection. Keyboard: up/down
// (or Tab) moves through rows 0..6, left/right adjusts the slider /
// cycles presets, Enter fires actions on the lower rows.
Item {
    id: body
    required property var root
    required property var shell
    property bool showSummary: true
    property bool closeAfterBlank: true
    width: parent ? parent.width : 0

    signal close()

    implicitHeight: col.implicitHeight + 8

    function kbdHandle(event) {
        if (!body.shell) return false;
        const r = body.shell;
        const k = event.key;
        if (k === Qt.Key_Up || k === Qt.Key_K) {
            r.displayState.displayRow = Math.max(0, r.displayState.displayRow - 1);
            return true;
        }
        if (k === Qt.Key_Down || k === Qt.Key_J || k === Qt.Key_Tab) {
            r.displayState.displayRow = Math.min(6, r.displayState.displayRow + 1);
            return true;
        }
        if (k === Qt.Key_Left || k === Qt.Key_H) {
            if      (r.displayState.displayRow === 0) r.displayState.setWarmth(r.displayState.warmthK - 250);
            else if (r.displayState.displayRow === 1) r.displayState.setBrightness(r.displayState.brightnessPct - 5);
            else if (r.displayState.displayRow === 2) r.displayState.setGamma(r.displayState.gammaPct - 5);
            else if (r.displayState.displayRow === 3) {
                const n = r.displayState.displayPresets.length;
                r.displayState.selectedPreset = (r.displayState.selectedPreset - 1 + n) % n;
            }
            return true;
        }
        if (k === Qt.Key_Right || k === Qt.Key_L) {
            if      (r.displayState.displayRow === 0) r.displayState.setWarmth(r.displayState.warmthK + 250);
            else if (r.displayState.displayRow === 1) r.displayState.setBrightness(r.displayState.brightnessPct + 5);
            else if (r.displayState.displayRow === 2) r.displayState.setGamma(r.displayState.gammaPct + 5);
            else if (r.displayState.displayRow === 3) {
                r.displayState.selectedPreset = (r.displayState.selectedPreset + 1) % r.displayState.displayPresets.length;
            }
            return true;
        }
        if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) {
            if (r.displayState.displayRow === 3) {
                r.displayState.applyPreset(r.displayState.displayPresets[r.displayState.selectedPreset]);
            } else if (r.displayState.displayRow === 4) {
                r.run("omarchy-launch-editor ~/.config/hypr/monitors.lua");
                body.close();
            } else if (r.displayState.displayRow === 5) {
                r.displayState.blankScreen();
                if (body.closeAfterBlank) body.close();
            } else if (r.displayState.displayRow === 6) {
                r.displayState.resetDisplay();
            }
            return true;
        }
        if (k >= Qt.Key_1 && k <= Qt.Key_4) {
            const idx = k - Qt.Key_1;
            if (idx < r.displayState.displayPresets.length) {
                r.displayState.selectedPreset = idx;
                r.displayState.applyPreset(r.displayState.displayPresets[idx]);
            }
            return true;
        }
        if (k === Qt.Key_R) {
            r.displayState.resetDisplay();
            return true;
        }
        if (k === Qt.Key_B) {
            r.displayState.blankScreen();
            if (body.closeAfterBlank) body.close();
            return true;
        }
        if (k === Qt.Key_E) {
            r.run("omarchy-launch-editor ~/.config/hypr/monitors.lua");
            body.close();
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
        spacing: 10

        Text {
            visible: body.showSummary
            text: body.shell
                  ? Math.round(body.shell.displayState.warmthK) + "K  ·  BR " + body.shell.displayState.brightnessPct
                    + "  ·  γ " + Math.round(body.shell.displayState.gammaPct)
                    + "  ·  " + body.shell.displayState.monitorRate.toFixed(0) + "HZ"
                  : ""
            color: body.root.inkDeep
            font.family: body.root.mono
            font.pixelSize: 10
            font.letterSpacing: 2
        }

        Column {
            id: sliderRowsColumn

            readonly property real sliderRowHeight: Style.space(12) + Style.space(4)
                + Style.space(12) + Style.space(4) + Style.space(14)
            width: parent.width
            spacing: Style.space(10)
            height: sliderRows.count * sliderRowHeight
                + Math.max(0, sliderRows.count - 1) * spacing

            Repeater {
                id: sliderRows

                model: [
                    { label: "WARMTH",     valKey: "warmthK",       lo: 1000, hi: 6500, unit: "K", row: 0 },
                    { label: "BRIGHTNESS", valKey: "brightnessPct", lo: 1,    hi: 100,  unit: "%", row: 1 },
                    { label: "GAMMA",      valKey: "gammaPct",      lo: 50,   hi: 150,  unit: "",  row: 2 }
                ]
                delegate: SliderRow {
                    required property var modelData

                    id: displaySliderRow

                    width: sliderRowsColumn.width
                    contentPosition: "above"
                    contentSpacing: Style.space(4)
                    foreground: body.root.ink
                    accent: body.root.seal
                    fill: Qt.rgba(body.root.ink.r, body.root.ink.g, body.root.ink.b, 0.06)
                    height: sliderRowsColumn.sliderRowHeight
                    hasCursor: body.shell && body.shell.displayState.displayRow === modelData.row
                    onHoveredChanged: {
                        if (hovered && body.shell)
                            body.shell.displayState.displayRow = modelData.row
                    }

                    content: Item {
                        width: parent.width
                        implicitHeight: Style.space(12)

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            color: displaySliderRow.hasCursor ? body.root.seal : body.root.inkDeep
                            font.family: body.root.mono
                            font.pixelSize: 10
                            font.letterSpacing: 2
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: Math.round(body.shell ? body.shell.displayState[modelData.valKey] : 0) + modelData.unit
                            color: displaySliderRow.hasCursor ? body.root.ink : body.root.inkDeep
                            font.family: body.root.mono
                            font.pixelSize: 10
                            font.letterSpacing: 2
                            font.weight: Font.Medium
                        }
                    }

                    slider: DisplaySlider {
                        anchors.fill: parent
                        root: body.root
                        value: body.shell ? body.shell.displayState[modelData.valKey] : 0
                        minV: modelData.lo
                        maxV: modelData.hi
                        selected: displaySliderRow.hasCursor
                        onCommit: function(v) {
                            if (!body.shell) return;
                            if      (modelData.row === 0) body.shell.displayState.setWarmth(v);
                            else if (modelData.row === 1) body.shell.displayState.setBrightness(v);
                            else                          body.shell.displayState.setGamma(v);
                        }
                        onFocusRequested: if (body.shell) body.shell.displayState.displayRow = modelData.row
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: body.root.sep }

        Item {
            width: parent.width
            height: 52
            Text {
                anchors.left: parent.left
                anchors.top: parent.top
                text: "PRESETS"
                color: body.shell && body.shell.displayState.displayRow === 3 ? body.root.seal : body.root.inkDeep
                font.family: body.root.mono
                font.pixelSize: 10
                font.letterSpacing: 2
                Behavior on color { ColorAnimation { duration: body.root.animationDuration; easing.type: Easing.InOutCubic } }
            }
            Row {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                spacing: 8
                Repeater {
                    model: body.shell ? body.shell.displayState.displayPresets : []
                    delegate: QuickButton {
                        required property var modelData
                        required property int index
                        root: body.root
                        label: modelData.label
                        padH: 12
                        selected: body.shell && body.shell.displayState.selectedPreset === index
                        onClicked: {
                            if (!body.shell) return;
                            body.shell.displayState.selectedPreset = index;
                            body.shell.displayState.displayRow = 3;
                            body.shell.displayState.applyPreset(modelData);
                        }
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: body.root.sep }

        Text {
            width: parent.width
            elide: Text.ElideRight
            text: body.shell
                  ? "MONITOR · " + body.shell.displayState.monitorName + " · " + body.shell.displayState.monitorRes
                    + " · ×" + body.shell.displayState.monitorScale.toFixed(2)
                  : ""
            color: body.root.inkDeep
            font.family: body.root.mono
            font.pixelSize: 10
            font.letterSpacing: 2
        }

        Item {
            width: parent.width
            height: 32
            QuickButton {
                root: body.root
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                label: "EDIT MONITORS"
                padH: 12
                selected: body.shell && body.shell.displayState.displayRow === 4
                onClicked: {
                    if (!body.shell) return;
                    body.shell.displayState.displayRow = 4;
                    body.shell.run("omarchy-launch-editor ~/.config/hypr/monitors.lua");
                    body.close();
                }
            }
            QuickButton {
                root: body.root
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                glyph: body.shell ? body.shell.icoPower : ""
                label: "BLANK"
                padH: 12
                selected: body.shell && body.shell.displayState.displayRow === 5
                onClicked: {
                    if (!body.shell) return;
                    body.shell.displayState.displayRow = 5;
                    body.shell.displayState.blankScreen();
                    body.close();
                }
            }
            QuickButton {
                root: body.root
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                label: "RESET"
                padH: 12
                selected: body.shell && body.shell.displayState.displayRow === 6
                onClicked: {
                    if (!body.shell) return;
                    body.shell.displayState.displayRow = 6;
                    body.shell.displayState.resetDisplay();
                }
            }
        }
    }
}
