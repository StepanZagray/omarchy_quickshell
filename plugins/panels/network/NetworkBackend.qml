// Non-visual plumbing for the network panel: the shell commands it runs
// (status, portal probe, DNS, band, 802.1X connect), the polls and timeouts
// that drive them, the IPC target and the NetworkManager failure hook. Owns
// no panel state -- results are handed back through `panel`, and Panel.qml
// starts and stops things only through the methods below.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking

Item {
    id: backend

    // The network Panel this plumbing serves.
    required property var panel
    readonly property bool portalProbeRunning: portalProc.running
    readonly property bool actionRunning: actionProc.running

    function fetchDetails() {
        if (!detailsProc.running)
            detailsProc.running = true;

    }

    function fetchDns() {
        if (dnsProc.running)
            return ;

        dnsProc.command = ["bash", "-c", panel.dnsCommand("")];
        dnsProc.running = true;
    }

    function fetchBand() {
        if (bandProc.running)
            return ;

        bandProc.command = ["omarchy-network-band"];
        bandProc.running = true;
    }

    function startPortalProbe() {
        portalProc.running = true;
    }

    function restartPortalSettle() {
        portalSettle.restart();
    }

    // The deferred re-enable that makes an open's PHY scan happen past the
    // first frame (see Panel.refresh).
    function startScan() {
        scanRestart.start();
    }

    function cancelScan() {
        scanRestart.stop();
        scanDone.stop();
    }

    // DNS and band changes. Callers check actionRunning first.
    function runAction(command) {
        actionProc.command = command;
        actionProc.running = true;
    }

    function runEnterpriseConnect(command, secret) {
        enterpriseConnect.secret = secret;
        enterpriseConnect.command = command;
        enterpriseConnect.running = true;
    }

    function restartActionTimeout() {
        actionTimeout.restart();
    }

    function stopActionTimeout() {
        actionTimeout.stop();
    }

    function restartDiscardTimeout() {
        discardTimeout.restart();
    }

    Connections {
        function onConnectionFailed(reason) {
            var network = panel.networkForSsid(panel.actionSsid);
            if (!network)
                return ;

            var ssid = network.name;
            var reprompt = panel.actionKind === "connect" && panel.shouldRepromptPassphrase(reason, panel.isProtected(network.security));
            // Prompt first: the action still holds the row's place, so the
            // prompt inherits it rather than taking the rewritten one.
            if (reprompt)
                panel.openPasswordPrompt(ssid);

            panel.failNetworkAction(network, reason);
        }

        // Action ownership outlives row virtualization and scan reordering.
        target: panel.actionKind !== "" ? panel.networkForSsid(panel.actionSsid) : null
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

        function toggleNetwork() {
            panel.toggleNetwork();
        }

        // Compat routes for configs that summon the centered cards through the
        // network target; both cards are their own plugins now.
        function showQr() {
            panel.summonWifiQr(true);
        }

        function speedTest() {
            panel.summonSpeedTest();
        }

        target: "omarchy.network"
        enabled: panel.networking === Networking
    }

    // Creates and activates the 802.1X profile (see Model.enterpriseConnectScript).
    // The password goes over stdin, never argv.
    Process {
        id: enterpriseConnect

        property string secret: ""

        stdinEnabled: true
        onStarted: {
            write(secret + "\n");
            secret = "";
        }
    }

    // Pulls everything we want about the active route's interface in one shot.
    Process {
        id: detailsProc

        command: ["omarchy-network-status", "--verbose"]

        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: panel.updateDetails(text)
        }

    }

    // Asks the network itself, rather than waiting for NetworkManager to get
    // around to asking. Prints `state` and, for a portal, the `url` it was
    // redirected to.
    Process {
        id: portalProc

        command: ["omarchy-network-portal"]

        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: panel.updatePortal(text)
        }

    }

    Timer {
        id: portalPoll

        // Fast while the panel is open, because that is when someone is waiting
        // on the answer. Slow but never stopped while a problem stands, so the
        // bar badge clears itself after a sign-in lands in the browser instead
        // of surviving until the panel is opened again.
        interval: panel.opened ? 15000 : 60000
        repeat: true
        running: panel.pollDetails && panel.linkUp && (panel.opened || panel.signInUrgent || panel.internetSourcesDisagree)
        onTriggered: panel.probePortal()
    }

    Timer {
        id: portalSettle

        // Long enough for a lease and a DNS server to exist. A probe fired into
        // that gap would publish "no internet" about a connection that is merely
        // young.
        interval: 2500
        repeat: false
        onTriggered: panel.probePortal()
    }

    Timer {
        id: portalRecheck

        interval: 5000
        repeat: true
        running: panel.signInChecks > 0 && panel.pollDetails && panel.linkUp
        onTriggered: {
            // A tick that found a probe already in flight has spent nothing.
            if (!panel.probePortal())
                return ;

            panel.signInChecks--;
            if (panel.signInChecks === 0)
                panel.signInLaunched = false;

        }
    }

    Timer {
        id: portalWatchdog

        // Two check hosts at six seconds each, plus slack. A probe outliving
        // that is wedged, and a Process left `running` would retire this
        // instance's probing for good.
        interval: 20000
        repeat: false
        running: portalProc.running
        onTriggered: portalProc.running = false
    }

    Timer {
        id: scanRestart

        interval: 100
        repeat: false
        onTriggered: {
            if (panel.opened && panel.wifiDevice) {
                panel.setScannerEnabled(true);
                scanDone.start();
            }
        }
    }

    Timer {
        id: scanDone

        interval: 1500
        repeat: false
        onTriggered: {
            panel.scanPending = false;
            panel.syncWifiNetworks();
            // One turn later: the list still has to lay the new rows out before
            // its content height is worth banking.
            Qt.callLater(panel.captureWifiListReserve);
        }
    }

    Process {
        id: dnsProc

        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: panel.updateDns(text)
        }

    }

    Process {
        id: bandProc

        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: panel.updateBand(text)
        }

    }

    // Slower than detailsPoll on purpose: this shells out to nmcli several times,
    // and band availability only moves when a scan turns up a new BSSID.
    Timer {
        id: bandPoll

        interval: 4000
        repeat: true
        running: panel.opened && panel.pollDetails
        onTriggered: {
            if (bandProc.running)
                return ;

            bandProc.command = ["omarchy-network-band"];
            bandProc.running = true;
        }
    }

    // Action runner for DNS provider changes. Wi-Fi actions use the
    // Quickshell.Networking NetworkManager backend directly.
    Process {
        id: actionProc

        onExited: function(exitCode) {
            if (panel.pendingDnsProvider !== "") {
                if (exitCode === 0)
                    panel.dnsProvider = panel.pendingDnsProvider;

                panel.pendingDnsProvider = "";
            }
            if (panel.pendingBand !== "") {
                // A refused or reverted pin leaves bandSelected alone, so the pills
                // keep showing what is actually in force rather than what was asked.
                if (exitCode === 0)
                    panel.bandSelected = panel.pendingBand;

                panel.pendingBand = "";
                // The panel stayed open through the reconnect, so pull fresh state now
                // instead of leaving stale readings until the next poll tick.
                panel.refresh();
            }
        }

        stdout: StdioCollector {
            id: actionStdout

            waitForEnd: true
        }

        stderr: StdioCollector {
            id: actionStderr

            waitForEnd: true
        }

    }

    // Poll details while the panel is open so the IP/route header catches up
    // as soon as NetworkManager finishes activating a connection.
    Timer {
        id: detailsPoll

        interval: 1500
        repeat: true
        running: panel.opened && panel.pollDetails
        onTriggered: {
            if (!detailsProc.running)
                detailsProc.running = true;

        }
    }

    // A deletion NetworkManager refused never lands. Past this, the panel lets
    // go of the row instead of holding it for good.
    Timer {
        id: discardTimeout

        interval: 5000
        repeat: false
        onTriggered: {
            var next = panel.ssidMap();
            for (var ssid in panel.newProfiles) {
                if (panel.newProfiles[ssid].stage !== "discarding")
                    next[ssid] = panel.newProfiles[ssid];

            }
            panel.newProfiles = next;
        }
    }

    Timer {
        id: actionTimeout

        // Must outlast NetworkManager's 25s supplicant timeout: a wrong saved
        // PSK fails with WifiAuthTimeout at ~25s, and that failure has to land
        // while the action is still tracked to show "Wrong password" and reopen
        // the passphrase prompt.
        interval: 30000
        repeat: false
        onTriggered: {
            if (!panel.actionKind)
                return ;

            var reason;
            if (panel.actionKind === "connect")
                reason = "Timed out connecting";
            else if (panel.actionKind === "disconnect")
                reason = "Timed out disconnecting";
            else
                reason = "Timed out forgetting";
            panel.failureSsid = panel.actionSsid;
            panel.failureReason = reason;
            panel.actionSsid = "";
            panel.actionKind = "";
            panel.refresh();
        }
    }
}
