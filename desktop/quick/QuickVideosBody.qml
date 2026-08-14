import QtQuick
import Quickshell
import "../fx"

Item {
    id: quickBody

    required property var root
    required property var shell

    signal close()

    width: parent ? parent.width : 0
    implicitHeight: content.implicitHeight + 8

    Component.onCompleted: if (quickBody.shell) quickBody.shell.captureState.refreshVideos()

    function kbdHandle(event) {
        return videosBody.handleKey(event);
    }

    Column {
        id: content

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 6
        spacing: 10

        Item {
            width: parent.width
            height: 32

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: quickBody.shell && quickBody.shell.captureState.videoFiles.length > 0
                      ? "PAGE " + (quickBody.shell.captureState.videoPage + 1)
                        + " / " + quickBody.shell.captureState.videoPageCount
                        + "  ·  " + quickBody.shell.captureState.videoFiles.length + " TOTAL"
                      : "NO RECENT VIDEOS"
                color: quickBody.root.inkDeep
                font.family: quickBody.root.mono
                font.pixelSize: 10
                font.letterSpacing: 2
            }

            QuickButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                root: quickBody.root
                label: "OPEN FOLDER"
                onClicked: {
                    if (quickBody.shell) {
                        quickBody.shell.run("xdg-open "
                                            + JSON.stringify(Quickshell.env("HOME")
                                                             + "/Videos"));
                    }
                    quickBody.close();
                }
            }
        }

        VideosBody {
            id: videosBody

            root: quickBody.root
            shell: quickBody.shell
            onClose: quickBody.close()
        }
    }
}
