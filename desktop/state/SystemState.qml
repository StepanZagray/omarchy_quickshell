import QtQuick
import Quickshell.Io

Item {
    id: root

    required property var shell
    required property var telemetry
    readonly property int cpuVal: telemetry.cpuPercent
    readonly property int memVal: telemetry.memoryPercent
    property bool systemVisible: false
    property bool omarchyUpdateAvailable: false
    property string omarchyLatestTag: ""

    function openSystem() {
        if (shell.chromeState.systemAnchorItem)
            shell.chromeState.anchorPopupTo(shell.chromeState.systemAnchorItem);

        root.systemVisible = true;
    }

    function openOmarchyUpdate() {
        shell.run("omarchy-launch-floating-terminal-with-presentation omarchy-update");
    }

    function refreshOmarchyUpdateCheck() {
        omarchyUpdateProbe.running = false;
        omarchyUpdateProbe.running = true;
    }

    Process {
        id: omarchyUpdateProbe

        running: false
        command: ["omarchy-update-available"]
        onExited: (code, status) => {
            if (code === 0) {
                const m = omarchyUpdateOut.text.match(/\(([^)]+)\)/);
                root.omarchyLatestTag = m ? m[1] : "";
                root.omarchyUpdateAvailable = true;
            } else {
                root.omarchyUpdateAvailable = false;
                root.omarchyLatestTag = "";
            }
        }

        stdout: StdioCollector {
            id: omarchyUpdateOut
        }

    }

    Timer {
        interval: 2.16e+07
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refreshOmarchyUpdateCheck()
    }

}
