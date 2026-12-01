import QtQuick
import Quickshell.Bluetooth
import Quickshell.Io

// Non-visual plumbing for the Bluetooth panel: the discovery start/stop timers,
// the pending-action and audio-switch timers, and the IPC target. All state and
// actions stay on `panel` (Panel.qml); this file only schedules and forwards.
// An invisible zero-size Item rather than a Scope: Scope's `data` list has no
// count, which breaks the test fixtures' tree walk (findList) through Panel.data.
Item {
    id: backend

    required property var panel

    visible: false

    // Pending actions expire if BlueZ never confirms them.
    function armPendingTimeout() {
        pendingTimeout.restart();
    }

    function restartAudioSwitch() {
        audioSwitchTimer.restart();
    }

    function stopAudioSwitch() {
        audioSwitchTimer.stop();
    }

    // BlueZ rejects StartDiscovery while the adapter is still powering up, and
    // discovery can also time out on its own. While the panel is open, keep
    // nudging it back on so an enabled adapter is always scanning.
    Timer {
        id: discoveryRetry

        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: panel.opened && panel.adapter !== null && panel.adapter.enabled && !panel.adapter.discovering
        onTriggered: {
            panel.owesDiscoveryStop = true;
            panel.adapter.discovering = true;
        }
    }

    // The way back down. The BlueZ discovery session behind adapter.discovering
    // is held by quickshell's D-Bus connection, so nothing ends it at close:
    // without this timer, one visit to the panel left the radio in inquiry
    // until the next shell restart, starving A2DP audio on the same controller
    // into stutters.
    // A timer bound to the confirmed state rather than a write at close time:
    // quickshell only forwards a discovering write that differs from the last
    // state BlueZ reported, so a stop issued while a just-fired StartDiscovery
    // is still awaiting confirmation would be swallowed and leak the session.
    // Binding to adapter.discovering means a confirmation landing at any point
    // after close re-arms the stop, and a reopen inside the first interval
    // keeps the scan running uninterrupted. Attempts are bounded so a session
    // some other BlueZ client keeps up cannot draw StopDiscovery fire forever.
    Timer {
        id: discoveryStop

        property int attempts: 0

        interval: 1000
        repeat: true
        running: !panel.opened && panel.owesDiscoveryStop && panel.adapter !== null && panel.adapter.discovering === true
        onRunningChanged: {
            if (running) {
                attempts = 0;
            }
        }
        onTriggered: {
            // The scan now serves the open panel, so the debt moves with it — B may
            // have opened before BlueZ confirmed A's start, in which case B's own
            // open-time adoption saw nothing to adopt.
            var sibling = panel.openSibling();
            if (sibling) {
                sibling.owesDiscoveryStop = true;
                panel.owesDiscoveryStop = false;
                return ;
            }
            attempts += 1;
            if (attempts > 3) {
                panel.owesDiscoveryStop = false;
                return ;
            }
            panel.adapter.discovering = false;
        }
    }

    // The debt is settled the moment BlueZ reports discovery down — whether
    // because the stop above landed or the session ended some other way — so a
    // stale claim never touches a scan another client starts later. While the
    // panel is open, discoveryRetry re-incurs it as it restarts the scan.
    Connections {
        function onDiscoveringChanged() {
            if (!panel.adapter.discovering)
                panel.owesDiscoveryStop = false;

        }

        target: panel.adapter
    }

    Timer {
        id: pendingTimeout

        interval: 20000
        repeat: false
        onTriggered: panel.pendingActions = ({
        })
    }

    Timer {
        id: audioSwitchTimer

        interval: 500
        repeat: false
        onTriggered: panel.switchPendingAudioOutput()
    }

    IpcHandler {
        function open() {
            panel.open();
        }

        function close() {
            panel.close();
        }

        function show() {
            panel.open();
        }

        function hide() {
            panel.close();
        }

        function toggle() {
            panel.toggle();
        }

        function toggleBluetooth() {
            panel.toggleBluetooth();
        }

        target: "omarchy.bluetooth"
        // Off in the test fixture, which drives the panel directly and must never
        // register a live shell target.
        enabled: panel.bluetooth === Bluetooth
    }

}
