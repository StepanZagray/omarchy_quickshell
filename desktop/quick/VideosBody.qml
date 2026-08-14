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
            r.captureState.moveVideoSelection(1);
        } else if (k === Qt.Key_Left || k === Qt.Key_H || k === Qt.Key_Backtab) {
            r.captureState.moveVideoSelection(-1);
        } else if (k === Qt.Key_Down || k === Qt.Key_J) {
            r.captureState.moveVideoRow(1);
        } else if (k === Qt.Key_Up || k === Qt.Key_K) {
            r.captureState.moveVideoRow(-1);
        } else if (k === Qt.Key_N) {
            r.captureState.pageVideos(1);
        } else if (k === Qt.Key_P) {
            r.captureState.pageVideos(-1);
        } else if (k === Qt.Key_O || k === Qt.Key_Return
                   || k === Qt.Key_Enter || k === Qt.Key_Space) {
            const entry = r.captureState.selectedVideoEntry;
            if (entry) {
                r.run("xdg-open " + JSON.stringify(entry.path));
                body.close();
            }
        } else if (k === Qt.Key_C) {
            const entry = r.captureState.selectedVideoEntry;
            if (entry) {
                if (event.modifiers & Qt.ShiftModifier)
                    r.captureState.copyVideoBytes(entry.path);
                else
                    r.captureState.copyVideoUri(entry.path);
            }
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
            visible: body.shell.captureState.videoFiles.length === 0
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: "~/Videos/*.mp4 · mkv · webm · mov · avi · m4v"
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
            visible: body.shell.captureState.videoFiles.length > 0

            Repeater {
                model: body.shell.captureState.videosPerPage

                delegate: Item {
                    id: videoCell

                    required property int index
                    readonly property var entry: body.shell.captureState.visibleVideos[index] || null
                    readonly property bool filled: entry !== null
                    readonly property bool isSelected: filled
                                                       && body.shell.captureState.selectedVideo === index
                    readonly property bool justCopied: filled
                                                       && body.shell.captureState.copiedVideo === entry.path

                    width: (content.width - 18) / 4
                    height: width * 9 / 16

                    SquircleRect {
                        anchors.fill: parent
                        root: body.root
                        color: Qt.rgba(body.root.ink.r, body.root.ink.g,
                                       body.root.ink.b, videoCell.filled ? 0.04 : 0.02)
                        borderColor: videoCell.isSelected ? body.root.seal : body.root.sep
                        borderWidth: 1
                        antialiasing: true
                        clipContents: true

                        Image {
                            id: videoThumb

                            anchors.fill: parent
                            anchors.margins: 1
                            visible: videoCell.filled && status === Image.Ready
                            source: (videoCell.filled && body.active && videoCell.entry.thumb)
                                    ? "file://" + videoCell.entry.thumb : ""
                            sourceSize.width: 320
                            sourceSize.height: 180
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            // Thumbnails are overwritten in place when videos change.
                            cache: false
                            opacity: videoMouse.containsMouse || videoCell.isSelected ? 1.0 : 0.85

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: body.root.animationDuration
                                    easing.type: Easing.InOutCubic
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: videoCell.filled && videoThumb.status !== Image.Ready
                            text: String.fromCodePoint(0xf040a)
                            color: body.root.inkDeep
                            font.family: body.root.mono
                            font.pixelSize: 28
                            opacity: 0.55
                        }
                    }

                    SquircleRect {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 4
                        width: durationLabel.implicitWidth + 8
                        height: durationLabel.implicitHeight + 4
                        color: Qt.rgba(body.root.paper.r, body.root.paper.g,
                                       body.root.paper.b, 0.72)
                        visible: videoCell.filled && durationLabel.text.length > 0
                        root: body.root

                        Text {
                            id: durationLabel

                            anchors.centerIn: parent
                            text: videoCell.filled
                                  ? body.shell.captureState.formatVideoDuration(videoCell.entry.duration) : ""
                            color: body.root.ink
                            font.family: body.root.mono
                            font.pixelSize: 9
                            font.letterSpacing: 1
                            font.weight: Font.Medium
                        }
                    }

                    SquircleRect {
                        anchors.fill: parent
                        anchors.margins: 1
                        root: body.root
                        color: "transparent"
                        borderColor: body.root.seal
                        borderWidth: videoMouse.containsMouse && !videoCell.isSelected ? 1 : 0
                        visible: videoCell.filled
                        antialiasing: true

                        Behavior on borderWidth {
                            NumberAnimation {
                                duration: body.root.animationDuration
                                easing.type: Easing.InOutCubic
                            }
                        }
                    }

                    SquircleRect {
                        anchors.fill: parent
                        anchors.margins: 1
                        root: body.root
                        color: Qt.rgba(body.root.seal.r, body.root.seal.g,
                                       body.root.seal.b, 0.28)
                        borderColor: body.root.seal
                        borderWidth: 2
                        visible: opacity > 0.01
                        opacity: videoCell.justCopied ? 1 : 0
                        antialiasing: true

                        Behavior on opacity {
                            NumberAnimation {
                                duration: videoCell.justCopied
                                          ? body.root.animationDuration / 2
                                          : body.root.animationDuration * 3
                                easing.type: Easing.InOutCubic
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: body.shell.captureState.copiedVideoMode === "bytes"
                                  ? "BYTES COPIED" : "FILE COPIED"
                            color: body.root.seal.hsvValue < 0.5
                                   ? body.root.ink : body.root.paper
                            font.family: body.root.mono
                            font.pixelSize: 11
                            font.letterSpacing: 3
                            font.weight: Font.Medium
                        }
                    }

                    MouseArea {
                        id: videoMouse

                        anchors.fill: parent
                        hoverEnabled: videoCell.filled
                        enabled: videoCell.filled
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                        property point pressPosition: Qt.point(0, 0)
                        property bool dragInitiated: false

                        onEntered: body.shell.captureState.selectedVideo = videoCell.index
                        onPressed: event => {
                            pressPosition = Qt.point(event.x, event.y);
                            dragInitiated = false;
                        }
                        onPositionChanged: event => {
                            if (!pressed || dragInitiated || !videoCell.filled)
                                return;
                            if (!(event.buttons & Qt.LeftButton))
                                return;
                            const dx = event.x - pressPosition.x;
                            const dy = event.y - pressPosition.y;
                            if (dx * dx + dy * dy < 81)
                                return;
                            dragInitiated = true;
                            body.shell.captureState.selectedVideo = videoCell.index;
                            body.shell.run("dragon-drop -x -T -i -s 128 "
                                           + JSON.stringify(videoCell.entry.path));
                            body.close();
                        }
                        onClicked: event => {
                            if (dragInitiated)
                                return;
                            body.shell.captureState.selectedVideo = videoCell.index;
                            if (event.button === Qt.RightButton) {
                                body.shell.captureState.copyVideoUri(videoCell.entry.path);
                            } else if (event.button === Qt.MiddleButton) {
                                body.shell.captureState.copyVideoBytes(videoCell.entry.path);
                            } else {
                                body.shell.run("xdg-open " + JSON.stringify(videoCell.entry.path));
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
            visible: body.shell.captureState.selectedVideoEntry !== null
        }

        Item {
            width: parent.width
            height: 22
            visible: body.shell.captureState.selectedVideoEntry !== null

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width * 0.55
                elide: Text.ElideMiddle
                text: body.shell.captureState.selectedVideoEntry
                      ? body.shell.captureState.selectedVideoEntry.label : ""
                color: body.root.ink
                font.family: body.root.mono
                font.pixelSize: 11
                font.letterSpacing: 2
            }

            Text {
                readonly property bool copied: body.shell.captureState.copiedVideo !== ""

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: {
                    if (copied) {
                        return body.shell.captureState.copiedVideoMode === "bytes"
                            ? "VIDEO BYTES ON CLIPBOARD"
                            : "FILE ON CLIPBOARD";
                    }
                    if (!body.shell.captureState.selectedVideoEntry)
                        return "";
                    const entry = body.shell.captureState.selectedVideoEntry;
                    const bits = [];
                    const duration = body.shell.captureState.formatVideoDuration(entry.duration);
                    if (duration)
                        bits.push(duration);
                    const size = body.shell.captureState.formatVideoSize(entry.size);
                    if (size)
                        bits.push(size);
                    const modified = body.shell.captureState.formatVideoMtime(entry.mtime);
                    if (modified)
                        bits.push(modified);
                    return bits.join("  ·  ");
                }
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
