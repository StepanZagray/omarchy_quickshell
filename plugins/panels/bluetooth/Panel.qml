import "Model.js" as Model
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import qs.Commons
import qs.Ui

Panel {
    id: root

    // Address -> "connecting" | "disconnecting" | "forgetting".
    // The actual Bluetooth sequencing lives in bin/omarchy-bluetooth-device;
    // this map only keeps the panel responsive while BlueZ catches up.
    property var pendingActions: ({
    })
    // Injection seam. tests/fixtures/panels/bluetooth.qml supplies an in-memory adapter and device
    // list so the panel's own actions can be exercised without a radio;
    // production leaves this on the real Bluetooth singleton.
    property var bluetooth: Bluetooth
    readonly property var adapter: bluetooth.defaultAdapter
    // True while this instance owes BlueZ a StopDiscovery: set when it starts
    // discovery (or opens onto a session already running) and cleared once
    // discovery is confirmed down after close. Ownership, not state — BlueZ's
    // Discovering property also reflects sessions other clients hold, which are
    // never this panel's to stop.
    property bool owesDiscoveryStop: false
    readonly property var devices: bluetooth.devices ? bluetooth.devices.values : []
    readonly property var pipewireNodes: Pipewire.nodes ? Pipewire.nodes.values : []
    property var pendingAudioOutputDevice: null
    property int pendingAudioOutputAttempts: 0
    readonly property var deviceGroups: Model.deviceLists(devices)
    readonly property var connectedDevices: deviceGroups.connected || []
    readonly property var knownDevices: deviceGroups.known || []
    readonly property var discoveredDevices: deviceGroups.discovered || []
    readonly property string icon: {
        if (!adapter)
            return "";

        if (!adapter.enabled)
            return "󰂲";

        if (connectedDevices.length > 0)
            return "󰂱";

        return "󰂯";
    }
    readonly property bool rotatingPhrases: adapter && adapter.enabled
    readonly property string heroStatusText: {
        if (!adapter)
            return "No adapter";

        if (!adapter.enabled)
            return "Turned Off";

        return hero.phrase;
    }
    // What the list area says when there is nothing to list.
    readonly property bool listEmpty: connectedDevices.length === 0 && scrollRows.length === 0
    readonly property string emptyStateText: {
        if (!adapter)
            return "No Bluetooth adapter";

        if (!adapter.enabled)
            return "Turn Bluetooth on to scan";

        return "Scanning for devices…";
    }
    // Single cursor model shared by keyboard and mouse. Sections:
    //   "connected"  — currently connected devices; Enter disconnects.
    //   "known"      — remembered devices; Enter connects.
    //   "discovered" — unremembered devices visible while scanning; Enter connects.
    // Visuals always come from ListItem (hasCursor / current),
    // never from containsMouse. Mouse hover updates root cursor state too,
    // guaranteeing one highlight on screen.
    property string focusSection: "connected"
    property int selectedIndex: 0
    property bool actionFocused: false
    property bool cursorActive: false
    // Forgetting a device tears up its BlueZ pairing record, so every route to
    // it stops here first. Only the address and label are held while the
    // question is up -- this panel's rule is that nothing outlives a row
    // holding a Device wrapper, so the backend object is resolved again when
    // the answer arrives.
    property bool forgetConfirmOpen: false
    property string forgetAddress: ""
    property string forgetLabel: ""
    // Stable identity for the focused device. Devices move between sections as
    // they connect, disconnect, pair, or get forgotten, so follow the BlueZ
    // address across section changes instead of preserving a stale row index.
    property string focusedDeviceAddress: ""
    property bool cursorResyncing: false
    property bool rowModelsReady: false
    // "header" is a virtual section for the hero Bluetooth on/off toggle; it
    // sits above the device sections so the adapter can be toggled by keyboard
    // even when it is off and no device rows exist.
    // ConfirmDialog's implicitHeight already carries its own margin.
    readonly property real forgetDialogHeight: forgetConfirmOpen ? confirmCardHeight() : 0
    readonly property bool headerHasCursor: cursorActive && focusSection === "header"
    readonly property string toggleHint: root.adapter && root.adapter.enabled ? "Turn Bluetooth off" : "Turn Bluetooth on"
    readonly property var visibleSections: {
        return Model.visibleSections(deviceGroups, adapter && adapter.discovering);
    }
    // The scrollable half of the panel — remembered devices, then whatever the
    // scan turned up — flattened into one model so a ListView can own the
    // viewport. Each entry carries the section it came from, which is what lets
    // the delegate and the cursor keep working in section-relative terms.
    readonly property var scrollRows: {
        var rows = [];
        for (var k = 0; k < knownDevices.length; k++) rows.push({
            "dev": Model.deviceRow(knownDevices[k]),
            "section": "known",
            "indexInSection": k
        })
        if (sectionVisible("discovered"))
            for (var d = 0; d < discoveredDevices.length; d++) rows.push({
            "dev": Model.deviceRow(discoveredDevices[d]),
            "section": "discovered",
            "indexInSection": d
        });

        return rows;
    }
    // Connected devices render above the scroll area; same primitives-only
    // projection so those delegates never hold Device QObject wrappers either.
    readonly property var connectedRows: {
        var rows = [];
        for (var i = 0; i < connectedDevices.length; i++) rows.push(Model.deviceRow(connectedDevices[i]))
        return rows;
    }
    // Flat position of the keyboard cursor, or -1 while it sits on the hero or
    // in the connected list (both of which live outside the scroll area).
    readonly property int scrollRowIndex: {
        if (focusSection !== "known" && focusSection !== "discovered")
            return -1;

        for (var i = 0; i < scrollRows.length; i++) if (scrollRows[i].section === focusSection && scrollRows[i].indexInSection === selectedIndex) {
            return i;
        }
        return -1;
    }

    function deviceLabel(device) {
        return Model.deviceLabel(device);
    }

    // Flat ListModel roles for one row. Primitives only (see Model.deviceRow):
    // the row's volatile fields are rewritten in place by syncRowModel, so a
    // battery tick or state change updates the existing delegate instead of
    // rebuilding the list.
    function rowRoles(dev, section, indexInSection, sectionTitle) {
        return {
            "address": dev.address,
            "name": dev.name,
            "deviceName": dev.deviceName,
            "connected": dev.connected,
            "state": dev.state,
            "batteryAvailable": dev.batteryAvailable,
            "battery": dev.battery,
            "pairing": dev.pairing,
            "section": section,
            "indexInSection": indexInSection,
            "sectionTitle": sectionTitle
        };
    }

    // Keyed diff of a row array into a persistent ListModel: remove, move,
    // insert and setProperty only what changed, so delegates (and the
    // ListView's scroll position and current row) survive every update and
    // add/move/displaced transitions have real model operations to animate.
    function syncRowModel(model, rows, scrolled) {
        var wanted = [];
        var seen = ({
        });
        for (var i = 0; i < rows.length; i++) {
            var dev = scrolled ? rows[i].dev : rows[i];
            if (!dev || !dev.address || seen[dev.address])
                continue;

            seen[dev.address] = true;
            var section = scrolled ? rows[i].section : "connected";
            var prev = wanted.length > 0 ? wanted[wanted.length - 1] : null;
            var title = scrolled && (!prev || prev.section !== section) ? (section === "known" ? "PAIRED" : "AVAILABLE") : "";
            wanted.push(rowRoles(dev, section, scrolled ? rows[i].indexInSection : i, title));
        }
        // Update surviving rows first. A row that becomes (or stops being) the
        // head of its section changes height here, before any remove/insert
        // starts a displaced transition: a height change landing mid-transition
        // left the next row parked over it at the stale target.
        var wantedAt = ({
        });
        for (var w = 0; w < wanted.length; w++) wantedAt[wanted[w].address] = wanted[w]
        for (var u = 0; u < model.count; u++) {
            var live = model.get(u);
            var next = wantedAt[live.address];
            if (!next)
                continue;

            for (var role in next) {
                if (live[role] !== next[role])
                    model.setProperty(u, role, next[role]);

            }
        }
        for (var r = model.count - 1; r >= 0; r--) {
            if (!seen[model.get(r).address])
                model.remove(r, 1);

        }
        for (var k = 0; k < wanted.length; k++) {
            var want = wanted[k];
            var at = -1;
            for (var m = k; m < model.count; m++) {
                if (model.get(m).address === want.address) {
                    at = m;
                    break;
                }
            }
            if (at < 0) {
                model.insert(k, want);
                continue;
            }
            if (at !== k)
                model.move(at, k, 1);

            var cur = model.get(k);
            for (var key in want) {
                if (cur[key] !== want[key])
                    model.setProperty(k, key, want[key]);

            }
        }
    }

    // The delegate's view of its row, rebuilt from the model roles.
    function rowDevice(m) {
        return {
            "address": m.address,
            "name": m.name,
            "deviceName": m.deviceName,
            "connected": m.connected,
            "state": m.state,
            "batteryAvailable": m.batteryAvailable,
            "battery": m.battery,
            "pairing": m.pairing
        };
    }

    function syncListCurrent() {
        deviceListView.currentIndex = root.scrollRowIndex;
        // Only chase the cursor while the keyboard owns it: discovery churn
        // (which also shifts this index) must not yank a mouse-scrolled list.
        if (deviceListView.currentIndex >= 0 && root.cursorActive)
            deviceListView.keepCurrentVisible();

    }

    function isUuidLike(value) {
        return Model.isUuidLike(value);
    }

    function isAddressLike(value) {
        return Model.isAddressLike(value);
    }

    function hasHumanName(device) {
        return Model.hasHumanName(device);
    }

    // One row's cursor state and the forget affordance hanging off it. Rows bind
    // their highlight and their end-icon button to these, so the contract is
    // stated once here instead of inside a delegate no test can reach.
    function rowHasCursor(section, index) {
        return cursorActive && focusSection === section && selectedIndex === index;
    }

    // Only a device with a pairing record has something to forget; a discovered
    // device has none, so its row never offers the action.
    function canForget(section) {
        return section === "known" || section === "connected";
    }

    function showsForgetButton(section, index) {
        return canForget(section) && rowHasCursor(section, index);
    }

    function sectionCount(section) {
        if (section === "connected")
            return connectedDevices.length;

        if (section === "known")
            return knownDevices.length;

        if (section === "discovered")
            return discoveredDevices.length;

        return 0;
    }

    function sectionVisible(section) {
        if (section === "connected")
            return connectedDevices.length > 0;

        if (section === "known")
            return knownDevices.length > 0;

        if (section === "discovered")
            return adapter && adapter.discovering && discoveredDevices.length > 0;

        return false;
    }

    function devicesForSection(section) {
        return Model.sectionDevices(deviceGroups, section);
    }

    // Live BlueZ device behind a row. Rows carry primitives only, so actions
    // resolve the backend object here rather than holding a wrapper that can
    // dangle mid-incubation. `devices` is already the raw device array (see the
    // property declaration), so it is iterated directly.
    function deviceForAddress(address) {
        if (!address)
            return null;

        var devs = devices || [];
        for (var i = 0; i < devs.length; i++) {
            if ((devs[i].address || "") === address)
                return devs[i];

        }
        return null;
    }

    function deviceFor(row) {
        return row && row.dev ? deviceForAddress(row.dev.address || "") : null;
    }

    // A row opens a section when it is the first of its kind in the flat list.
    function scrollSectionTitle(index) {
        var rows = scrollRows;
        if (index < 0 || index >= rows.length)
            return "";

        if (index > 0 && rows[index - 1].section === rows[index].section)
            return "";

        return rows[index].section === "known" ? "PAIRED" : "AVAILABLE";
    }

    function audioSinks() {
        var sinks = [];
        for (var i = 0; i < pipewireNodes.length; i++) {
            var node = pipewireNodes[i];
            if (node && node.isSink && !node.isStream)
                sinks.push(node);

        }
        return sinks;
    }

    function bluetoothAudioSink(device) {
        var sinks = audioSinks();
        for (var i = 0; i < sinks.length; i++) {
            if (Model.bluetoothSinkMatchesDevice(sinks[i], device))
                return sinks[i];

        }
        return null;
    }

    function setDefaultAudioSink(sink) {
        if (!sink)
            return ;

        Pipewire.preferredDefaultAudioSink = sink;
        if (sink.id !== undefined && sink.name)
            Quickshell.execDetached(["omarchy-audio-output-set-default", String(sink.id), String(sink.name)]);

    }

    function scheduleAudioOutputSwitch(device) {
        pendingAudioOutputDevice = {
            "address": device && device.address ? device.address : "",
            "name": device && device.name ? device.name : "",
            "deviceName": device && device.deviceName ? device.deviceName : ""
        };
        pendingAudioOutputAttempts = 0;
        backend.restartAudioSwitch();
    }

    function switchPendingAudioOutput() {
        if (!pendingAudioOutputDevice)
            return ;

        var sink = bluetoothAudioSink(pendingAudioOutputDevice);
        if (sink) {
            setDefaultAudioSink(sink);
            pendingAudioOutputDevice = null;
            backend.stopAudioSwitch();
            return ;
        }
        pendingAudioOutputAttempts += 1;
        if (pendingAudioOutputAttempts >= 8) {
            pendingAudioOutputDevice = null;
            return ;
        }
        backend.restartAudioSwitch();
    }

    function deviceAt(section, index) {
        var list = devicesForSection(section);
        return index >= 0 && index < list.length ? list[index] : null;
    }

    function cloneMap(map) {
        return Model.cloneMap(map);
    }

    function pendingAction(address) {
        return Model.pendingAction(pendingActions, address);
    }

    function setPendingAction(address, action) {
        if (!address)
            return ;

        pendingActions = Model.withPendingAction(pendingActions, address, action);
        if (action)
            backend.armPendingTimeout();

    }

    function deviceCommand(action, address) {
        return ["omarchy-bluetooth-device", action, address];
    }

    // The single place this panel spawns the device helper, kept as its own step
    // so a test fixture can run every device action — pending state, row states,
    // cursor moves — with nothing to spawn.
    function runDeviceCommand(action, address) {
        Quickshell.execDetached(deviceCommand(action, address));
    }

    function runDeviceAction(device, action, pending) {
        if (!device || !device.address)
            return ;

        setPendingAction(device.address, pending);
        runDeviceCommand(action, device.address);
    }

    function connectDevice(device) {
        if (!device || device.connected)
            return ;

        if (device.paired || device.bonded || device.trusted)
            runDeviceAction(device, "connect", "connecting");
        else
            runDeviceAction(device, "pair", "connecting");
    }

    function disconnectDevice(device) {
        if (!device || !device.address)
            return ;

        if (!device.connected)
            return ;

        setPendingAction(device.address, "disconnecting");
        if (device.disconnect)
            device.disconnect();

        runDeviceCommand("disconnect", device.address);
    }

    function forgetDevice(device) {
        if (!device || !device.address)
            return ;

        runDeviceAction(device, "forget", "forgetting");
    }

    // Every path that means "forget this device" comes through here.
    function requestForgetDevice(device) {
        if (!device || !device.address)
            return ;

        root.forgetAddress = device.address;
        root.forgetLabel = deviceLabel(device);
        root.forgetConfirmOpen = true;
    }

    // Which button the confirmation is sitting on. Published so a test fixture
    // can assert that the destructive one is never the preselected one.
    function forgetConfirmSelection() {
        return forgetConfirm.selectedIndex;
    }

    // Ui/ConfirmDialog publishes its implicit height (card plus margin); the
    // child walk below is only a fallback for an older dialog.
    function confirmCardHeight() {
        if (forgetConfirm.implicitHeight > 0)
            return forgetConfirm.implicitHeight;

        var layers = forgetConfirm.children;
        for (var i = 0; i < layers.length; i++) {
            var kids = layers[i].children;
            for (var j = 0; j < kids.length; j++) {
                if (kids[j].contentTopInset !== undefined)
                    return kids[j].height;

            }
        }
        return 0;
    }

    function cancelForgetDevice() {
        root.forgetConfirmOpen = false;
        root.forgetAddress = "";
        root.forgetLabel = "";
    }

    function confirmForgetDevice() {
        var address = root.forgetAddress;
        root.forgetConfirmOpen = false;
        root.forgetAddress = "";
        root.forgetLabel = "";
        forgetDevice(deviceForAddress(address));
    }

    function syncPendingActions() {
        var next = cloneMap(pendingActions);
        var changed = false;
        for (var address in next) {
            var action = next[address];
            var found = null;
            for (var i = 0; i < devices.length; i++) {
                var d = devices[i];
                if (d && d.address === address) {
                    found = d;
                    break;
                }
            }
            var finishedConnecting = action === "connecting" && found && found.connected;
            if (finishedConnecting || (action === "disconnecting" && found && !found.connected) || (action === "forgetting" && (!found || (!found.paired && !found.bonded && !found.trusted)))) {
                if (finishedConnecting)
                    scheduleAudioOutputSwitch(found);

                delete next[address];
                changed = true;
            }
        }
        if (changed)
            pendingActions = next;

    }

    // j/k navigates the hero toggle ("header") and the device sections
    // row-by-row.
    function moveCursor(delta) {
        var sections = visibleSections;
        if (focusSection === "header") {
            if (delta > 0 && sections && sections.length > 0) {
                focusSection = sections[0];
                selectedIndex = 0;
                actionFocused = false;
            }
            return ;
        }
        if (!sections || sections.length === 0) {
            focusSection = "header";
            actionFocused = false;
            return ;
        }
        var sIdx = sections.indexOf(focusSection);
        if (sIdx < 0) {
            focusSection = sections[0];
            selectedIndex = 0;
            actionFocused = false;
            return ;
        }
        var idx = selectedIndex;
        var max = sectionCount(focusSection) - 1;
        if (delta > 0) {
            if (idx < max) {
                selectedIndex = idx + 1;
                actionFocused = false;
                return ;
            }
            if (sIdx < sections.length - 1) {
                focusSection = sections[sIdx + 1];
                selectedIndex = 0;
                actionFocused = false;
            }
        } else {
            if (idx > 0) {
                selectedIndex = idx - 1;
                actionFocused = false;
                return ;
            }
            if (sIdx > 0) {
                focusSection = sections[sIdx - 1];
                selectedIndex = sectionCount(focusSection) - 1;
                actionFocused = false;
            } else {
                focusSection = "header";
                actionFocused = false;
            }
        }
    }

    function setHeaderCursor() {
        cursorActive = true;
        focusSection = "header";
        actionFocused = false;
    }

    function moveCursorH(delta) {
        if (!cursorActive) {
            cursorActive = true;
            return ;
        }
        if (focusSection !== "known" && focusSection !== "connected")
            return ;

        var dev = deviceAt(focusSection, selectedIndex);
        if (!dev || !dev.address)
            return ;

        if (delta > 0)
            actionFocused = true;
        else if (delta < 0)
            actionFocused = false;
    }

    function activateCursor() {
        // A regroup may still have its resync queued; act on the device the
        // cursor names, not the row that slid under a stale index.
        resyncCursor();
        if (focusSection === "header") {
            toggleBluetooth();
            return ;
        }
        if (actionFocused) {
            deleteSelected();
            return ;
        }
        if (focusSection === "connected" || focusSection === "known") {
            var dev = deviceAt(focusSection, selectedIndex);
            if (!dev)
                return ;

            if (dev.connected)
                disconnectDevice(dev);
            else
                connectDevice(dev);
            return ;
        }
        if (focusSection === "discovered") {
            var d = discoveredDevices[selectedIndex];
            if (!d)
                return ;

            connectDevice(d);
        }
    }

    // 'x' forgets remembered devices. For connected devices this first
    // disconnects, then removes the BlueZ pairing record via omarchy-bluetooth-device.
    // It asks first: the record is not recoverable from the panel.
    function deleteSelected() {
        if (focusSection !== "known" && focusSection !== "connected")
            return ;

        var dev = deviceAt(focusSection, selectedIndex);
        if (!dev)
            return ;

        requestForgetDevice(dev);
    }

    // Another per-monitor instance of this widget whose panel is open, if any.
    // All instances share the default adapter, and switching the popout to a
    // different monitor closes one instance as it opens the next, so the
    // closing side has to leave the scan alone for the side still on screen.
    function openSibling() {
        if (!bar || typeof bar.moduleWidgets !== "function")
            return null;

        var items = bar.moduleWidgets(moduleName);
        for (var i = 0; i < items.length; i++) {
            if (items[i] && items[i] !== root && items[i].opened === true)
                return items[i];

        }
        return null;
    }

    function updateFocusedAddress() {
        // Only a real move (keys, hover, open) names the focused device. A
        // resync or clamp repositions the cursor *around* that name and must
        // not overwrite it with whatever row happens to sit at the stale index.
        if (cursorResyncing)
            return ;

        var d = deviceAt(focusSection, selectedIndex);
        focusedDeviceAddress = d ? (d.address || "") : "";
    }

    // Follows the focused device across a regroup. Runs once per change, a turn
    // after it (Qt.callLater), so every derived list — deviceGroups,
    // visibleSections, the row models — is settled before it reads them. The
    // old per-list handlers ran three times mid-update against stale sections
    // and wrote the clamped row's address back as the focus, so a pairing
    // device handed the cursor to its neighbour.
    function resyncCursor() {
        cursorResyncing = true;
        try {
            if (focusSection !== "header" && focusedDeviceAddress !== "") {
                var sections = ["connected", "known", "discovered"];
                var found = false;
                for (var s = 0; s < sections.length && !found; s++) {
                    var section = sections[s];
                    if (!sectionVisible(section))
                        continue;

                    var list = devicesForSection(section);
                    for (var i = 0; i < list.length; i++) {
                        if (list[i] && list[i].address === focusedDeviceAddress) {
                            focusSection = section;
                            selectedIndex = i;
                            found = true;
                            break;
                        }
                    }
                }
            }
            clampCursor();
        } finally {
            cursorResyncing = false;
        }
    }

    function scheduleCursorResync() {
        Qt.callLater(root.resyncCursor);
    }

    function clampCursor() {
        var sections = visibleSections;
        // "header" is virtual and never appears in visibleSections, so it has to
        // be let through: toggling the adapter empties and refills the device
        // lists, and clamping would knock the cursor off the hero switch every
        // time it is used.
        if (focusSection === "header")
            return ;

        if (!sections || !sections.length) {
            selectedIndex = 0;
            return ;
        }
        if (sections.indexOf(focusSection) < 0) {
            focusSection = sections[0];
            selectedIndex = 0;
            return ;
        }
        var count = sectionCount(focusSection);
        if (count === 0) {
            // Section emptied out — bounce to the previous visible one.
            var sIdx = sections.indexOf(focusSection);
            focusSection = sIdx > 0 ? sections[sIdx - 1] : sections[0];
            selectedIndex = Math.max(0, sectionCount(focusSection) - 1);
            return ;
        }
        if (selectedIndex > count - 1)
            selectedIndex = count - 1;

        if (selectedIndex < 0)
            selectedIndex = 0;

    }

    // Not adapter.enabled: that writes BlueZ's Powered, which nothing persists, so
    // the adapter came back on at the next boot. omarchy-bluetooth-power moves the
    // rfkill soft block instead, which systemd-rfkill restores across reboots.
    // Powered still follows the block, so the switch and icon read it as before.
    // Asking for a direction rather than a toggle: the helper runs detached and the
    // switch only moves once BlueZ catches up, so a second click inside that window
    // would re-read the old state and undo the first.
    function toggleBluetooth() {
        if (!adapter)
            return ;

        Quickshell.execDetached(["omarchy-bluetooth-power", adapter.enabled ? "off" : "on"]);
    }

    ListModel {
        id: connectedModel
    }

    ListModel {
        id: scrollModel
    }

    moduleName: "omarchy.bluetooth"
    ipcTarget: "omarchy.bluetooth"
    // manageIpc: false so this panel can own the single IpcHandler the target
    // permits — needed for the toggleBluetooth method in BluetoothBackend.qml.
    manageIpc: false
    onOpenedChanged: {
        // A question the panel is no longer showing must not survive to be
        // answered by the next open.
        cancelForgetDevice();
        if (opened) {
            // Adopt a discovery session that is already running — a popout handoff
            // from another monitor, or one leaked by an instance that could not
            // finish its own stop — so this close settles it either way.
            if (adapter !== null && adapter.discovering)
                owesDiscoveryStop = true;

            if (connectedDevices.length > 0) {
                focusSection = "connected";
                selectedIndex = 0;
            } else if (knownDevices.length > 0) {
                focusSection = "known";
                selectedIndex = 0;
            } else if (discoveredDevices.length > 0) {
                focusSection = "discovered";
                selectedIndex = 0;
            } else {
                focusSection = "header";
            }
            actionFocused = false;
            cursorActive = false;
            // Same values as last time emit nothing, so name the device here.
            updateFocusedAddress();
        }
    }
    onSelectedIndexChanged: updateFocusedAddress()
    onFocusSectionChanged: updateFocusedAddress()
    onDeviceGroupsChanged: {
        scheduleCursorResync();
        syncPendingActions();
    }
    onVisibleSectionsChanged: scheduleCursorResync()
    onConnectedRowsChanged: syncRowModel(connectedModel, connectedRows, false)
    onScrollRowsChanged: {
        syncRowModel(scrollModel, scrollRows, true);
        Qt.callLater(root.syncListCurrent);
    }
    onScrollRowIndexChanged: Qt.callLater(root.syncListCurrent)
    Component.onCompleted: {
        syncRowModel(connectedModel, connectedRows, false);
        syncRowModel(scrollModel, scrollRows, true);
        rowModelsReady = true;
    }
    visible: adapter !== null
    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight
    // A destroyed instance cannot wait for BlueZ confirmations, so it hands any
    // debt to a surviving sibling — whose declarative stop catches even a start
    // confirmed after this object is gone — and only writes the stop directly
    // when it is the last one standing.
    Component.onDestruction: {
        if (!owesDiscoveryStop)
            return ;

        var items = bar && typeof bar.moduleWidgets === "function" ? bar.moduleWidgets(moduleName) : [];
        for (var i = 0; i < items.length; i++) {
            if (items[i] && items[i] !== root) {
                items[i].owesDiscoveryStop = true;
                return ;
            }
        }
        if (adapter !== null && adapter.discovering)
            adapter.discovering = false;

    }

    // Discovery start/stop, pending/audio-switch timers and the IPC target.
    BluetoothBackend {
        id: backend

        panel: root
    }

    BarIconButton {
        id: button

        anchors.fill: parent
        bar: root.bar
        text: root.icon
        onPressed: function(b) {
            if (b === Qt.RightButton)
                root.toggleBluetooth();
            else
                root.toggle();
        }
    }

    KeyboardPanel {
        id: panel

        anchorItem: button
        owner: root
        bar: root.bar
        open: root.opened
        focusTarget: keyCatcher
        contentWidth: panel.fittedContentWidth(Style.space(380))
        // The forget dialog is sized by its message, not by the column, so a
        // short panel has to grow to hold it while it is up.
        contentHeight: panel.fittedContentHeight(Math.max(column.implicitHeight, root.forgetDialogHeight))

        PanelKeyCatcher {
            id: keyCatcher

            anchors.fill: parent
            // `x` forgets the device under the cursor. Opt-in because the
            // catcher leaves it off by default; safe here because it only opens
            // the confirmation below.
            deleteKeyEnabled: true
            onMoveRequested: function(dx, dy) {
                // While the confirmation is up it owns the keyboard: h/l walk
                // its two buttons and nothing reaches the panel behind it.
                if (root.forgetConfirmOpen) {
                    if (dx !== 0)
                        forgetConfirm.toggleSelection();

                    return ;
                }
                if (!root.cursorActive) {
                    root.cursorActive = true;
                    return ;
                }
                if (dy !== 0)
                    root.moveCursor(dy);
                else if (dx !== 0)
                    root.moveCursorH(dx);
            }
            onActivateRequested: {
                if (root.forgetConfirmOpen) {
                    forgetConfirm.activateSelection();
                    return ;
                }
                if (root.cursorActive) {
                    root.activateCursor();
                }
            }
            onCloseRequested: {
                if (root.forgetConfirmOpen) {
                    root.cancelForgetDevice();
                    return ;
                }
                root.close();
            }
            onTabRequested: function(direction) {
                if (root.forgetConfirmOpen) {
                    forgetConfirm.toggleSelection();
                    return ;
                }
                root.switchPanel(direction);
            }
            onDeleteRequested: {
                if (root.forgetConfirmOpen)
                    return ;

                if (root.cursorActive) {
                    root.deleteSelected();
                }
            }
            onTextKey: function(t) {
                if (root.forgetConfirmOpen)
                    return ;

                if (t === "b" || t === "B")
                    root.toggleBluetooth();

            }

            Column {
                id: column

                anchors.fill: parent
                spacing: Style.space(16)

                BluetoothHero {
                    id: hero

                    panel: root
                }

                // Scrollable device list — capped so a noisy neighborhood doesn't
                // grow the panel past the screen.
                PanelSeparator {
                    foreground: root.bar.foreground
                }

                ConnectedDeviceList {
                    panel: root
                    rowModel: connectedModel
                }

                PanelSeparator {
                    visible: root.connectedDevices.length > 0 && root.scrollRows.length > 0
                    foreground: root.bar.foreground
                }

                // ListView, not a Flickable: it owns the scroll position, so it keeps
                // the current row visible on j/k, re-clamps itself when discovery
                // shortens the list, and — because Contain only moves when a row is
                // actually clipped — never lurches under a hovering mouse.
                ListView {
                    id: deviceListView

                    function keepCurrentVisible() {
                        if (currentIndex >= 0)
                            positionViewAtIndex(currentIndex, ListView.Contain);

                    }

                    width: parent.width
                    height: Math.min(contentHeight, Style.space(400))
                    spacing: Style.space(10)
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentHeight > height
                    // A persistent keyed model (see syncRowModel): rows are inserted,
                    // moved and updated in place, never swapped wholesale, so the
                    // scroll position survives discovery churn. currentIndex is set
                    // by syncListCurrent a turn after each sync, never bound, because
                    // the view also shifts it itself as rows are inserted above.
                    model: scrollModel
                    currentIndex: -1

                    move: rowMotion.move
                    displaced: rowMotion.displaced

                    RowMotion {
                        id: rowMotion
                    }

                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                    }

                    delegate: DeviceListDelegate {
                        panel: root
                    }

                }

                Text {
                    visible: root.listEmpty
                    text: root.emptyStateText
                    color: Style.tertiaryText(root.bar.foreground)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    wrapMode: Text.WordWrap
                    width: parent.width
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
                message: "Forget " + (root.forgetLabel || "this device") + "?"
                confirmText: "Forget"
                background: Color.panels.background
                foreground: Color.panels.text
                scrim: Util.alpha(Color.panels.background, 0.7)
                fontFamily: root.bar.fontFamily
                onCanceled: root.cancelForgetDevice()
                onConfirmed: root.confirmForgetDevice()
            }

        }

    }

}
