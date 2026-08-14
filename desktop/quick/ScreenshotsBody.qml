import QtQuick
import "../fx"

Item {
    id: body

    required property var root
    required property var shell
    property bool active: true

    signal close()

    width: parent ? parent.width : 0
    height: implicitHeight
    implicitHeight: content.implicitHeight

    function handleKey(event) {
        const r = body.shell;
        const k = event.key;
        if (k === Qt.Key_Q) {
            body.close();
        } else if (k === Qt.Key_Right || k === Qt.Key_L || k === Qt.Key_Tab) {
            r.captureState.moveScreenshotSelection(1);
        } else if (k === Qt.Key_Left || k === Qt.Key_H || k === Qt.Key_Backtab) {
            r.captureState.moveScreenshotSelection(-1);
        } else if (k === Qt.Key_Down || k === Qt.Key_J) {
            r.captureState.moveScreenshotRow(1);
        } else if (k === Qt.Key_Up || k === Qt.Key_K) {
            r.captureState.moveScreenshotRow(-1);
        } else if (k === Qt.Key_N) {
            r.captureState.pageScreenshots(1);
        } else if (k === Qt.Key_P) {
            r.captureState.pageScreenshots(-1);
        } else if (k === Qt.Key_O || k === Qt.Key_Return
                   || k === Qt.Key_Enter || k === Qt.Key_Space) {
            const entry = r.captureState.selectedScreenshotEntry;
            if (entry) {
                r.run("xdg-open " + JSON.stringify(entry.path));
                body.close();
            }
        } else if (k === Qt.Key_C) {
            const entry = r.captureState.selectedScreenshotEntry;
            if (entry)
                r.captureState.copyScreenshotToClipboard(entry.path);
        } else {
            return false;
        }
        return true;
    }

    Column {
        id: content

        width: parent.width
        spacing: 12

        Text {
            width: parent.width
            height: 248
            visible: body.shell.captureState.screenshotFiles.length === 0
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: "~/Pictures/screenshot-*.png"
            color: body.root.inkDeep
            font.family: body.root.mono
            font.pixelSize: 11
            font.letterSpacing: 2
            opacity: 0.6
        }

        Grid {
            columns: 4
            rowSpacing: 6
            columnSpacing: 6
            width: parent.width
            visible: body.shell.captureState.screenshotFiles.length > 0

            Repeater {
                // Keep all page slots so partial last pages retain the grid shape.
                model: body.shell.captureState.screenshotsPerPage

                delegate: Item {
                    id: shotCell

                    required property int index
                    readonly property var entry: body.shell.captureState.visibleScreenshots[index] || null
                    readonly property bool filled: entry !== null
                    readonly property bool isSelected: filled
                                                       && body.shell.captureState.selectedScreenshot === index
                    readonly property bool justCopied: filled
                                                       && body.shell.captureState.copiedPath === entry.path

                    width: (content.width - 18) / 4
                    height: width * 9 / 16

                    SquircleRect {
                        anchors.fill: parent
                        root: body.root
                        color: Qt.rgba(body.root.ink.r, body.root.ink.g,
                                       body.root.ink.b, shotCell.filled ? 0.04 : 0.02)
                        borderColor: shotCell.isSelected ? body.root.seal : body.root.sep
                        borderWidth: 1
                        antialiasing: true
                        clipContents: true

                        Image {
                            anchors.fill: parent
                            anchors.margins: 1
                            visible: shotCell.filled
                            source: (shotCell.filled && body.active)
                                    ? "file://" + shotCell.entry.path : ""
                            sourceSize.width: 256
                            sourceSize.height: 144
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            opacity: shotMouse.containsMouse || shotCell.isSelected ? 1.0 : 0.85

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: body.root.animationDuration
                                    easing.type: Easing.InOutCubic
                                }
                            }
                        }
                    }

                    SquircleRect {
                        anchors.fill: parent
                        anchors.margins: 1
                        root: body.root
                        color: "transparent"
                        borderColor: body.root.seal
                        borderWidth: shotMouse.containsMouse && !shotCell.isSelected ? 1 : 0
                        visible: shotCell.filled
                        antialiasing: true

                        Behavior on borderWidth {
                            NumberAnimation {
                                duration: body.root.animationDuration
                                easing.type: Easing.InOutCubic
                            }
                        }
                    }

                    SquircleRect {
                        id: copyFlash

                        anchors.fill: parent
                        anchors.margins: 1
                        root: body.root
                        color: Qt.rgba(body.root.seal.r, body.root.seal.g,
                                       body.root.seal.b, 0.28)
                        borderColor: body.root.seal
                        borderWidth: 2
                        visible: opacity > 0.01
                        opacity: shotCell.justCopied ? 1 : 0
                        antialiasing: true

                        Behavior on opacity {
                            NumberAnimation {
                                duration: shotCell.justCopied
                                          ? body.root.animationDuration / 2
                                          : body.root.animationDuration * 3
                                easing.type: Easing.InOutCubic
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "COPIED"
                            color: body.root.seal.hsvValue < 0.5
                                   ? body.root.ink : body.root.paper
                            font.family: body.root.mono
                            font.pixelSize: 11
                            font.letterSpacing: 3
                            font.weight: Font.Medium
                        }
                    }

                    MouseArea {
                        id: shotMouse

                        anchors.fill: parent
                        hoverEnabled: shotCell.filled
                        enabled: shotCell.filled
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onEntered: body.shell.captureState.selectedScreenshot = shotCell.index
                        onClicked: event => {
                            body.shell.captureState.selectedScreenshot = shotCell.index;
                            if (event.button === Qt.RightButton) {
                                body.shell.captureState.copyScreenshotToClipboard(shotCell.entry.path);
                            } else {
                                body.shell.run("xdg-open " + JSON.stringify(shotCell.entry.path));
                                body.close();
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: body.root.sep
            visible: body.shell.captureState.selectedScreenshotEntry !== null
        }

        Item {
            width: parent.width
            height: 22
            visible: body.shell.captureState.selectedScreenshotEntry !== null

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: body.shell.captureState.selectedScreenshotEntry
                      ? body.shell.captureState.selectedScreenshotEntry.label : ""
                color: body.root.ink
                font.family: body.root.mono
                font.pixelSize: 11
                font.letterSpacing: 2
            }

            Text {
                readonly property bool copied: body.shell.captureState.copiedPath !== ""

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: copied ? "COPIED TO CLIPBOARD" : "RIGHT-CLICK TO COPY"
                color: copied ? body.root.seal : body.root.inkDeep
                font.family: body.root.mono
                font.pixelSize: 11
                font.letterSpacing: 2
                opacity: copied ? 1.0 : 0.7

                Behavior on color {
                    ColorAnimation {
                        duration: body.root.animationDuration
                        easing.type: Easing.InOutCubic
                    }
                }
                Behavior on opacity {
                    NumberAnimation {
                        duration: body.root.animationDuration
                        easing.type: Easing.InOutCubic
                    }
                }
            }
        }
    }
}
