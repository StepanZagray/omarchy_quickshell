import "Model.js" as Model
import QtQuick
import Quickshell
import Quickshell.Networking
import qs.Commons
import qs.Ui

Panel {
    // { iface, type, ip, prefix, gateway, speed, duplex, ssid, signal, freq, bitrate, rx_bytes, tx_bytes, router_ping_ms, internet_ping_ms }
    // Opening the editor changes the row height after the list has already
    // scrolled to it. Reveal the expanded row too.

    id: root

    // The lab supplies an in-memory service and disables command polling so
    // connection transitions can be exercised without touching a real radio.
    property var networking: Networking
    property bool pollDetails: true
    // Live connection details from `ip` / /sys / iw.
    property var info: ({
    })
    // Throughput tracking. Rates are computed as deltas between successive
    // `omarchy-network-status --verbose` samples (~1.5s apart via detailsPoll).
    // We hold "prev" alongside a timestamp so the first sample after open or
    // after an interface switch doesn't manufacture a spike.
    property real prevRxBytes: 0
    property real prevTxBytes: 0
    property real prevSampleTime: 0
    property string prevIface: ""
    property real downloadRate: 0 // bytes/sec
    property real uploadRate: 0 // bytes/sec
    property string pingIface: ""
    property var routerPingSamples: []
    property var internetPingSamples: []
    property real routerPingLatency: -1
    property real internetPingLatency: -1
    property int internetPingPacketLoss: 0
    readonly property int pingHistoryWindow: 24
    readonly property int pingAverageWindow: 5
    readonly property bool hasInternetPing: internetPingSamples.length > 0
    // Every stat row stays mounted whether or not there is data behind it, so a
    // sample arriving late never reflows the grid. This says whether the numbers
    // are real yet or the row should read "--".
    readonly property bool hasTransferStats: info.rx_bytes !== undefined
    readonly property bool networkManagerAvailable: networking.backend === NetworkBackendType.NetworkManager
    readonly property var networkDevices: networking.devices ? networking.devices.values : []
    readonly property var wifiDevice: findDevice(DeviceType.Wifi)
    readonly property var wifiNetworkObjects: wifiDevice && wifiDevice.networks ? wifiDevice.networks.values : []
    readonly property var connectedWifiNetwork: findConnectedWifiNetwork()
    // Read QObject properties inside a binding so snapshots track property
    // changes, not just scans that replace the network object list. Delegates
    // still receive primitives only, avoiding dangling WifiNetwork wrappers.
    readonly property var wifiRows: wifiNetworkObjects.map(Model.wifiRow).filter(function(row) {
        return row !== null;
    })
    readonly property var wifiNetworks: Model.sortWifiRows(wifiRows, heldPlaces)
    // True from the scan an open kicks off until its results have landed.
    readonly property bool scanning: scanPending
    readonly property bool scanHeaderShown: wifiStationAvailable && scanning
    // Captive-portal probe state, from `omarchy-network-portal`. NetworkManager
    // re-checks connectivity only every connectivity.interval seconds (300 by
    // default) and reports a portal that drops traffic as merely Limited, so
    // waiting on it is how a sign-in page goes unoffered. `portalUrl` is the
    // address the portal redirected the probe to, which beats the decoy URL.
    // `signInChecks` counts fast re-probes owed: a few after a connection comes
    // up (the first seconds of a lease answer nothing useful), and a few after
    // handing the sign-in page to the browser, so the notice clears itself as
    // soon as the sign-in lands.
    property string portalVerdict: ""
    property string portalUrl: ""
    property int signInChecks: 0
    // True from handing the page to the browser until the connection comes back
    // clean or the re-checks run out. Only then does the banner say it is
    // checking: a fresh connection re-probes too, and there the label would be
    // hiding the action behind a progress report nobody asked for.
    property bool signInLaunched: false
    // Identity of the connection a verdict belongs to: a new network invalidates
    // the old answer outright. Built from NetworkManager rather than from
    // `info`, which only refreshes while the panel is open -- switching
    // networks with the panel closed has to invalidate it too. The address is
    // what separates two wired networks, or two APs answering to one SSID,
    // which the name alone would blur into a single connection.
    readonly property string connectionKey: kind + "/" + (kind === "wifi" && connectedWifiNetwork ? connectedWifiNetwork.name : "") + "/" + (activeDevice && activeDevice.address ? activeDevice.address : "")
    // Bumped by every connection change. A probe stamps it at launch, so a
    // result that arrives after a reconnect is dropped even when the network
    // it describes has the same name and address as the current one.
    property int connectionEpoch: 0
    property int portalProbeEpoch: -1
    property bool wifiStationAvailable: false
    // Every open kicks off a scan, and NetworkManager keeps almost no access
    // points cached while the scanner is off — so the list the panel opens with
    // is one or two rows and the real neighbourhood lands a second later. Sizing
    // the card off that live content made it open small and then lurch to its
    // real height. `scanPending` marks the window between the open and the scan
    // settling; `wifiListReserve` is the height the previous scan settled at,
    // held through that window so the card opens at the size it will keep.
    property bool scanPending: false
    // Height of the card the panel content is sized into. Published so the
    // test fixture can assert that a scan landing does not resize it.
    readonly property real cardContentHeight: panel.contentHeight
    property real wifiListReserve: 0
    readonly property real wifiListCap: Style.space(240)
    property string dnsProvider: ""
    property string pendingDnsProvider: ""
    // Wi-Fi band state from `omarchy-network-band`. `bandCurrent` is the band
    // the radio is actually on; `bandSelected` is the pinned choice ("auto" when
    // nothing is pinned), and the two differ whenever Auto is in effect.
    property string bandCurrent: ""
    property string bandSelected: "auto"
    property var bandAvailable: []
    property string pendingBand: ""
    // Per-row in-flight state. `actionSsid` flips on for the row whose action
    // is currently running so it can render "Connecting…" / "Disconnecting…" /
    // "Forgetting…". `passwordSsid` is the row currently expanded into
    // password-entry mode; we keep it open across refresh cycles so a slow scan
    // doesn't collapse the input the user is typing into. Rows must gate
    // comparisons on the matching `*Kind`/`*Reason` being non-empty so a
    // hidden-SSID row (ssid == "") doesn't collide with the "" defaults.
    property string actionSsid: ""
    property string actionKind: "" // "connect" | "disconnect" | "forget"
    property string failureSsid: ""
    property string failureReason: ""
    property string passwordSsid: ""
    property string passwordText: ""
    property string identityText: ""
    // Where each row in the middle of an attempt sorts, by SSID (see
    // Model.sortWifiRows). The place is taken when the attempt begins -- its
    // passphrase prompt opens, the panel acts on it, or NetworkManager starts
    // moving it on its own -- and let go once nothing is attempting anything on
    // it (holdingPlace), so a row moves only after its real state has settled.
    property var heldPlaces: ({})
    // Each network's previous live row, to catch NetworkManager starting a
    // transition the panel did not ask for.
    property var lastWifiRows: ({})
    // Connecting to a network with no saved profile makes NetworkManager save
    // one as the connect starts. Each such attempt stays here until it
    // settles -- { stage: "trying" | "discarding", existing, doomed }, the
    // last two sets of profile UUIDs -- and is kept if it connects, otherwise
    // its profile is deleted again, which is what nmcli does when `device
    // wifi connect` fails. A failed first try leaves nothing saved: no bad
    // passphrase for NetworkManager to retry, and no reason for the row to
    // change section.
    property var newProfiles: ({})
    // ConnectionFailReason values as a plain object, so Model.js helpers stay
    // pure JS and Node-testable.
    readonly property var connectionFailReasons: ({
        "NoSecrets": ConnectionFailReason.NoSecrets,
        "WifiAuthTimeout": ConnectionFailReason.WifiAuthTimeout,
        "WifiNetworkLost": ConnectionFailReason.WifiNetworkLost,
        "WifiClientDisconnected": ConnectionFailReason.WifiClientDisconnected,
        "WifiClientFailed": ConnectionFailReason.WifiClientFailed
    })
    // True while any wifi action is mid-flight. Rows
    // disable themselves on this so clicks on the other rows don't silently
    // no-op against runNetworkAction's serialized guard.
    readonly property bool busy: actionKind !== ""
    // Index into `wifiNetworks` for keyboard navigation. -1 = no selection.
    property int selectedIndex: -1
    // The network the cursor is on. Scans re-sort and insert rows, so an index
    // alone would hand the cursor to whatever network slid into its slot; the
    // SSID is what onWifiNetworksChanged re-resolves the index from.
    property string selectedSsid: ""
    // Set while a re-sort carries the cursor along with its network: the list
    // must not scroll after a row that only moved.
    property bool followingSelection: false
    property bool wifiActionFocused: false
    property bool cursorActive: false
    // Forgetting a network discards its saved passphrase, and both routes to it
    // -- the row's forget button and `x` on the highlighted row -- are a single
    // gesture. The chosen network parks here until the confirmation answers.
    property bool forgetConfirmOpen: false
    property var forgetTarget: null
    // Keyboard focus zone for the panel. j/k crosses row boundaries:
    // header actions ⇄ band ⇄ DNS row ⇄ Wi-Fi networks. h/l move
    // within header actions, band pills, or DNS providers.
    property string focusSection: "dns"
    // "header" | "band" | "dns" | "wifi"
    property int headerIndex: 0
    readonly property bool canDisconnect: !!connectedWifiNetwork
    readonly property bool headerHasDisconnect: false
    readonly property bool canShareWifi: info.type === "wifi" && canShareNetwork(connectedWifiNetwork)
    // The hero switch is the Wi-Fi radio, so it only exists when there is a
    // radio to switch. On a wired box it would otherwise sit there reading
    // "off" beside a perfectly live Ethernet connection.
    readonly property bool canToggleWifi: networkManagerAvailable && wifiStationAvailable
    // Hero actions, left to right. Sign-in leads: while a portal is holding the
    // connection it is the one thing the user has to do next. It keeps its
    // index when it renders as the wide banner instead of a glyph, so the
    // keyboard cursor lands on whichever form is on screen.
    readonly property int registerHeaderIndex: canSignIn ? 0 : -1
    readonly property int qrHeaderIndex: canShareWifi ? (canSignIn ? 1 : 0) : -1
    readonly property int speedHeaderIndex: canRunSpeedTest ? (canSignIn ? 1 : 0) + (canShareWifi ? 1 : 0) : -1
    readonly property int toggleHeaderIndex: canToggleWifi ? (canSignIn ? 1 : 0) + (canShareWifi ? 1 : 0) + (canRunSpeedTest ? 1 : 0) : -1
    readonly property int headerActionCount: (canSignIn ? 1 : 0) + (canShareWifi ? 1 : 0) + (canRunSpeedTest ? 1 : 0) + (canToggleWifi ? 1 : 0)
    readonly property bool registerHeaderHasCursor: cursorActive && focusSection === "header" && headerIndex === registerHeaderIndex
    readonly property bool qrHeaderHasCursor: cursorActive && focusSection === "header" && headerIndex === qrHeaderIndex
    readonly property bool speedHeaderHasCursor: cursorActive && focusSection === "header" && headerIndex === speedHeaderIndex
    readonly property bool toggleHeaderHasCursor: cursorActive && focusSection === "header" && headerIndex === toggleHeaderIndex
    readonly property string toggleHint: networking.wifiEnabled ? "Turn Wi-Fi off" : "Turn Wi-Fi on"
    readonly property var dnsProviders: ["DHCP", "Cloudflare", "Google", "Custom"]
    property int dnsIndex: 0
    // ["2.4", "5", ...], or empty when there is nothing to choose between.
    // Wi-Fi only: on Ethernet the band of a secondary radio is not what the
    // panel is describing.
    // `bandBusy` keeps the section mounted across the reconnect a band change
    // causes: `kind` stops being "wifi" for a second or two in the middle of it,
    // and without this the whole segment would vanish and rebuild itself.
    // Worth showing when there is a real choice, or when a pin is in force even
    // though only one band answers right now -- otherwise the Automatic switch
    // vanishes and the pin becomes unclearable from the panel.
    readonly property bool canSelectBand: (kind === "wifi" || bandBusy) && (bandAvailable.length > 1 || bandPinned)
    // While a change is in flight, show the state that was asked for rather than
    // the one still in force, so the row answers the click immediately instead of
    // after the reconnect. actionProc puts it back if the change failed.
    readonly property string bandEffective: pendingBand !== "" ? pendingBand : bandSelected
    readonly property bool bandPinned: bandEffective !== "auto"
    // Under Automatic there is nothing to pick, so the pills collapse away and
    // the header states the live band instead.
    readonly property bool bandPillsVisible: canSelectBand && bandPinned
    readonly property string bandSectionTitle: Model.bandSectionTitle(bandEffective, bandCurrent)
    readonly property bool bandBusy: pendingBand !== ""
    // The speed test needs an interface to test, so its hero action only
    // appears once there is one.
    readonly property bool canRunSpeedTest: !!info.iface
    property int bandIndex: 0
    // The band section has up to two cursor rows: the Automatic switch on the
    // header line, then the pills. Same shape as wifiActionFocused.
    property bool bandAutoFocused: true
    // Single cursor model: exactly one highlighted spot across the whole
    // panel, located via `focusSection` + (`headerIndex` | `dnsIndex` |
    // `selectedIndex`). Mouse hover and keyboard nav both mutate this state
    // at the root; items never read containsMouse for visuals. See
    // ListItem for the shared chrome shared by rows and pills.
    // scannerEnabled lives on the shared WifiDevice, which has no reference
    // counting, and a bar widget is instantiated once per monitor. Tracking the
    // device this instance turned scanning on for keeps the release correct when
    // the panel closes, the device is replaced, or the widget is destroyed —
    // without a closed instance ever claiming the scanner.
    property var scannerDevice: null
    // Bar pill state, derived from the native NetworkManager service so the
    // icon reflects connection changes without polling. Wired is preferred
    // when both are up, matching the default-route device.
    readonly property var wiredDevice: findDevice(DeviceType.Wired)
    readonly property string kind: {
        if (wiredDevice && wiredDevice.connected)
            return "ethernet";

        if (connectedWifiNetwork)
            return "wifi";

        return "disconnected";
    }
    readonly property var activeDevice: kind === "ethernet" ? wiredDevice : (kind === "wifi" ? wifiDevice : null)
    readonly property int signalStrength: connectedWifiNetwork ? Math.round((connectedWifiNetwork.signalStrength || 0) * 100) : -1
    readonly property string icon: Model.connectionIcon(kind, signalStrength)
    readonly property bool isOpenWifi: !!connectedWifiNetwork && !isProtected(connectedWifiNetwork.security)
    readonly property bool linkUp: kind !== "disconnected"
    // NetworkManager's connectivity enum as plain values, so the Model.js
    // helpers stay pure JS and Node-testable.
    readonly property var connectivityStates: ({
        "None": NetworkConnectivity.None,
        "Portal": NetworkConnectivity.Portal,
        "Limited": NetworkConnectivity.Limited,
        "Full": NetworkConnectivity.Full
    })
    readonly property string nmInternetStatus: Model.nmInternetStatus(networking.connectivity, connectivityStates)
    // "online" | "portal" | "offline" | "unknown", the probe outranking
    // NetworkManager once it has a verdict for this connection.
    readonly property string internetStatus: Model.internetStatus(linkUp, nmInternetStatus, portalVerdict)
    readonly property bool requiresRegistration: internetStatus === "portal"
    readonly property bool internetUnreachable: linkUp && internetStatus === "offline"
    readonly property bool signInUrgent: requiresRegistration || internetUnreachable
    // Neither source is authoritative, so a disagreement is not a tie to sit on:
    // it keeps the probe polling and makes NetworkManager check again.
    readonly property bool internetSourcesDisagree: portalVerdict !== "" && nmInternetStatus !== "unknown" && portalVerdict !== nmInternetStatus
    // Exactly the condition portalRecheck runs under, so the banner only claims
    // to be checking while something actually is.
    readonly property bool signInChecking: signInLaunched && signInChecks > 0 && pollDetails && linkUp
    // Only where registration is the answer: a portal holding the connection,
    // or a link that carries nothing (which is what a portal that swallows
    // traffic instead of redirecting looks like). A connection that works has
    // no sign-in page worth offering, and the button would be noise on it.
    readonly property bool canSignIn: signInUrgent
    readonly property string internetNotice: Model.internetNotice(linkUp, internetStatus, isOpenWifi)

    // Centralized close so callers can't forget to drop the passphrase prompt.
    function close() {
        root.controller.hide();
        cancelPasswordPrompt();
    }

    function cancelPasswordPrompt() {
        passwordSsid = "";
        passwordText = "";
        identityText = "";
    }

    function clampHeaderIndex() {
        var max = Math.max(0, headerActionCount - 1);
        if (headerIndex > max)
            headerIndex = max;

        if (headerIndex < 0)
            headerIndex = 0;

    }

    function selectHeaderByDelta(delta) {
        headerIndex = Math.max(0, Math.min(headerActionCount - 1, headerIndex + delta));
    }

    function toggleNetwork() {
        if (!networkManagerAvailable)
            return ;

        networking.wifiEnabled = !networking.wifiEnabled;
        Qt.callLater(function() {
            root.refresh(true);
        });
    }

    function activateHeader() {
        if (headerIndex === registerHeaderIndex)
            openRegistration();
        else if (headerIndex === qrHeaderIndex)
            summonWifiQr();
        else if (headerIndex === speedHeaderIndex)
            summonSpeedTest();
        else if (headerIndex === toggleHeaderIndex)
            toggleNetwork();
    }

    // Hand the sign-in page to the browser, preferring the address the portal
    // redirected the probe to. The panel stays open and re-probes on a short
    // cycle, so the notice clears itself once the sign-in lands rather than
    // waiting on NetworkManager's next scheduled check.
    function openRegistration() {
        if (!canSignIn)
            return ;

        Quickshell.execDetached(Model.registrationCommand(portalUrl));
        signInChecks = 4;
        signInLaunched = true;
    }

    // Returns whether a probe actually started, so a caller spending a limited
    // budget of re-checks does not spend one on a no-op. `kind` is read rather
    // than `linkUp` because this also runs from connectionKey's change handler,
    // where a property one derivation further out still holds its old value.
    function probePortal() {
        if (!pollDetails || kind === "disconnected" || backend.portalProbeRunning)
            return false;

        portalProbeEpoch = connectionEpoch;
        backend.startPortalProbe();
        return true;
    }

    function updatePortal(raw) {
        var next = Model.parsePortalProbe(raw);
        // No verdict means the probe could not run at all (no curl, say). The
        // last answer stands rather than flapping the panel back to unknown.
        if (next.state === "" || portalProbeEpoch !== connectionEpoch)
            return ;

        portalVerdict = next.state;
        portalUrl = next.url;
        // Only a clean answer ends the re-check run. A portal that swallows
        // traffic instead of redirecting reads as "offline", and stopping on
        // that would abandon the user mid sign-in -- which is the one moment
        // the fast cycle exists for.
        if (next.state === "online") {
            signInChecks = 0;
            signInLaunched = false;
        }
        // NetworkManager's answer may be minutes old -- a sign-in that just
        // landed in the browser is exactly when it is most out of date. Make it
        // look again rather than leaving the panel to arbitrate between two
        // sources that no longer agree. Compared against the fresh verdict in
        // hand, not the derived property, which has not caught up yet.
        if (next.state !== nmInternetStatus && nmInternetStatus !== "unknown" && networking.checkConnectivity)
            networking.checkConnectivity();

    }

    function setHeaderCursor(index) {
        cursorActive = true;
        focusSection = "header";
        headerIndex = index;
    }

    function selectDnsByDelta(delta) {
        dnsIndex = Math.max(0, Math.min(dnsProviders.length - 1, dnsIndex + delta));
    }

    function activateDns() {
        if (dnsIndex < 0 || dnsIndex >= dnsProviders.length)
            return ;

        setDns(dnsProviders[dnsIndex]);
    }

    function selectBandByDelta(delta) {
        bandIndex = Math.max(0, Math.min(bandAvailable.length - 1, bandIndex + delta));
    }

    function activateBand() {
        if (bandAutoFocused) {
            toggleBandAuto();
            return ;
        }
        if (bandIndex < 0 || bandIndex >= bandAvailable.length)
            return ;

        setBand(bandAvailable[bandIndex]);
    }

    // Switching Automatic off has to commit to something, so it pins whatever
    // band the radio already landed on -- the reading the pills are showing.
    function toggleBandAuto() {
        if (bandSelected !== "auto") {
            setBand("auto");
            return ;
        }
        if (bandCurrent === "")
            return ;

        setBand(bandCurrent);
    }

    // Park the cursor on the pinned band, so opening the panel highlights the
    // pill the user would expect. Under Automatic there are no pills, so the
    // cursor belongs on the switch.
    function syncBandIndex() {
        var idx = bandAvailable.indexOf(bandSelected);
        bandIndex = idx >= 0 ? idx : 0;
        bandAutoFocused = !bandPillsVisible;
    }

    function bandLabel(band) {
        return Model.bandLabel(band);
    }

    function bandTooltip(band) {
        return Model.bandTooltip(band);
    }

    function setScannerEnabled(enabled) {
        var nextDevice = opened ? wifiDevice : null;
        if (scannerDevice && scannerDevice !== nextDevice)
            scannerDevice.scannerEnabled = false;

        scannerDevice = nextDevice;
        if (scannerDevice)
            scannerDevice.scannerEnabled = enabled;

    }

    function selectByDelta(delta) {
        if (busy)
            return ;

        if (wifiNetworks.length === 0) {
            selectedIndex = -1;
            return ;
        }
        if (selectedIndex < 0)
            selectedIndex = delta > 0 ? 0 : wifiNetworks.length - 1;
        else
            selectedIndex = Math.max(0, Math.min(wifiNetworks.length - 1, selectedIndex + delta));
        wifiActionFocused = false;
    }

    // Any saved network can be forgotten, including the one in use and the open
    // ones. Forgetting was previously reachable only for protected networks that
    // were not connected, which left exactly the café and hotel networks -- the
    // ones worth removing -- stuck in the saved list for good.
    function canForgetNetwork(net) {
        return !!(net && net.known);
    }

    // `x` on the highlighted row, without stepping into its end slot first.
    // Same key the bluetooth panel uses to drop a device.
    function forgetSelected() {
        if (busy || focusSection !== "wifi" || selectedIndex < 0 || selectedIndex >= wifiNetworks.length)
            return ;

        var net = wifiNetworks[selectedIndex];
        if (canForgetNetwork(net))
            requestForget(net);

    }

    function canShareNetwork(net) {
        if (!net || !net.connected)
            return false;

        return net.security !== WifiSecurityType.Wpa2Eap && net.security !== WifiSecurityType.WpaEap;
    }

    function selectWifiActionByDelta(delta) {
        if (busy)
            return ;

        if (selectedIndex < 0 || selectedIndex >= wifiNetworks.length)
            return ;

        if (!canForgetNetwork(wifiNetworks[selectedIndex])) {
            wifiActionFocused = false;
            return ;
        }
        if (delta > 0)
            wifiActionFocused = true;
        else if (delta < 0)
            wifiActionFocused = false;
    }

    // Enter/Space on the highlighted row. Mirrors row-click semantics:
    // connected → disconnect, protected-unknown → password prompt,
    // open/known → connect.
    function activateSelected() {
        if (busy || selectedIndex < 0 || selectedIndex >= wifiNetworks.length)
            return ;

        var net = wifiNetworks[selectedIndex];
        if (!net)
            return ;

        if (wifiActionFocused && canForgetNetwork(net)) {
            requestForget(net);
            return ;
        }
        // Only act on a row that still resolves. disconnect() falls back to
        // connectedWifiNetwork when handed null, so a row left stale by scan churn
        // would otherwise tear down whatever is connected now instead.
        if (net.connected) {
            disconnectRow(net.ssid);
            return ;
        }
        if (isProtected(net.security) && !net.known) {
            openPasswordPrompt(net.ssid);
            return ;
        }
        connectKnown(net.ssid);
    }

    function copyToClipboard(value) {
        if (!value || !root.bar)
            return ;

        Quickshell.execDetached(["bash", "-c", "printf %s " + Util.shellQuote(value) + " | wl-copy"]);
    }

    // The share card is its own panel plugin (omarchy.wifiqr) so a replacement
    // design can take it over; summon() routes to whichever implementation is
    // enabled. The panel's own button pins the interface it is showing. The
    // IPC route forces self-detection instead: details polling stops while the
    // panel is closed, so its cached interface can be stale.
    function summonWifiQr(forceDetect) {
        controller.hide();
        cancelPasswordPrompt();
        var payload = {
        };
        if (!forceDetect && info.type === "wifi" && info.iface) {
            payload.iface = info.iface;
            if (info.ssid)
                payload.ssid = info.ssid;

        }
        bar.shell.summon("omarchy.wifiqr", JSON.stringify(payload));
    }

    function refresh(scanWifi) {
        if (scanWifi === undefined)
            scanWifi = false;

        if (pollDetails) {
            backend.fetchDetails();
            backend.fetchDns();
            backend.fetchBand();
        }
        // Every "look again" path lands here, the r key included, so a stale
        // sign-in verdict is always one keystroke from being re-checked.
        probePortal();
        // A closed panel has no nearby-network list to fill, and bare refresh()
        // reaches here from action completion, timeouts and construction.
        if (opened && wifiDevice) {
            if (scanWifi) {
                scanPending = true;
                setScannerEnabled(false);
                backend.startScan();
            } else {
                setScannerEnabled(true);
            }
        }
        syncWifiNetworks();
    }

    function formatHeaderSpeed(mbps) {
        return Model.formatHeaderSpeed(mbps);
    }

    function formatHeaderFreq(mhz) {
        return Model.formatHeaderFreq(mhz);
    }

    function headerDetail() {
        return Model.headerDetail(info);
    }

    function updateDetails(raw) {
        var next = Model.parseKeyValue(raw);
        // A band change tears the link down and brings it back, and the status
        // command reports nothing at all while there is no route. Publishing that
        // would blank every stat and unmount the whole section mid-toggle, so the
        // last good sample stands until the reconnect settles. A real disconnect is
        // still reported, because nothing is in flight then.
        if (bandBusy && !next.iface)
            return ;

        info = next;
        updateThroughput(next);
        updatePingLatency(next);
    }

    function updateThroughput(next) {
        var state = Model.throughputState({
            "prevIface": prevIface,
            "prevRxBytes": prevRxBytes,
            "prevTxBytes": prevTxBytes,
            "prevSampleTime": prevSampleTime,
            "downloadRate": downloadRate,
            "uploadRate": uploadRate
        }, next, Date.now() / 1000);
        prevIface = state.prevIface;
        prevRxBytes = state.prevRxBytes;
        prevTxBytes = state.prevTxBytes;
        prevSampleTime = state.prevSampleTime;
        downloadRate = state.downloadRate;
        uploadRate = state.uploadRate;
    }

    function updatePingLatency(next) {
        var state = Model.pingLatencyState({
            "pingIface": pingIface,
            "routerPingSamples": routerPingSamples,
            "internetPingSamples": internetPingSamples
        }, next, pingHistoryWindow, pingAverageWindow);
        pingIface = state.pingIface;
        routerPingSamples = state.routerPingSamples;
        internetPingSamples = state.internetPingSamples;
        routerPingLatency = state.routerPingLatency;
        internetPingLatency = state.internetPingLatency;
        internetPingPacketLoss = state.internetPingPacketLoss;
    }

    function formatBytes(bytes) {
        return Model.formatBytes(bytes);
    }

    function formatRate(bytesPerSec) {
        return Model.formatRate(bytesPerSec);
    }

    function formatPingLatency(ms) {
        return Model.formatPingLatency(ms, hasInternetPing);
    }

    function formatPacketLoss(percent) {
        return Model.formatPacketLoss(percent, hasInternetPing);
    }

    // Prefer a connected device: a machine can expose several NICs of the
    // same type (e.g. an idle onboard port alongside the active adapter),
    // and the first-enumerated one may be carrierless.
    function findDevice(type) {
        var devices = networkDevices || [];
        var fallback = null;
        for (var i = 0; i < devices.length; i++) {
            var device = devices[i];
            if (!device || device.type !== type)
                continue;

            if (device.connected)
                return device;

            if (!fallback)
                fallback = device;

        }
        return fallback;
    }

    function findConnectedWifiNetwork() {
        var networks = wifiNetworkObjects || [];
        for (var i = 0; i < networks.length; i++) {
            if (networks[i] && networks[i].connected)
                return networks[i];

        }
        return null;
    }

    function syncWifiNetworks() {
        var networks = wifiNetworkObjects || [];
        for (var i = 0; i < networks.length; i++) {
            var network = networks[i];
            if (!network)
                continue;

            checkActionCompletion(network);
        }
        settleNewProfiles();
        // A connect that outlived actionTimeout can still land, and the prompt
        // it was typed into has nothing left to ask.
        var prompted = passwordSsid !== "" ? networkForSsid(passwordSsid) : null;
        if (prompted && prompted.connected)
            cancelPasswordPrompt();

        wifiStationAvailable = !!wifiDevice;
    }

    // Only recorded once the scan has settled: capturing mid-scan would bank the
    // half-filled height this reserve exists to paper over.
    function captureWifiListReserve() {
        // An open passphrase prompt inflates the list; banking that height would
        // reserve room for a prompt the next open does not show.
        if (!opened || scanPending || !wifiStationAvailable || passwordSsid !== "")
            return ;

        var settled = Math.min(networkList.contentHeight, wifiListCap);
        if (settled > 0)
            wifiListReserve = settled;

    }

    function wifiSectionTitle(index) {
        return Model.wifiSectionTitle(wifiNetworks, index);
    }

    function wifiIconFor(strength) {
        return Model.wifiIconFor(strength);
    }

    function updateDns(raw) {
        var value = String(raw || "").trim();
        dnsProvider = value || "DHCP";
    }

    function updateBand(raw) {
        var status = Model.parseBandStatus(raw);
        // Mid-reconnect there is no connected station, so the command reports
        // nothing. Publishing that would empty the option list and unmount the
        // section on every toggle -- same guard as updateDetails.
        if (bandBusy && status.available.length === 0)
            return ;

        bandCurrent = status.band;
        bandSelected = status.selected;
        bandAvailable = status.available;
    }

    // Pinning a band reassociates, but the panel deliberately stays open: the
    // reconnect is the thing you want to watch, and the details rows above
    // report it as it happens.
    function setBand(band) {
        if (!band || backend.actionRunning)
            return ;

        root.pendingBand = band;
        backend.runAction(["omarchy-network-band", band]);
    }

    // The speed test is its own panel plugin (omarchy.speedtest) so a
    // replacement design can take it over; summon() routes to whichever
    // implementation is enabled. The payload names the connection when this
    // panel knows it; the plugin looks it up itself otherwise.
    function summonSpeedTest() {
        controller.hide();
        cancelPasswordPrompt();
        var connection = "";
        if (info.type === "wifi")
            connection = info.ssid || "Wi-Fi";
        else if (info.type === "ethernet")
            connection = "Ethernet";
        bar.shell.summon("omarchy.speedtest", connection ? JSON.stringify({
            "connection": connection
        }) : "{}");
    }

    function dnsCommand(provider) {
        var command = "omarchy-dns";
        if (provider)
            command += " " + Util.shellQuote(provider);

        return command;
    }

    function setDns(provider) {
        if (!root.bar || !provider || backend.actionRunning)
            return ;

        if (provider === "Custom") {
            var launcher = "omarchy-launch-floating-terminal-with-presentation";
            root.bar.run(launcher + " " + Util.shellQuote(root.dnsCommand(provider)));
            root.close();
            return ;
        }
        root.pendingDnsProvider = provider;
        backend.runAction(["bash", "-c", root.dnsCommand(provider)]);
        root.close();
    }

    function isProtected(security) {
        return Model.isProtected(security, WifiSecurityType.Open, WifiSecurityType.Owe);
    }

    function openPasswordPrompt(ssid) {
        if (passwordSsid !== ssid) {
            passwordText = "";
            identityText = "";
        }
        // The prompt first: holdPlace re-sorts the list, and the re-sort is what
        // moves the cursor onto the prompted row -- only once it can see it.
        passwordSsid = ssid;
        holdPlace(ssid);
    }

    // Whether anything is still attempting something on `ssid`.
    function holdingPlace(ssid) {
        if (actionKind !== "" && actionSsid === ssid)
            return true;

        if (passwordSsid !== "" && passwordSsid === ssid)
            return true;

        if (has(newProfiles, ssid))
            return true;

        var network = networkForSsid(ssid);
        return !!network && network.stateChanging;
    }

    // A row already held keeps the place it took first, so a prompt that turns
    // into a connect, or a failed connect that reopens the prompt, never
    // re-reads keys NetworkManager has rewritten in between. `place` defaults
    // to where the row sits now.
    function holdPlace(ssid, place) {
        if (has(heldPlaces, ssid))
            return ;

        var index = wifiIndexForSsid(ssid);
        if (!place && index < 0)
            return ;

        heldPlaces = withKey(heldPlaces, ssid, place || wifiNetworks[index].place);
    }

    // Lets go of every row nothing is attempting anything on. Run whenever one
    // of holdingPlace's inputs changes; a hold that lets go is gone, so a later
    // attempt on the same network takes a fresh place.
    function releasePlaces() {
        var held = ssidMap();
        var released = false;
        for (var ssid in heldPlaces) {
            if (holdingPlace(ssid))
                held[ssid] = heldPlaces[ssid];
            else
                released = true;
        }
        if (released)
            heldPlaces = held;

    }

    // NetworkManager moves rows on its own too: a connect from another tool,
    // autoconnect, or the network it drops when the panel joins another one.
    // Such a row keeps the place it had just before NetworkManager reported it
    // connecting or disconnecting. A row only turning saved is not held: that
    // is mostly Quickshell linking an existing profile as the network comes
    // into range, which is no attempt at all.
    function noteWifiTransitions() {
        var seen = ssidMap();
        var kept = null;
        for (var i = 0; i < wifiRows.length; i++) {
            var row = wifiRows[i];
            var before = has(lastWifiRows, row.ssid) ? lastWifiRows[row.ssid] : null;
            seen[row.ssid] = row;
            // A profile that connected even once is the user's to keep, however
            // briefly it lasted: settled here, on every update, rather than on
            // the deferred sync that could see it already dropped again.
            if (row.connected && has(newProfiles, row.ssid))
                kept = withoutKey(kept || newProfiles, row.ssid);

            if (before && row.stateChanging && !before.stateChanging)
                holdPlace(row.ssid, Model.wifiPlace(before));

        }
        lastWifiRows = seen;
        if (kept)
            newProfiles = kept;

        releasePlaces();
    }

    // Moves each attempt on a new network along once it is over. Connected
    // keeps the profile; anything else deletes the one the attempt saved, and
    // only that one. WifiNetwork.forget() would take every profile of the SSID,
    // including one of the user's that finished loading mid-attempt, so this
    // deletes only profiles that were not there when the attempt began and
    // have never once come up.
    function settleNewProfiles() {
        var next = ssidMap();
        var doomed = [];
        var changed = false;
        for (var ssid in newProfiles) {
            var entry = newProfiles[ssid];
            var network = networkForSsid(ssid);
            // Out of the scan -- closing the panel turns the scanner off --
            // is not the end of the attempt; pick it up when it is back.
            if (!network) {
                next[ssid] = entry;
                continue;
            }
            if (network.connected) {
                changed = true;
                continue;
            }
            var settings = network.nmSettings || [];
            var leftover = [];
            for (var i = 0; i < settings.length; i++) {
                var profile = settings[i];
                if (entry.stage === "discarding" ? has(entry.doomed, profile.uuid) : !has(entry.existing, profile.uuid) && !everActivated(profile))
                    leftover.push(profile);

            }
            var trying = (actionKind !== "" && actionSsid === ssid) || network.stateChanging;
            if (entry.stage === "trying" && trying) {
                next[ssid] = entry;
                continue;
            }
            changed = changed || entry.stage === "trying" || leftover.length === 0;
            // Nothing of the attempt's left to delete, or its deletion landed.
            if (leftover.length === 0)
                continue;

            if (entry.stage === "trying") {
                var marked = ssidMap();
                for (var j = 0; j < leftover.length; j++) {
                    marked[leftover[j].uuid] = true;
                    doomed.push(leftover[j]);
                }
                entry = {
                    "stage": "discarding",
                    "existing": entry.existing,
                    "doomed": marked
                };
            }
            next[ssid] = entry;
        }
        if (changed)
            newProfiles = next;

        if (doomed.length > 0)
            backend.restartDiscardTimeout();

        for (var k = 0; k < doomed.length; k++)
            doomed[k].forget();
    }

    // NetworkManager reports when a profile last came all the way up. One that
    // ever did has carried a real connection and is never the panel's to
    // delete.
    function everActivated(profile) {
        var settings = profile.read();
        var connection = settings ? settings.connection : null;
        return !!connection && Number(connection.timestamp || 0) > 0;
    }

    function profileUuids(network) {
        var uuids = ssidMap();
        var settings = network.nmSettings || [];
        for (var i = 0; i < settings.length; i++)
            uuids[settings[i].uuid] = true;
        return uuids;
    }

    // SSIDs are arbitrary text, so the maps keyed by them have no prototype --
    // "constructor" or "__proto__" is just another network name -- and are
    // only ever read through has().
    function ssidMap() {
        return Object.create(null);
    }

    function has(map, key) {
        return Object.prototype.hasOwnProperty.call(map, key);
    }

    function withKey(map, key, value) {
        var next = ssidMap();
        for (var existing in map)
            next[existing] = map[existing];
        next[key] = value;
        return next;
    }

    function withoutKey(map, key) {
        var next = ssidMap();
        for (var existing in map) {
            if (existing !== key)
                next[existing] = map[existing];

        }
        return next;
    }

    function networkForSsid(ssid) {
        var networks = wifiNetworkObjects || [];
        for (var i = 0; i < networks.length; i++) {
            if (networks[i] && networks[i].name === ssid)
                return networks[i];

        }
        return null;
    }

    // Brings the list's model in line with wifiNetworks by moving, inserting
    // and removing entries by key -- unique, as Quickshell lists one network
    // per non-empty SSID. ListView rebuilds every delegate when handed a new
    // array, which replayed every row's animations each time a scan nudged a
    // signal reading; patched in place, a row lives as long as its network does.
    // Section headers are entries of their own rather than part of the row
    // below them: a header that hopped from one row to another resized both,
    // and a row resizing above the visible window shifted everything in it.
    // As entries, a re-sort above the window is a plain move or insert, which
    // ListView absorbs without moving what is on screen.
    function syncWifiListModel() {
        var rows = wifiStationAvailable ? wifiNetworks : [];
        var entries = [];
        for (var r = 0; r < rows.length; r++) {
            var title = wifiSectionTitle(r);
            if (title !== "")
                entries.push({
                "key": "header:" + title,
                "ssid": "",
                "header": title
            });

            entries.push({
                "key": "network:" + rows[r].ssid,
                "ssid": rows[r].ssid,
                "header": ""
            });
        }
        for (var i = 0; i < entries.length; i++) {
            var at = -1;
            for (var j = i; j < wifiListModel.count && at < 0; j++) {
                if (wifiListModel.get(j).key === entries[i].key)
                    at = j;

            }
            if (at < 0)
                wifiListModel.insert(i, entries[i]);
            else if (at !== i)
                wifiListModel.move(at, i, 1);
        }
        if (wifiListModel.count > entries.length)
            wifiListModel.remove(entries.length, wifiListModel.count - entries.length);

    }

    // Where the row for `ssid` sits in the list's model, headers included.
    function wifiListIndexForSsid(ssid) {
        var key = "network:" + ssid;
        for (var i = 0; i < wifiListModel.count; i++) {
            if (wifiListModel.get(i).key === key)
                return i;

        }
        return -1;
    }

    function syncSelectedSsid() {
        var net = selectedIndex >= 0 && selectedIndex < wifiNetworks.length ? wifiNetworks[selectedIndex] : null;
        selectedSsid = net ? net.ssid : "";
    }

    function wifiIndexForSsid(ssid) {
        for (var i = 0; i < wifiNetworks.length; i++) {
            if (wifiNetworks[i] && wifiNetworks[i].ssid === ssid)
                return i;

        }
        return -1;
    }

    function runNetworkAction(kind, network, callback) {
        if (actionKind !== "" || !network)
            return ;

        var ssid = network.name || "";
        // A retry the instant a failed attempt's profile is being deleted
        // would activate a profile that is about to vanish, and sit on
        // "Connecting…" until actionTimeout. The deletion takes milliseconds.
        if (kind === "connect" && has(newProfiles, ssid) && newProfiles[ssid].stage === "discarding")
            return ;

        holdPlace(ssid);
        actionSsid = ssid;
        actionKind = kind;
        // After the action is set: until then nothing marks the attempt as
        // still running, and a settle in between would drop it.
        if (kind === "connect" && !network.known && !has(newProfiles, ssid))
            newProfiles = withKey(newProfiles, ssid, {
            "stage": "trying",
            "existing": profileUuids(network),
            "doomed": ssidMap()
        });

        failureSsid = "";
        failureReason = "";
        // Safety net: if onExited never fires (process death, signal handler
        // throws, etc.), clear the busy state so the row doesn't get stuck on
        // "Connecting…" / "Disconnecting…" forever.
        backend.restartActionTimeout();
        callback(network);
    }

    function clearNetworkAction() {
        backend.stopActionTimeout();
        if (actionKind === "connect")
            passwordSsid = "";

        failureSsid = "";
        failureReason = "";
        actionSsid = "";
        actionKind = "";
        refresh();
    }

    function failNetworkAction(network, reason) {
        if (!network || actionKind === "" || actionSsid !== (network.name || ""))
            return ;

        backend.stopActionTimeout();
        failureSsid = actionSsid;
        failureReason = networkFailureReason(reason, isProtected(network.security));
        actionSsid = "";
        actionKind = "";
        refresh();
    }

    function networkFailureReason(reason, protectedNetwork) {
        return Model.networkFailureReason(reason, connectionFailReasons, protectedNetwork);
    }

    function shouldRepromptPassphrase(reason, isProtected) {
        return Model.shouldRepromptPassphrase(reason, isProtected, connectionFailReasons);
    }

    function checkActionCompletion(network) {
        if (!network || actionKind === "" || actionSsid !== (network.name || ""))
            return ;

        if (actionKind === "connect" && network.connected)
            clearNetworkAction();
        else if (actionKind === "disconnect" && !network.connected && !network.stateChanging)
            clearNetworkAction();
        else if (actionKind === "forget" && !network.known && !network.stateChanging)
            clearNetworkAction();
    }

    function connectKnown(ssid) {
        runNetworkAction("connect", networkForSsid(ssid), function(network) {
            network.connect();
        });
    }

    function connectWithPassphrase(ssid, passphrase) {
        runNetworkAction("connect", networkForSsid(ssid), function(network) {
            network.connectWithPsk(passphrase);
        });
    }

    function connectEnterprise(ssid, identity, passphrase) {
        runNetworkAction("connect", networkForSsid(ssid), function(network) {
            backend.runEnterpriseConnect(["bash", "-c", Model.enterpriseConnectScript, "nmcli-eap", ssid, identity], passphrase);
        });
    }

    function disconnect(network) {
        runNetworkAction("disconnect", network || connectedWifiNetwork, function(net) {
            net.disconnect();
        });
    }

    // Disconnect from a row's SSID. Rows are primitive snapshots that can outlive
    // their WifiNetwork, and disconnect()'s null fallback targets whatever is
    // connected now, so a stale row must do nothing rather than hit an unrelated
    // network. Callers that mean "drop the current connection" call disconnect().
    function disconnectRow(ssid) {
        var network = networkForSsid(ssid);
        if (network)
            disconnect(network);

    }

    function forget(net) {
        runNetworkAction("forget", net ? networkForSsid(net.ssid) : null, function(network) {
            network.forget();
        });
    }

    // Every path that means "forget this network" comes through here. The row
    // snapshot is only carried for its SSID -- forget() re-resolves the live
    // WifiNetwork at the moment the dialog is answered, so a scan landing
    // mid-question cannot redirect it onto a different network.
    function requestForget(net) {
        if (!canForgetNetwork(net))
            return ;

        root.forgetTarget = net;
        root.forgetConfirmOpen = true;
    }

    // Which button the confirmation is sitting on. Published so a test fixture
    // can assert that the destructive one is never the preselected one.
    function forgetConfirmSelection() {
        return forgetConfirm.selectedIndex;
    }

    function cancelForget() {
        root.forgetConfirmOpen = false;
        root.forgetTarget = null;
    }

    function confirmForget() {
        var net = root.forgetTarget;
        root.forgetConfirmOpen = false;
        root.forgetTarget = null;
        if (net)
            forget(net);

    }

    onBusyChanged: {
        if (busy && focusSection === "wifi") {
            focusSection = "dns";
            wifiActionFocused = false;
        }
        releasePlaces();
    }
    moduleName: "omarchy.network"
    ipcTarget: "omarchy.network"
    // manageIpc: false so this panel can own the single IpcHandler the target
    // permits — needed for the toggleNetwork method below.
    manageIpc: false
    onHeaderActionCountChanged: clampHeaderIndex()
    // Sign-in occupies index 0, so every other action shifts when it appears or
    // goes. Carry the cursor with the action it was on: clamping alone would
    // leave it on whichever action inherited the number, and Enter would fire
    // the wrong one.
    // No clamp here: `headerActionCount` still holds its previous value at this
    // point, and clamping against it would undo the shift. Its own change
    // handler clamps a moment later, once it has caught up.
    onCanSignInChanged: {
        if (focusSection === "header")
            headerIndex = Math.max(0, headerIndex + (canSignIn ? 1 : -1));

    }
    // Availability shifts as scans land, so the option list can shrink out from
    // under the cursor. Clamp the index and evacuate the section before it
    // disappears, or the panel is left highlighting nothing.
    onBandAvailableChanged: {
        if (bandIndex > bandAvailable.length - 1)
            bandIndex = Math.max(0, bandAvailable.length - 1);

    }
    onCanSelectBandChanged: {
        if (!canSelectBand && focusSection === "band") {
            focusSection = "dns";
            bandAutoFocused = true;
        }
    }
    // Collapsing the pills out from under the cursor would leave it pointing at
    // nothing, so send it up to the switch that is still on screen.
    onBandPillsVisibleChanged: {
        if (!bandPillsVisible)
            bandAutoFocused = true;

    }
    Component.onDestruction: {
        if (scannerDevice)
            scannerDevice.scannerEnabled = false;

    }
    // KeyboardPanel primes layer-shell focus whenever the panel opens. That's
    // what makes the SUPER+CTRL+W keybind land here with navigation ready.
    onOpenedChanged: {
        if (opened) {
            refresh(true);
            selectedIndex = wifiNetworks.length > 0 ? 0 : -1;
            syncSelectedSsid();
            wifiActionFocused = false;
            focusSection = wifiNetworks.length > 0 ? "wifi" : "dns";
            var idx = dnsProviders.indexOf(dnsProvider);
            dnsIndex = idx >= 0 ? idx : 0;
            syncBandIndex();
            cursorActive = false;
        } else {
            // Drop a restart armed by this open: without it a close/reopen inside
            // the 100ms window reuses the running timer and re-enables the scanner
            // almost immediately, undoing the deferral #6605 restored.
            backend.cancelScan();
            scanPending = false;
            // A question the panel is no longer showing must not survive to be
            // answered by the next open.
            cancelForget();
            // Reset throughput tracking so the next open doesn't compute a fake
            // rate from a sample taken minutes ago.
            prevSampleTime = 0;
            downloadRate = 0;
            uploadRate = 0;
            pingIface = "";
            routerPingSamples = [];
            internetPingSamples = [];
            routerPingLatency = -1;
            internetPingLatency = -1;
            internetPingPacketLoss = 0;
            setScannerEnabled(false);
        }
    }
    // The portal, or the absence of one, belonged to the network we just left.
    // `kind` reads fresh here because connectionKey is built from it; `linkUp`
    // would still describe the previous connection.
    onConnectionKeyChanged: {
        connectionEpoch++;
        portalVerdict = "";
        portalUrl = "";
        signInLaunched = false;
        signInChecks = 0;
        if (kind === "disconnected")
            return ;

        // A portal is indistinguishable from a half-finished DHCP lease for the
        // first seconds of a connection, so let it settle before asking, then
        // ask a few more times.
        signInChecks = 3;
        backend.restartPortalSettle();
        // NetworkManager's connectivity is machine-wide and up to
        // connectivity.interval seconds old, so the verdict the panel falls back
        // to meanwhile can still be describing the network we just left.
        if (networking.checkConnectivity)
            networking.checkConnectivity();

    }
    // When the passphrase prompt closes (Esc / Cancel / success) restore
    // focus to the keyCatcher so j/k/Enter resume working without a click.
    // The KeyboardPanel's focusTarget covers initial panel-open; this handles
    // the inline-editor case where focus was handed off to a child.
    onPasswordSsidChanged: {
        if (passwordSsid !== "" && opened)
            Qt.callLater(networkList.revealPasswordEditor);

        if (passwordSsid === "" && opened) {
            passwordText = "";
            Qt.callLater(function() {
                if (keyCatcher)
                    keyCatcher.forceActiveFocus();

            });
        }
        releasePlaces();
    }
    onNewProfilesChanged: releasePlaces()
    onWifiRowsChanged: noteWifiTransitions()
    onSelectedIndexChanged: syncSelectedSsid()
    // Keep the cursor on its network as scans re-sort the list, and clamp it
    // only once that network has left the scan.
    // If the list empties (station gone, e.g. wifi off), bounce the cursor
    // back to the DNS row so the panel doesn't end up with no cursor at all.
    onWifiNetworksChanged: {
        syncWifiListModel();
        // Defer completion until the backend's related properties settle. This
        // also covers networks outside ListView's instantiated delegates.
        Qt.callLater(root.syncWifiNetworks);
        if (wifiNetworks.length === 0) {
            selectedIndex = -1;
            wifiActionFocused = false;
            if (focusSection === "wifi")
                focusSection = "dns";

        } else if (passwordSsid !== "") {
            var passwordIndex = wifiIndexForSsid(passwordSsid);
            if (passwordIndex >= 0) {
                selectedIndex = passwordIndex;
                focusSection = "wifi";
            }
        } else {
            var followed = selectedSsid !== "" ? wifiIndexForSsid(selectedSsid) : -1;
            if (followed >= 0) {
                followingSelection = true;
                selectedIndex = followed;
                followingSelection = false;
            } else if (selectedIndex >= wifiNetworks.length)
                selectedIndex = wifiNetworks.length - 1;
            else if (selectedIndex < 0 && opened)
                selectedIndex = 0;
        }
        // A clamp that left the number alone still put the cursor on another
        // network, which no change signal reports.
        syncSelectedSsid();
        if (selectedIndex < 0 || selectedIndex >= wifiNetworks.length || !canForgetNetwork(wifiNetworks[selectedIndex]))
            wifiActionFocused = false;

    }
    onWifiStationAvailableChanged: syncWifiListModel()
    onWifiDeviceChanged: {
        setScannerEnabled(true);
        syncWifiNetworks();
    }
    onWifiNetworkObjectsChanged: syncWifiNetworks()
    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight
    Component.onCompleted: refresh()


    // Processes, polls, timeouts and the IPC target (NetworkBackend.qml).
    NetworkBackend {
        id: backend

        panel: root
    }

    // The entries the list shows -- section headers and rows by SSID; see
    // syncWifiListModel.
    ListModel {
        id: wifiListModel
    }

    Component {
        id: registrationIcon

        Item {
            OpticalGlyph {
                anchors.fill: parent
                text: root.icon
                color: root.bar.foreground
                fontFamily: root.bar.fontFamily
                fontSize: Style.bar.iconFont
                centerPaintedVertically: true
            }

            Text {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                text: "!"
                color: root.bar.urgent
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
            }

        }

    }

    BarIconButton {
        // open() is enough: onOpenedChanged runs refresh(true), which defers the
        // PHY scan past the first frame. The bare refresh() that used to follow
        // took the no-scan branch and set scannerEnabled synchronously, undoing
        // that deferral and stalling the open on NetworkManager's AP flood.

        id: button

        anchors.fill: parent
        bar: root.bar
        text: root.icon
        active: root.signInUrgent
        iconComponent: root.signInUrgent ? registrationIcon : null
        tooltipText: {
            const trouble = Model.barTroubleHint(root.internetStatus);
            if (root.linkUp && trouble !== "") {
                const name = root.info.ssid || (root.connectedWifiNetwork ? root.connectedWifiNetwork.name : (root.kind === "ethernet" ? "Ethernet" : "Wi-Fi"));
                return name + " · " + trouble;
            }
            if (root.kind === "ethernet")
                return "Ethernet";

            if (root.kind === "wifi")
                return (root.info.ssid || "Wi-Fi") + " · " + root.signalStrength + "%";

            return "Offline";
        }
        iconOffsetX: -Style.space(1)
        onPressed: function(b) {
            if (root.opened)
                root.close();
            else
                root.open();
        }
    }

    // Keyboard-driven panel anchored to the bar widget icon. The shared
    // KeyboardPanel handles the layer-shell PanelWindow scaffolding
    // (focus priming on open, screen binding, anchored-to-icon positioning,
    // outside-click via an overlay MouseArea + Region mask that lets the bar
    // remain clickable, fade animation, popout coordination). What stays
    // here is the wifi-specific UI inside.
    KeyboardPanel {
        id: panel

        anchorItem: button
        owner: root
        bar: root.bar
        open: root.opened
        focusTarget: keyCatcher
        contentWidth: panel.fittedContentWidth(Style.space(380))
        contentHeight: panel.fittedContentHeight(column.implicitHeight)

        // Catches all unhandled keys for keyboard navigation. AfterItem priority
        // lets the passphrase TextField (a child via focus chain) get its keys
        // first; only events the focused subtree ignores bubble back here.
        NetworkKeyCatcher {
            id: keyCatcher

            panel: root
            confirm: forgetConfirm
            anchors.fill: parent

            Column {
                id: column

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: Style.space(12)

                NetworkHero {
                    panel: root
                }

                // A portal is the one thing standing between the user and a
                // working connection, so it gets a labelled target rather than
                // a glyph in the action row -- unlabelled, a held connection
                // just reads as "connected" with nothing to do about it. Same
                // header index as the glyph form, so j/k/Enter reach whichever
                // one is on screen.
                Button {
                    id: signInBanner

                    visible: root.signInUrgent
                    width: parent.width
                    leftAlign: true
                    iconText: "󰖟"
                    text: Model.signInLabel(root.internetStatus, root.signInChecking)
                    // Urgent at rest as well as lit: the notice above it is the
                    // alarm, and this is the same thought in a pressable form.
                    foreground: root.bar.urgent
                    accent: root.bar.urgent
                    fontFamily: root.bar.fontFamily
                    hasCursor: root.registerHeaderHasCursor
                    onHovered: function(on) {
                        if (on)
                            root.setHeaderCursor(root.registerHeaderIndex);

                    }
                    onClicked: root.openRegistration()
                }

                // Connection details: transfer metrics first, then IP/Gateway.
                ConnectionDetails {
                    panel: root
                }

                // Wi-Fi band selection. Only on Wi-Fi, and only when the network answers
                // on more than one band -- a single-band AP has nothing to toggle.
                PanelSeparator {
                    visible: root.canSelectBand
                    foreground: root.bar.foreground
                }

                BandSelector {
                    panel: root
                }

                // DNS provider selection.
                PanelSeparator {
                    foreground: root.bar.foreground
                }

                DnsSelector {
                    panel: root
                }

                // Wi-Fi networks (only if a Wi-Fi station is available).
                PanelSeparator {
                    visible: root.wifiStationAvailable
                    foreground: root.bar.foreground
                }

                PanelSectionHeader {
                    id: scanHeader

                    visible: root.scanHeaderShown
                    text: "SCANNING WI-FI…"
                    foreground: root.bar.foreground
                    fontFamily: root.bar.fontFamily
                }

                // Scrollable network list — cap the height so a busy neighbourhood
                // doesn't push the panel off-screen. ListView (vs Repeater+Column)
                // gives us positionViewAtIndex for free, which is what keeps the
                // keyboard-selected row scrolled into view as j/k walk past the
                // visible window.
                NetworkList {
                    id: networkList

                    panel: root
                    entries: wifiListModel
                    scanHeaderSpace: scanHeader.implicitHeight + column.spacing
                }

            }

            // Guards the one destructive action in this panel. Sibling of the
            // content column inside the key catcher, so z alone lifts it; the
            // catcher's handlers above route keys into it while it is open.
            ConfirmDialog {
                id: forgetConfirm

                anchors.fill: parent
                z: 10
                opened: root.forgetConfirmOpen
                message: "Forget Wi-Fi network " + ((root.forgetTarget && root.forgetTarget.ssid) || "this network") + "?"
                confirmText: "Forget"
                background: Color.panels.background
                foreground: Color.panels.text
                scrim: Util.alpha(Color.panels.background, 0.7)
                fontFamily: root.bar.fontFamily
                onCanceled: root.cancelForget()
                onConfirmed: root.confirmForget()
            }

        }

    }

}
