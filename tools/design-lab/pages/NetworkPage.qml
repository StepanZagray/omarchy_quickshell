// Production panel with an in-memory radio. No NetworkManager writes or polls.
import QtQuick
import Quickshell
import Quickshell.Networking
import Quickshell.Wayland
import qs.Commons
import qs.Ui
import "../plugins/panels/network" as Network

Item {
    id: page
    readonly property string pageTitle: "network connection states"
    property string capturePreset: ""
    implicitWidth: 1280
    implicitHeight: 900
    property string verdict: "Choose a scenario, then use the network panel."
    // Captured before the row is removed: whether the panel considered that
    // network forgettable at all is the half of the contract a post-mortem
    // "it is gone" assertion cannot see.
    property bool wasForgettable: false
    property var otherNetworks: []
    property bool crowded: false
    Component { id: otherNetwork; FakeNetwork {} }
    Component.onCompleted: {
        var others = [];
        for (var i = 0; i < 12; ++i)
            others.push(otherNetwork.createObject(page, {name: "Saved network " + (i + 1), known: true}));
        otherNetworks = others;
    }

    QtObject {
        id: fakeBar
        property color foreground: Color.foreground
        property color barForeground: Color.foreground
        property color urgent: Color.urgent
        property string fontFamily: Style.font.family
        property int iconFont: Style.font.icon
        property int barSize: Style.bar.sizeHorizontal
        property string position: "top"
        property bool vertical: false
        property var shell: null
        property var activePopout: null
        property var clickTargets: []
        function requestPopout(owner) { activePopout = owner; }
        function releasePopout(owner) { activePopout = null; }
        function showTooltip(owner, text) {}
        function hideTooltip(owner) {}
    }

    QtObject {
        id: service
        property int backend: NetworkBackendType.NetworkManager
        property bool wifiEnabled: true
        property int connectivity: NetworkConnectivity.Full
        property int connectivityChecks: 0
        property var devices: QtObject { property var values: [device] }
        // The panel asks for a re-check whenever its probe and NetworkManager
        // disagree; the fake counts the asking instead of answering it.
        function checkConnectivity() { connectivityChecks++; }
    }
    QtObject {
        id: device
        property int type: DeviceType.Wifi
        property bool connected: publicWifi.connected || privateWifi.connected
        property bool scannerEnabled: false
        property var networks: QtObject { property var values: (page.crowded ? page.otherNetworks : []).concat([publicWifi, privateWifi]) }
    }
    component FakeNetwork: QtObject {
        property string name
        property bool connected: false
        property bool known: false
        property bool stateChanging: false
        property real signalStrength: 0.8
        property int security: WifiSecurityType.Open
        signal connectionFailed(int reason)
        function connect() { stateChanging = true; }
        function connectWithPsk(password) { connect(); }
        function disconnect() { connected = false; stateChanging = false; }
        function forget() { known = false; stateChanging = false; }
    }
    FakeNetwork { id: publicWifi; name: "Public Wi-Fi" }
    FakeNetwork { id: privateWifi; name: "Private Wi-Fi"; security: WifiSecurityType.Wpa2Psk }

    PanelWindow {
        anchors { top: true; left: true; right: true }
        implicitHeight: Style.bar.sizeHorizontal
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "design-lab-network-bar"
        Network.Panel {
            id: networkPanel
            anchors.right: parent.right
            bar: fakeBar
            networking: service
            pollDetails: false
            // Header and settings actions stay inside the simulation too.
            // Stands in for the browser round trip: the sign-in lands and both
            // the NetworkManager verdict and the panel's own probe go clean.
            function openRegistration() {
                service.connectivity = NetworkConnectivity.Full;
                portalVerdict = "online";
                portalUrl = "";
                signInChecks = 0;
            }
            function setDns(provider) { dnsProvider = provider; }
            function setBand(band) { bandSelected = band; }
            function summonWifiQr(forceDetect) {}
            function summonSpeedTest() {}
        }
    }

    function reset() {
        networkPanel.close();
        networkPanel.actionKind = "";
        networkPanel.actionSsid = "";
        networkPanel.failureReason = "";
        networkPanel.cancelPasswordPrompt();
        publicWifi.connected = false;
        publicWifi.known = false;
        publicWifi.stateChanging = false;
        publicWifi.security = WifiSecurityType.Open;
        privateWifi.connected = false;
        privateWifi.known = false;
        privateWifi.stateChanging = false;
        service.connectivity = NetworkConnectivity.Full;
        service.connectivityChecks = 0;
        networkPanel.portalVerdict = "";
        networkPanel.portalUrl = "";
        networkPanel.signInChecks = 0;
        networkPanel.info = {};
        networkPanel.syncWifiNetworks();
        networkPanel.open();
        networkPanel.focusSection = "wifi";
        networkPanel.selectedIndex = networkPanel.wifiIndexForSsid(publicWifi.name);
    }

    // The four states that end up associated to Public Wi-Fi differ only in
    // what the connection turns out to be worth once it is up.
    readonly property var connectedScenarios: ["connected", "portal", "signin", "limited"]

    function scenario(name) {
        var connectedLike = connectedScenarios.indexOf(name) >= 0;
        crowded = name === "connected" || name === "portal" || name === "password";
        reset();
        verdict = name;
        wasForgettable = false;
        if (name === "owe") {
            publicWifi.security = WifiSecurityType.Owe;
            networkPanel.syncWifiNetworks();
            networkPanel.activateSelected();
        } else if (name === "password") {
            networkPanel.selectedIndex = networkPanel.wifiIndexForSsid(privateWifi.name);
            networkPanel.activateSelected();
        } else if (name === "disconnect") {
            publicWifi.connected = true;
            publicWifi.known = true;
            networkPanel.disconnectRow(publicWifi.name);
        } else if (name === "forget") {
            privateWifi.known = true;
            networkPanel.forget({ssid: privateWifi.name});
        } else if (name === "forgetopen") {
            // An open café network is exactly the kind worth removing, and was
            // the one kind of saved network the panel could not remove: forget
            // used to require a passphrase-protected network.
            publicWifi.known = true;
            networkPanel.syncWifiNetworks();
            networkPanel.selectedIndex = networkPanel.wifiIndexForSsid(publicWifi.name);
            wasForgettable = networkPanel.canForgetNetwork(networkPanel.wifiNetworks[networkPanel.selectedIndex]);
            // Through the x key, not the button: same path, no pointer needed.
            networkPanel.forgetSelected();
        } else if (name === "forgetconnected") {
            // Forgetting the network you are on is how you stop rejoining it.
            publicWifi.connected = true;
            publicWifi.known = true;
            networkPanel.info = { type: "wifi", ssid: publicWifi.name };
            networkPanel.syncWifiNetworks();
            networkPanel.selectedIndex = networkPanel.wifiIndexForSsid(publicWifi.name);
            wasForgettable = networkPanel.canForgetNetwork(networkPanel.wifiNetworks[networkPanel.selectedIndex]);
            networkPanel.forgetSelected();
        } else if (name === "forgetcursor") {
            // The affordance itself: a saved open network under the keyboard
            // cursor reveals its forget button, with no pointer involved.
            publicWifi.known = true;
            networkPanel.syncWifiNetworks();
            networkPanel.cursorActive = true;
            networkPanel.focusSection = "wifi";
            networkPanel.selectedIndex = networkPanel.wifiIndexForSsid(publicWifi.name);
            wasForgettable = networkPanel.canForgetNetwork(networkPanel.wifiNetworks[networkPanel.selectedIndex]);
        } else if (name === "cursor") {
            // Sign-in takes header index 0 when a portal turns up, shifting
            // every action after it along. The keyboard cursor has to travel
            // with the action it was parked on, or Enter fires whichever one
            // inherited the index -- here, turning Wi-Fi off.
            privateWifi.connected = true;
            privateWifi.known = true;
            networkPanel.info = { type: "wifi", ssid: privateWifi.name };
            networkPanel.syncWifiNetworks();
            networkPanel.cursorActive = true;
            networkPanel.focusSection = "header";
            networkPanel.headerIndex = networkPanel.toggleHeaderIndex;
            service.connectivity = NetworkConnectivity.Portal;
        } else {
            // A scan can move the pending network beyond the ListView's
            // visible delegates. Keep the cursor at the top to exercise that.
            if (connectedLike) {
                networkPanel.selectedIndex = 0;
                networkPanel.connectKnown(publicWifi.name);
            } else {
                networkPanel.activateSelected();
            }
            if (connectedLike) {
                // Force a ListView rebuild and finish before its new delegates
                // exist. Completion must not depend on a visual row listener.
                networkPanel.syncWifiNetworks();
                publicWifi.connected = true;
                publicWifi.known = true;
                publicWifi.stateChanging = false;
                networkPanel.info = { type: "wifi", ssid: publicWifi.name };
                if (name === "portal")
                    service.connectivity = NetworkConnectivity.Portal;
                // NetworkManager sees nothing wrong; the panel's own probe found
                // the portal. This is the case the panel used to sit through
                // reading "connected" with nothing to press.
                if (name === "signin") {
                    networkPanel.portalVerdict = "portal";
                    networkPanel.portalUrl = "http://portal.example/login";
                }
                // A portal that swallows traffic instead of redirecting it:
                // NetworkManager can only call that Limited.
                if (name === "limited")
                    service.connectivity = NetworkConnectivity.Limited;
            } else if (name === "failure") {
                publicWifi.stateChanging = false;
                publicWifi.connectionFailed(ConnectionFailReason.NoSecrets);
            }
        }
        checkTimer.restart();
    }

    Timer {
        id: startTimer
        interval: 250
        running: page.capturePreset !== ""
        onTriggered: page.scenario(page.capturePreset)
    }
    Timer {
        id: checkTimer
        interval: 250
        onTriggered: {
            var name = page.verdict;
            var errors = [];
            var connectedLike = page.connectedScenarios.indexOf(name) >= 0;
            if (connectedLike && networkPanel.busy)
                errors.push("connected Wi-Fi still says Connecting");
            if (connectedLike && !networkPanel.wifiNetworks[0].connected)
                errors.push("connected row snapshot is stale");
            if ((name === "owe" || name === "failure") && networkPanel.passwordSsid !== "")
                errors.push("public Wi-Fi asked for a passphrase");
            if (name === "owe" && !publicWifi.stateChanging)
                errors.push("OWE did not start connecting");
            if (name === "password" && networkPanel.passwordSsid !== privateWifi.name)
                errors.push("private Wi-Fi did not ask for a passphrase");
            if (name === "portal" && !(networkPanel.requiresRegistration && networkPanel.signInUrgent))
                errors.push("captive portal did not raise the sign-in banner");
            if (name === "signin" && !(networkPanel.requiresRegistration && networkPanel.portalUrl === "http://portal.example/login"))
                errors.push("probe-detected portal did not reach the panel");
            if (name === "limited" && !(networkPanel.internetUnreachable && !networkPanel.requiresRegistration))
                errors.push("a link carrying nothing did not report no internet");
            if (name === "cursor" && !(networkPanel.canSignIn && networkPanel.toggleHeaderHasCursor))
                errors.push("the keyboard cursor did not follow its action past the new sign-in button");
            // A connection coming up has to arm the settle probes. This reads
            // `kind`, not `linkUp`: a derived property one step further out
            // still describes the previous connection inside this handler, and
            // the whole on-connect probe run was silently skipped when it did.
            if (connectedLike && networkPanel.signInChecks !== 3)
                errors.push("a new connection did not arm the settle probes");
            if (name === "disconnect" && networkPanel.signInChecks !== 0)
                errors.push("a dropped connection still armed probes");
            // A connection that works has nothing to register for: no notice,
            // no banner, no button.
            if (name === "connected" && (networkPanel.canSignIn || networkPanel.internetNotice !== ""))
                errors.push("a healthy connection is offering a sign-in it does not need");
            if (name === "failure" && (networkPanel.busy || networkPanel.failureReason !== "Connection failed"))
                errors.push("public network failure did not settle");
            if (name === "disconnect" && (networkPanel.busy || publicWifi.connected))
                errors.push("disconnect did not settle");
            if (name === "forget" && (networkPanel.busy || privateWifi.known))
                errors.push("forget did not settle");
            if (name === "forgetopen" && !page.wasForgettable)
                errors.push("an open saved network refused to be forgettable");
            if (name === "forgetopen" && (networkPanel.busy || publicWifi.known))
                errors.push("forgetting an open network did not settle");
            if (name === "forgetconnected" && !page.wasForgettable)
                errors.push("the network in use refused to be forgettable");
            if (name === "forgetconnected" && (networkPanel.busy || publicWifi.known))
                errors.push("forgetting the connected network did not settle");
            if (name === "forgetcursor" && !(page.wasForgettable && networkPanel.wifiActionFocused === false && publicWifi.known))
                errors.push("the keyboard cursor did not leave a forgettable saved network alone");
            page.verdict = errors.length ? "FAIL: " + errors.join("; ") : "PASS: " + name;
            console.info("NETWORK_LAB " + page.verdict);
        }
    }

    Column {
        x: Style.spacing.panelPadding
        y: Style.space(90)
        width: Style.space(500)
        spacing: Style.spacing.panelGap
        Text {
            text: "NETWORK CONNECTION STATES"
            color: Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.title
        }
        Text {
            text: page.verdict
            width: parent.width
            wrapMode: Text.Wrap
            color: page.verdict.indexOf("FAIL") === 0 ? Color.urgent : Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.body
        }
        Repeater {
            model: ["connecting", "connected", "portal", "signin", "limited", "cursor", "owe", "password", "failure", "disconnect", "forget", "forgetopen", "forgetconnected", "forgetcursor"]
            Button {
                required property string modelData
                text: modelData
                onClicked: page.scenario(modelData)
            }
        }
    }
}
