import QtQuick
import "../fx"

Item {
    id: quickBody

    required property var root
    required property var shell

    signal close()

    width: parent ? parent.width : 0
    implicitHeight: content.implicitHeight + 8

    Component.onCompleted: if (quickBody.shell) quickBody.shell.captureState.refreshScreenshots()

    function kbdHandle(event) {
        return screenshotsBody.handleKey(event);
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
                text: quickBody.shell && quickBody.shell.captureState.screenshotFiles.length > 0
                      ? "PAGE " + (quickBody.shell.captureState.screenshotPage + 1)
                        + " / " + quickBody.shell.captureState.screenshotPageCount
                        + "  ·  " + quickBody.shell.captureState.screenshotFiles.length + " TOTAL"
                      : "NO RECENT CAPTURES"
                color: quickBody.root.inkDeep
                font.family: quickBody.root.mono
                font.pixelSize: 10
                font.letterSpacing: 2
            }

            QuickButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                root: quickBody.root
                label: "CAPTURE"
                onClicked: {
                    if (quickBody.shell)
                        quickBody.shell.run("omarchy-capture-screenshot");
                    quickBody.close();
                }
            }
        }

        ScreenshotsBody {
            id: screenshotsBody

            root: quickBody.root
            shell: quickBody.shell
            onClose: quickBody.close()
        }
    }
}
