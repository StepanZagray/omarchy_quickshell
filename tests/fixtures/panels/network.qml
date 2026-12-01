// The production network panel driven by an in-memory radio. No NetworkManager
// writes or polls: the panel's ways out to the system are redirected into this
// fixture, so a scenario exercises the real bindings against fakes.
//
//   tools/headless/render.sh -f tests/fixtures/panels/network.qml -v connecting -s 4 -H 900 -o /tmp/network.png
//
// FIXTURE_VARIANT names one scenario (see the `scenarios` list). The fixture
// logs HEADLESS_TEST PASS only once that scenario's assertions have run clean;
// an empty variant just shows the panel and passes once loaded.
import QtQuick
import Quickshell
import Quickshell.Networking
import Quickshell.Wayland
import qs.Commons
import qs.Ui
import "plugins/panels/network" as Network

ShellRoot {
    FloatingWindow {
        implicitWidth: page.implicitWidth
        implicitHeight: page.implicitHeight
        color: Color.background

        Item {
            id: page
            readonly property string capturePreset: Quickshell.env("FIXTURE_VARIANT") || ""
            readonly property var scenarios: ["scanjump", "connecting", "slowconnect", "slowpassword", "reprompt", "external", "dropped", "rescan", "steady", "blip", "keepsaved", "oddnames", "stuckdiscard", "outofscan", "connected", "portal", "signin", "limited", "cursor", "owe", "password", "failure", "disconnect", "forget", "forgetopen", "forgetconnected", "forgetconfirm", "forgetcursor"]
            anchors.fill: parent
            implicitWidth: 1280
            implicitHeight: 900
            property string verdict: "Choose a scenario, then use the network panel."
            // Captured before the row is removed: whether the panel considered that
            // network forgettable at all is the half of the contract a post-mortem
            // "it is gone" assertion cannot see.
            property bool wasForgettable: false
            // Forgetting asks before it acts. Recorded at the moment of the request,
            // because the scenario answers the question straight away and the flag
            // would be back to false by the time the assertions run.
            property bool wasAsked: false
            property int askedSelection: -1
            // Where the row sat when it was clicked, and the section it sat in.
            property int clickedIndex: -1
            property string clickedSection: ""
            // Recorded mid-scenario, before the step that is allowed to move rows.
            property bool heldInPlace: false
            // A row's delegate from before a scenario's updates, to tell whether the
            // list kept it or rebuilt it. A destroyed delegate reads back as null, so
            // whether it was found at all is kept apart.
            property var rowBefore: null
            property bool rowFound: false
            // The network a scenario ends with connected at the top, if any.
            property string expectedLead: ""
            property var otherNetworks: []
            // Largest card-height excursion seen after the panel reopened, in px.
            property real heightDrift: 0
            property real openHeightSample: -1
            property bool crowded: false
            // Public Wi-Fi out of the scan, as when the scanner is off.
            property bool publicGone: false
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
                property var networks: QtObject { property var values: (page.crowded ? page.otherNetworks : []).concat(page.publicGone ? [privateWifi] : [publicWifi, privateWifi]) }
            }
            component FakeNetwork: QtObject {
                id: fake
                property string name
                property bool connected: false
                property bool known: false
                property bool stateChanging: false
                property real signalStrength: 0.8
                property int security: WifiSecurityType.Open
                // Saved profiles, shaped like Quickshell's NMSettings: a uuid, read()
                // carrying NetworkManager's last-activated timestamp, and forget().
                property var nmSettings: []
                // NetworkManager refusing to delete a profile.
                property bool refuseForget: false
                property int profileSerial: 0
                signal connectionFailed(int reason)
                function saveProfile(timestamp) {
                    var profile = { "uuid": fake.name + "/" + (++fake.profileSerial) };
                    profile.read = function() { return { "connection": { "timestamp": timestamp || 0 } }; };
                    profile.forget = function() {
                        if (fake.refuseForget)
                            return;
                        fake.nmSettings = fake.nmSettings.filter(function(other) { return other !== profile; });
                        fake.known = fake.nmSettings.length > 0;
                    };
                    fake.nmSettings = fake.nmSettings.concat([profile]);
                    fake.known = true;
                }
                // NetworkManager saves a profile for a new network as the connect
                // starts, so the row reads as known long before it is connected.
                function connect() { if (!known) saveProfile(0); stateChanging = true; }
                function connectWithPsk(password) { connect(); }
                function disconnect() { connected = false; stateChanging = false; }
                function forget() { nmSettings = []; known = false; stateChanging = false; }
            }
            FakeNetwork { id: publicWifi; name: "Public Wi-Fi" }
            FakeNetwork { id: privateWifi; name: "Private Wi-Fi"; security: WifiSecurityType.Wpa2Psk }

            PanelWindow {
                anchors { top: true; left: true; right: true }
                implicitHeight: Style.bar.sizeHorizontal
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.namespace: "fixture-network-bar"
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
                lateStep.stop();
                checkTimer.interval = 250;
                publicGone = false;
                networkPanel.close();
                networkPanel.actionKind = "";
                networkPanel.actionSsid = "";
                networkPanel.failureReason = "";
                networkPanel.cancelPasswordPrompt();
                networkPanel.cancelForget();
                publicWifi.name = "Public Wi-Fi";
                publicWifi.connected = false;
                publicWifi.known = false;
                publicWifi.stateChanging = false;
                publicWifi.nmSettings = [];
                publicWifi.refuseForget = false;
                publicWifi.security = WifiSecurityType.Open;
                publicWifi.signalStrength = 0.8;
                privateWifi.name = "Private Wi-Fi";
                privateWifi.connected = false;
                privateWifi.known = false;
                privateWifi.stateChanging = false;
                privateWifi.nmSettings = [];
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

            // The open every user sees: NetworkManager keeps almost nothing cached while
            // the scanner is off, so the panel opens on a nearly empty list and the
            // neighbourhood lands about a second later. The first open banks the height
            // that scan settled at; the second must then open at it and stay there.
            function scanSequence() {
                verdict = "scanjump";
                heightDrift = 0;
                openHeightSample = -1;
                crowded = false;
                networkPanel.syncWifiNetworks();
                scanSeq.step = 0;
                scanSeq.restart();
            }

            function scenario(name) {
                if (name === "scanjump") {
                    scanSequence();
                    return ;
                }
                var connectedLike = connectedScenarios.indexOf(name) >= 0;
                crowded = name === "connected" || name === "portal" || name === "password";
                reset();
                verdict = name;
                wasForgettable = false;
                wasAsked = false;
                askedSelection = -1;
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
                    wasAsked = networkPanel.forgetConfirmOpen;
                    networkPanel.confirmForget();
                } else if (name === "forgetconnected") {
                    // Forgetting the network you are on is how you stop rejoining it.
                    publicWifi.connected = true;
                    publicWifi.known = true;
                    networkPanel.info = { type: "wifi", ssid: publicWifi.name };
                    networkPanel.syncWifiNetworks();
                    networkPanel.selectedIndex = networkPanel.wifiIndexForSsid(publicWifi.name);
                    wasForgettable = networkPanel.canForgetNetwork(networkPanel.wifiNetworks[networkPanel.selectedIndex]);
                    networkPanel.forgetSelected();
                    wasAsked = networkPanel.forgetConfirmOpen;
                    networkPanel.confirmForget();
                } else if (name === "forgetconfirm") {
                    // The question itself, left on screen. `x` on a saved network must
                    // land here with Cancel under the cursor -- a Return nobody meant
                    // must not be the one that drops the passphrase.
                    publicWifi.known = true;
                    networkPanel.syncWifiNetworks();
                    networkPanel.cursorActive = true;
                    networkPanel.focusSection = "wifi";
                    networkPanel.selectedIndex = networkPanel.wifiIndexForSsid(publicWifi.name);
                    networkPanel.forgetSelected();
                    wasAsked = networkPanel.forgetConfirmOpen;
                    askedSelection = networkPanel.forgetConfirmSelection();
                } else if (name === "forgetcursor") {
                    // The affordance itself: a saved open network under the keyboard
                    // cursor reveals its forget button, with no pointer involved.
                    publicWifi.known = true;
                    networkPanel.syncWifiNetworks();
                    networkPanel.cursorActive = true;
                    networkPanel.focusSection = "wifi";
                    networkPanel.selectedIndex = networkPanel.wifiIndexForSsid(publicWifi.name);
                    wasForgettable = networkPanel.canForgetNetwork(networkPanel.wifiNetworks[networkPanel.selectedIndex]);
                } else if (name === "slowconnect" || name === "slowpassword") {
                    // NetworkManager can still be connecting when the panel's own
                    // timeout gives up on it. The row waits for NetworkManager, then
                    // moves once, to the top.
                    var slow = name === "slowconnect" ? publicWifi : privateWifi;
                    networkPanel.selectedIndex = networkPanel.wifiIndexForSsid(slow.name);
                    page.clickedIndex = networkPanel.selectedIndex;
                    page.clickedSection = networkPanel.wifiSectionTitle(page.clickedIndex);
                    networkPanel.activateSelected();
                    if (slow === privateWifi)
                        networkPanel.connectWithPassphrase(slow.name, "passphrase");
                    // What actionTimeout does when it fires.
                    networkPanel.failureSsid = networkPanel.actionSsid;
                    networkPanel.failureReason = "Timed out connecting";
                    networkPanel.actionSsid = "";
                    networkPanel.actionKind = "";
                    page.heldInPlace = page.rowInPlace(slow.name);
                    page.expectedLead = slow.name;
                    lateStep.run = function() {
                        slow.connected = true;
                        slow.stateChanging = false;
                    };
                    lateStep.restart();
                } else if (name === "reprompt") {
                    // A wrong passphrase reopens the prompt on a network NetworkManager
                    // has already saved; connecting another network meanwhile must not
                    // move either of them.
                    networkPanel.selectedIndex = networkPanel.wifiIndexForSsid(privateWifi.name);
                    page.clickedIndex = networkPanel.selectedIndex;
                    page.clickedSection = networkPanel.wifiSectionTitle(page.clickedIndex);
                    var publicIndex = networkPanel.wifiIndexForSsid(publicWifi.name);
                    var publicSection = networkPanel.wifiSectionTitle(publicIndex);
                    networkPanel.activateSelected();
                    networkPanel.connectWithPassphrase(privateWifi.name, "wrong");
                    privateWifi.stateChanging = false;
                    privateWifi.connectionFailed(ConnectionFailReason.WifiAuthTimeout);
                    networkPanel.connectKnown(publicWifi.name);
                    page.heldInPlace = page.rowInPlace(privateWifi.name) && networkPanel.wifiIndexForSsid(publicWifi.name) === publicIndex && networkPanel.wifiSectionTitle(publicIndex) === publicSection;
                } else if (name === "external" || name === "dropped") {
                    // NetworkManager moving a row the panel never touched: a connect
                    // from another tool, or a connection going down. The row stays put
                    // from the moment NetworkManager reports it changing until it
                    // settles, then moves once.
                    if (name === "dropped") {
                        // Weaker than the saved networks, so once down it sorts below them.
                        crowded = true;
                        publicWifi.signalStrength = 0.5;
                        publicWifi.known = true;
                        publicWifi.connected = true;
                    }
                    page.clickedIndex = networkPanel.wifiIndexForSsid(publicWifi.name);
                    page.clickedSection = networkPanel.wifiSectionTitle(page.clickedIndex);
                    // Quickshell derives both from one NetworkManager state, so a row
                    // never reads "not connected" before it reads "changing".
                    publicWifi.stateChanging = true;
                    if (name === "dropped")
                        publicWifi.connected = false;
                    // The profile the connect saves, linked once it has loaded.
                    if (name === "external")
                        publicWifi.known = true;
                    page.heldInPlace = page.rowInPlace(publicWifi.name);
                    page.expectedLead = name === "external" ? publicWifi.name : "";
                    lateStep.run = function() {
                        publicWifi.stateChanging = false;
                        publicWifi.connected = name === "external";
                    };
                    lateStep.restart();
                } else if (name === "blip") {
                    // A new network that comes up and drops again before the panel's
                    // deferred sync runs did connect: its profile is the user's.
                    networkPanel.activateSelected();
                    // actionTimeout giving up first, so nothing else holds the attempt.
                    networkPanel.actionSsid = "";
                    networkPanel.actionKind = "";
                    publicWifi.connected = true;
                    publicWifi.stateChanging = false;
                    publicWifi.stateChanging = true;
                    publicWifi.connected = false;
                    publicWifi.stateChanging = false;
                } else if (name === "keepsaved") {
                    // The user's own profile for the network finishes loading while a
                    // first connect is under way (the shell just started, or
                    // NetworkManager restarted). The failed attempt's profile goes;
                    // theirs, which has come up before, stays.
                    networkPanel.activateSelected();
                    publicWifi.saveProfile(1760000000);
                    publicWifi.stateChanging = false;
                    publicWifi.connectionFailed(ConnectionFailReason.NoSecrets);
                } else if (name === "oddnames") {
                    // SSIDs are arbitrary text; names that are also JavaScript
                    // built-ins have to behave like any other.
                    publicWifi.name = "hasOwnProperty";
                    privateWifi.name = "__proto__";
                    networkPanel.selectedIndex = networkPanel.wifiIndexForSsid(publicWifi.name);
                    page.clickedIndex = networkPanel.selectedIndex;
                    page.clickedSection = networkPanel.wifiSectionTitle(page.clickedIndex);
                    networkPanel.activateSelected();
                    page.heldInPlace = networkPanel.busy && page.rowInPlace(publicWifi.name);
                    publicWifi.stateChanging = false;
                    publicWifi.connectionFailed(ConnectionFailReason.NoSecrets);
                    networkPanel.selectedIndex = networkPanel.wifiIndexForSsid(privateWifi.name);
                    networkPanel.activateSelected();
                } else if (name === "stuckdiscard") {
                    // NetworkManager refusing the deletion must not pin the row: past
                    // the panel's discard timeout it lets go.
                    publicWifi.refuseForget = true;
                    page.clickedIndex = networkPanel.selectedIndex;
                    page.clickedSection = networkPanel.wifiSectionTitle(page.clickedIndex);
                    networkPanel.activateSelected();
                    publicWifi.stateChanging = false;
                    publicWifi.connectionFailed(ConnectionFailReason.NoSecrets);
                    networkPanel.syncWifiNetworks();
                    page.heldInPlace = page.rowInPlace(publicWifi.name);
                    checkTimer.interval = 6000;
                } else if (name === "outofscan") {
                    // Closing the panel turns the scanner off, and a network with no
                    // saved profile drops out of the list. An attempt that fails out
                    // there is cleaned up once the network is back.
                    networkPanel.activateSelected();
                    page.publicGone = true;
                    // actionTimeout giving up while it is out of sight, and the
                    // attempt failing there.
                    networkPanel.actionSsid = "";
                    networkPanel.actionKind = "";
                    publicWifi.stateChanging = false;
                    networkPanel.syncWifiNetworks();
                    page.publicGone = false;
                } else if (name === "steady") {
                    // A running scan nudges signal readings all the time, sometimes
                    // enough to re-order the list. Rows are moved and updated where
                    // they are, never rebuilt, so nothing replays its animations.
                    lateStep.run = function() {
                        page.rowBefore = page.findRow(networkPanel, "wifi-row:" + privateWifi.name);
                        page.rowFound = !!page.rowBefore;
                        privateWifi.signalStrength = 0.6;
                        publicWifi.signalStrength = 0.4;
                        privateWifi.signalStrength = 0.9;
                    };
                    lateStep.restart();
                } else if (name === "rescan") {
                    // A saved network coming back into range, which a running scan does
                    // all the time: Quickshell lists it from the scan first and links
                    // its saved profile a moment later. That is not an attempt on it,
                    // and it belongs with the saved networks straight away.
                    page.publicGone = true;
                    page.publicGone = false;
                    lateStep.run = function() {
                        publicWifi.known = true;
                    };
                    lateStep.restart();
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
                        page.clickedIndex = networkPanel.selectedIndex;
                        page.clickedSection = networkPanel.wifiSectionTitle(page.clickedIndex);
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

            // Rows live in the panel's own window, so walk windows as well as items.
            function findRow(node, name) {
                if (!node)
                    return null;
                if (node.objectName === name)
                    return node;
                // `data` and `children` are QML list properties, not arrays: walk them
                // by index.
                var lists = [node.contentItem ? [node.contentItem] : [], node.data || [], node.children || []];
                for (var l = 0; l < lists.length; ++l) {
                    for (var i = 0; i < lists[l].length; ++i) {
                        var found = lists[l][i] !== node ? findRow(lists[l][i], name) : null;
                        if (found)
                            return found;
                    }
                }
                return null;
            }

            function rowInPlace(ssid) {
                var at = networkPanel.wifiIndexForSsid(ssid);
                return at === page.clickedIndex && networkPanel.wifiSectionTitle(at) === page.clickedSection;
            }

            // NetworkManager's half of a scenario, landing after the panel's turn.
            Timer {
                id: lateStep

                property var run: null

                interval: 100
                onTriggered: run()
            }

            Timer {
                id: scanSeq

                property int step: 0

                interval: 700
                repeat: true
                running: false
                onTriggered: {
                    step++;
                    if (step === 1)
                        networkPanel.open();
                    else if (step === 2)
                        page.crowded = true;
                    else if (step === 4)
                        networkPanel.close();
                    else if (step === 5) {
                        page.crowded = false;
                        networkPanel.open();
                        // After the open settles, before the scan lands.
                        Qt.callLater(function() {
                            page.openHeightSample = networkPanel.cardContentHeight;
                        });
                    } else if (step === 6)
                        page.crowded = true;
                    else if (step >= 8) {
                        scanSeq.running = false;
                        checkTimer.restart();
                    }
                }
            }

            Connections {
                function onCardContentHeightChanged() {
                    if (page.openHeightSample < 0)
                        return ;

                    page.heightDrift = Math.max(page.heightDrift, Math.abs(networkPanel.cardContentHeight - page.openHeightSample));
                }

                target: networkPanel
            }

            Timer {
                id: startTimer
                interval: 250
                running: true
                onTriggered: {
                    if (page.capturePreset === "")
                        console.info("HEADLESS_TEST PASS");
                    else if (page.scenarios.indexOf(page.capturePreset) < 0)
                        console.error("HEADLESS_TEST FAIL: " + page.capturePreset + " unknown scenario");
                    else
                        page.scenario(page.capturePreset);
                }
            }
            Timer {
                id: checkTimer
                interval: 250
                onTriggered: {
                    var name = page.verdict;
                    var errors = [];
                    var connectedLike = page.connectedScenarios.indexOf(name) >= 0;
                    if (name === "scanjump" && page.heightDrift > 1)
                        errors.push("a landing scan resized the panel by " + Math.round(page.heightDrift) + "px");
                    if (connectedLike && networkPanel.busy)
                        errors.push("connected Wi-Fi still says Connecting");
                    if (connectedLike && !networkPanel.wifiNetworks[0].connected)
                        errors.push("connected row snapshot is stale");
                    // Saving the profile turns a new network known mid-connect; the row
                    // has to wait for the connect itself before it changes section.
                    if (name === "connecting" && !networkPanel.busy)
                        errors.push("the connect did not stay in flight");
                    if (name === "connecting") {
                        var at = networkPanel.wifiIndexForSsid(publicWifi.name);
                        if (at !== page.clickedIndex || networkPanel.wifiSectionTitle(at) !== page.clickedSection)
                            errors.push("the connecting row moved from row " + page.clickedIndex + " (" + page.clickedSection + ") to row " + at + " (" + networkPanel.wifiSectionTitle(at) + ")");
                    }
                    if ((name === "slowconnect" || name === "slowpassword") && !page.heldInPlace)
                        errors.push("the row moved when the panel's timeout gave up, before NetworkManager did");
                    if (page.expectedLead !== "") {
                        var lead = networkPanel.wifiNetworks[0];
                        if (!(lead && lead.connected && lead.ssid === page.expectedLead))
                            errors.push("the settled connection did not move to the top");
                    }
                    if ((name === "slowconnect" || name === "slowpassword") && networkPanel.passwordSsid !== "")
                        errors.push("the passphrase prompt outlived the connection it was for");
                    if ((name === "external" || name === "dropped") && !page.heldInPlace)
                        errors.push("a row moved the moment NetworkManager started changing it");
                    if (name === "dropped") {
                        var dropped = networkPanel.wifiNetworks[networkPanel.wifiIndexForSsid(publicWifi.name)];
                        if (!dropped || dropped.place.connected || networkPanel.wifiIndexForSsid(publicWifi.name) === page.clickedIndex)
                            errors.push("the dropped connection did not move down once it was down");
                    }
                    if (name === "steady") {
                        if (!page.rowFound)
                            errors.push("the fixture could not find the row it watches");
                        else if (page.findRow(networkPanel, "wifi-row:" + privateWifi.name) !== page.rowBefore)
                            errors.push("a signal update rebuilt the list's rows instead of updating them");
                        if (networkPanel.wifiNetworks[0].ssid !== privateWifi.name)
                            errors.push("the stronger network did not move up");
                    }
                    if (name === "rescan" && networkPanel.wifiSectionTitle(networkPanel.wifiIndexForSsid(publicWifi.name)) !== "KNOWN NETWORKS")
                        errors.push("a saved network coming back into range was held out of the saved networks");
                    // NetworkManager keeps the profile a failed first connect saved;
                    // the panel deletes it, so the network stays where it was.
                    if (name === "failure" && (publicWifi.known || !page.rowInPlace(publicWifi.name)))
                        errors.push("a failed first connect left the network saved or moved its row");
                    if (name === "keepsaved" && !(publicWifi.known && publicWifi.nmSettings.length === 1 && publicWifi.nmSettings[0].read().connection.timestamp > 0))
                        errors.push("the cleanup deleted a profile the failed attempt did not create, or kept the one it did");
                    if (name === "oddnames") {
                        if (!page.heldInPlace)
                            errors.push("a network named like a JavaScript built-in moved while connecting");
                        if (publicWifi.known)
                            errors.push("a network named like a JavaScript built-in kept its failed profile");
                        if (networkPanel.passwordSsid !== privateWifi.name)
                            errors.push("a network named __proto__ could not open its passphrase prompt");
                    }
                    if (name === "stuckdiscard" && !page.heldInPlace)
                        errors.push("the row moved while its profile was still being deleted");
                    if (name === "stuckdiscard" && networkPanel.holdingPlace(publicWifi.name))
                        errors.push("a refused deletion pinned the row for good");
                    if (name === "outofscan" && publicWifi.known)
                        errors.push("an attempt that failed out of the scan left its profile saved");
                    if (name === "blip" && !publicWifi.known)
                        errors.push("a network that connected lost its saved profile when it dropped");
                    if (name === "reprompt" && privateWifi.known)
                        errors.push("a wrong first passphrase stayed saved");
                    if (name === "reprompt" && !page.heldInPlace)
                        errors.push("connecting another network moved the row under the reopened passphrase prompt");
                    if (name === "reprompt" && networkPanel.passwordSsid !== privateWifi.name)
                        errors.push("a wrong passphrase did not reopen the prompt");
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
                    if ((name === "forgetopen" || name === "forgetconnected") && !page.wasAsked)
                        errors.push("forgetting a saved network did not ask first");
                    if (name === "forgetconfirm" && !page.wasAsked)
                        errors.push("x on a saved network forgot it without asking");
                    if (name === "forgetconfirm" && page.askedSelection !== 0)
                        errors.push("the forget dialog opened on its destructive button");
                    if (name === "forgetconfirm" && !publicWifi.known)
                        errors.push("the network was forgotten while the question was still up");
                    if (name === "forgetconnected" && !page.wasForgettable)
                        errors.push("the network in use refused to be forgettable");
                    if (name === "forgetconnected" && (networkPanel.busy || publicWifi.known))
                        errors.push("forgetting the connected network did not settle");
                    if (name === "forgetcursor" && !(page.wasForgettable && networkPanel.wifiActionFocused === false && publicWifi.known))
                        errors.push("the keyboard cursor did not leave a forgettable saved network alone");
                    page.verdict = errors.length ? "FAIL: " + errors.join("; ") : "PASS: " + name;
                    // Only the scenario the run asked for may pass it: a stray
                    // check (or one from a button press) proves nothing.
                    if (errors.length)
                        console.error("HEADLESS_TEST FAIL: " + name + " " + errors.join("; "));
                    else if (name === page.capturePreset)
                        console.info("HEADLESS_TEST PASS");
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
                    model: page.scenarios
                    Button {
                        required property string modelData
                        text: modelData
                        onClicked: page.scenario(modelData)
                    }
                }
            }
        }
    }
}
