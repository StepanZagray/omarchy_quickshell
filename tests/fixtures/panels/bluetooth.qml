// The production Bluetooth panel driven by an in-memory controller. No BlueZ,
// no rfkill, no helper process — the panel's two ways out to the system are
// redirected into this fixture, so a scenario exercises the real bindings
// (sections, cursor, pending state, the forget affordance) without a radio and
// without spawning anything.
//
//   tools/headless/render.sh -f tests/fixtures/panels/bluetooth.qml -v devices -s 4 -H 900 -o /tmp/bt.png
//
// FIXTURE_VARIANT names one scenario (see `scenarios`). The fixture logs
// HEADLESS_TEST PASS only once that scenario's assertions have run clean; an
// empty variant just shows the panel and passes once loaded.
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Ui
import "plugins/panels/bluetooth" as Bt

ShellRoot {
    FloatingWindow {
        implicitWidth: page.implicitWidth
        implicitHeight: page.implicitHeight
        color: Color.background

        Item {
            id: page

            readonly property string capturePreset: Quickshell.env("FIXTURE_VARIANT") || ""
            anchors.fill: parent
            implicitWidth: 1280
            implicitHeight: 900
            property string verdict: "Choose a scenario, then use the bluetooth panel."

            // Every argv the panel would have handed omarchy-bluetooth-device. A
            // fixture run must never spawn one, so scenarios assert against this list instead
            // of against the system.
            property var commands: []
            property var deviceList: []
            // Recorded while the cursor sits on each kind of row: the forget button is
            // offered to a paired row and withheld from a discovered one.
            property bool hoverKnownShows: false
            property bool hoverDiscoveredShows: false
            // Forgetting asks before it acts. Recorded at the moment of the request,
            // because the "forget" scenario answers the question straight away and the
            // flag would be back to false by the time the assertions run.
            property bool wasAsked: false
            property int askedSelection: -1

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

            // The controller. `discovering` is written by the panel's own retry timer
            // once it is open, exactly as it writes BlueZ's StartDiscovery.
            QtObject {
                id: btAdapter
                property bool enabled: true
                property bool discovering: false
            }

            // A BlueZ device as the panel reads one. Classification into
            // connected / paired / discovered is the production Model's job.
            component FakeDevice: QtObject {
                property string address: ""
                property string name: ""
                property string deviceName: ""
                property bool connected: false
                property bool paired: false
                property bool bonded: false
                property bool trusted: false
                property int state: -1
                property bool batteryAvailable: false
                property real battery: 0
                property bool pairing: false
                function disconnect() { connected = false; }
            }

            FakeDevice {
                id: headphones
                address: "AA:BB:CC:00:00:01"
                name: "Sony WH-1000XM4"
                batteryAvailable: true
                battery: 0.72
            }
            FakeDevice { id: keyboard; address: "AA:BB:CC:00:00:02"; name: "Keychron K2" }
            FakeDevice { id: mouse; address: "AA:BB:CC:00:00:03"; name: "MX Master 3S" }
            FakeDevice { id: speaker; address: "AA:BB:CC:00:00:04"; name: "JBL Flip 6" }

            QtObject {
                id: service
                property var defaultAdapter: btAdapter
                property var devices: QtObject { property var values: page.deviceList }
            }

            PanelWindow {
                anchors { top: true; left: true; right: true }
                implicitHeight: Style.bar.sizeHorizontal
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.namespace: "fixture-bluetooth-bar"
                Bt.Panel {
                    id: btPanel
                    anchors.right: parent.right
                    bar: fakeBar
                    bluetooth: service
                    // bin/omarchy-bluetooth-device is recorded rather than run, so the
                    // pending state, the row states and the cursor all stay production
                    // code while nothing is spawned.
                    function runDeviceCommand(action, address) {
                        page.commands = page.commands.concat([action + " " + address]);
                    }
                    // omarchy-bluetooth-power moves an rfkill block; the fake reports
                    // the result the way BlueZ would, without touching the radio.
                    function toggleBluetooth() {
                        btAdapter.enabled = !btAdapter.enabled;
                    }
                    function setDefaultAudioSink(sink) {}
                }
            }

            // Paired rows are sorted by label, so ask the panel where a device landed
            // rather than assuming an index.
            function knownIndexFor(address) {
                var list = btPanel.knownDevices;
                for (var i = 0; i < list.length; i++) {
                    if (list[i] && list[i].address === address)
                        return i;
                }
                return -1;
            }

            function reset() {
                btPanel.close();
                page.commands = [];
                page.hoverKnownShows = false;
                page.hoverDiscoveredShows = false;
                btPanel.cancelForgetDevice();
                btPanel.pendingActions = ({});
                btAdapter.enabled = true;
                btAdapter.discovering = false;
                headphones.connected = true;
                headphones.paired = true;
                keyboard.connected = false;
                keyboard.paired = true;
                mouse.connected = false;
                mouse.paired = true;
                speaker.connected = false;
                speaker.paired = false;
                page.deviceList = [headphones, keyboard, mouse, speaker];
                btPanel.open();
            }

            readonly property var scenarios: ["devices", "forget", "forgetconfirm", "forgethover", "forgetcursor", "off"]

            function scenario(name) {
                reset();
                verdict = name;
                wasAsked = false;
                askedSelection = -1;
                if (name === "off") {
                    // The rfkill block takes the controller down, and a controller
                    // that is down reports no devices.
                    btAdapter.enabled = false;
                    btAdapter.discovering = false;
                    page.deviceList = [];
                } else if (name === "forget") {
                    // The 'x' path: park the keyboard cursor on a paired device and
                    // let the panel forget whatever it is sitting on.
                    btPanel.cursorActive = true;
                    btPanel.focusSection = "known";
                    btPanel.selectedIndex = page.knownIndexFor(keyboard.address);
                    btPanel.deleteSelected();
                    // Forgetting now asks first; the scenario answers the way a user
                    // would, so the assertions below still see it settle.
                    page.wasAsked = btPanel.forgetConfirmOpen;
                    btPanel.confirmForgetDevice();
                } else if (name === "forgetconfirm") {
                    // The question itself, left on screen. `x` on a paired device must
                    // land here with Cancel under the cursor -- a Return nobody meant
                    // must not be the one that tears up the pairing record.
                    btPanel.cursorActive = true;
                    btPanel.focusSection = "known";
                    btPanel.selectedIndex = page.knownIndexFor(keyboard.address);
                    btPanel.deleteSelected();
                    page.wasAsked = btPanel.forgetConfirmOpen;
                    page.askedSelection = btPanel.forgetConfirmSelection();
                } else if (name === "forgetcursor") {
                    // Right-arrow parks the cursor on the row's action. It is the only
                    // pose a still capture can hold that lights the forget button, and
                    // so the only one that shows the colour it hovers in.
                    btPanel.cursorActive = true;
                    btPanel.focusSection = "known";
                    btPanel.selectedIndex = page.knownIndexFor(keyboard.address);
                    btPanel.moveCursorH(1);
                } else if (name === "forgethover") {
                    // The forget button belongs to rows with a pairing record. Probe a
                    // discovered row first, then leave the cursor on a paired one so
                    // the capture shows the button that was revealed.
                    btPanel.cursorActive = true;
                    btPanel.focusSection = "discovered";
                    btPanel.selectedIndex = 0;
                    page.hoverDiscoveredShows = btPanel.showsForgetButton("discovered", 0);
                    btPanel.focusSection = "known";
                    btPanel.selectedIndex = page.knownIndexFor(keyboard.address);
                    page.hoverKnownShows = btPanel.showsForgetButton("known", btPanel.selectedIndex);
                }
                checkTimer.restart();
            }

            Timer {
                id: startTimer
                interval: 250
                running: true
                onTriggered: {
                    if (page.capturePreset === "")
                        console.info("HEADLESS_TEST PASS");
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
                    var i = 0;
                    if (page.scenarios.indexOf(name) < 0)
                        errors.push("unknown scenario: " + name);
                    if (name === "devices") {
                        if (btPanel.connectedDevices.length !== 1)
                            errors.push("connected section holds " + btPanel.connectedDevices.length + " devices");
                        if (btPanel.knownDevices.length !== 2)
                            errors.push("paired section holds " + btPanel.knownDevices.length + " devices");
                        if (btPanel.discoveredDevices.length !== 1)
                            errors.push("available section holds " + btPanel.discoveredDevices.length + " devices");
                        if (btPanel.visibleSections.join(",") !== "connected,known,discovered")
                            errors.push("sections rendered: " + btPanel.visibleSections.join(","));
                        if (btPanel.connectedRows.length !== 1 || btPanel.connectedRows[0].address !== headphones.address)
                            errors.push("the connected device is not in the connected section");
                        if (btPanel.scrollRows.length !== 3)
                            errors.push("the scroll list holds " + btPanel.scrollRows.length + " rows");
                        for (i = 0; i < btPanel.scrollRows.length; i++) {
                            if (btPanel.scrollRows[i].dev.address === headphones.address)
                                errors.push("the connected device also sits in the scroll list");
                        }
                        if (btPanel.scrollSectionTitle(0) !== "PAIRED")
                            errors.push("the scroll list opens with: " + btPanel.scrollSectionTitle(0));
                        if (btPanel.scrollSectionTitle(2) !== "AVAILABLE")
                            errors.push("the discovered device did not open its own section");
                        if (btPanel.listEmpty)
                            errors.push("the panel reads as empty with four devices");
                    }
                    if (name === "forget") {
                        if (btPanel.pendingAction(keyboard.address) !== "forgetting")
                            errors.push("the row did not enter its Forgetting… pending state");
                        if (page.commands.indexOf("forget " + keyboard.address) < 0)
                            errors.push("forget never reached omarchy-bluetooth-device");
                        if (btPanel.focusSection !== "known")
                            errors.push("the cursor left the paired section");
                        if (btPanel.knownDevices.length !== 2)
                            errors.push("the row vanished before BlueZ confirmed the removal");
                        if (btPanel.pendingAction(mouse.address) !== "")
                            errors.push("forget also marked a row it was not on");
                        if (!page.wasAsked)
                            errors.push("forget tore up the pairing record without asking");
                    }
                    if (name === "forgetconfirm") {
                        if (!page.wasAsked)
                            errors.push("x on a paired device forgot it without asking");
                        if (page.askedSelection !== 0)
                            errors.push("the forget dialog opened on its destructive button");
                        if (btPanel.pendingAction(keyboard.address) !== "")
                            errors.push("the device was forgotten while the question was still up");
                    }
                    if (name === "forgethover") {
                        if (!page.hoverKnownShows)
                            errors.push("a paired row under the cursor did not reveal its forget button");
                        if (page.hoverDiscoveredShows)
                            errors.push("a discovered row offered a forget button");
                        if (!btPanel.showsForgetButton("known", btPanel.selectedIndex))
                            errors.push("the revealed forget button did not survive the settle");
                        if (btPanel.knownDevices.length !== 2)
                            errors.push("paired section holds " + btPanel.knownDevices.length + " devices");
                        else if (btPanel.showsForgetButton("known", 1 - btPanel.selectedIndex))
                            errors.push("a paired row without the cursor revealed its forget button");
                        if (btPanel.canForget("discovered"))
                            errors.push("a discovered row counts as forgettable");
                        if (!btPanel.canForget("connected"))
                            errors.push("a connected row cannot be forgotten");
                    }
                    if (name === "forgetcursor") {
                        if (!btPanel.actionFocused)
                            errors.push("the cursor did not move onto the row action");
                        if (!btPanel.showsForgetButton("known", btPanel.selectedIndex))
                            errors.push("there was no forget button for the cursor to sit on");
                        if (btPanel.focusSection !== "known")
                            errors.push("the cursor left the paired section");
                    }
                    if (name === "off") {
                        if (!btPanel.listEmpty)
                            errors.push("the empty state is not showing");
                        if (btPanel.emptyStateText !== "Turn Bluetooth on to scan")
                            errors.push("the empty state reads: " + btPanel.emptyStateText);
                        if (btPanel.heroStatusText !== "Turned Off")
                            errors.push("the hero reads: " + btPanel.heroStatusText);
                        if (btPanel.visibleSections.length !== 0)
                            errors.push("sections survived the controller going down");
                        if (btPanel.adapter !== btAdapter)
                            errors.push("the panel lost its adapter");
                    }
                    // Only the forget scenario may reach the device helper at all, and
                    // even that one only ever records an argv.
                    var expectedCommands = name === "forget" ? 1 : 0;
                    if (page.commands.length !== expectedCommands)
                        errors.push("device helper calls: " + JSON.stringify(page.commands));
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
                    text: "BLUETOOTH DEVICE STATES"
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
