import QtQuick
import Quickshell.Bluetooth
import Quickshell.Io

Item {
    id: root

    required property var shell
    required property var telemetry
    property string netIcon: "󰤯"
    property string netKind: "none"
    property string wifiSsid: ""
    property int wifiSignal: 0
    property var wifiNetworks: []
    property bool wifiRadioOn: true
    property bool wifiScanning: false
    property string _wifiNetworksSer: ""
    readonly property var _btAdapter: Bluetooth.defaultAdapter
    readonly property var _btDeviceObjects: _btAdapter ? _btAdapter.devices.values : []
    readonly property bool btPowered: _btAdapter ? _btAdapter.enabled : false
    readonly property bool btScanning: _btAdapter ? _btAdapter.discovering : false
    readonly property var btDevices: _btDeviceObjects.map((device) => {
        return {
            "mac": device.address,
            "name": device.name || device.deviceName || device.address,
            "connected": device.connected,
            "paired": device.paired,
            "trusted": device.trusted
        };
    }).sort((a, b) => {
        return (b.connected - a.connected) || (b.paired - a.paired) || a.name.localeCompare(b.name);
    })
    readonly property int btCount: btDevices.filter((device) => {
        return device.connected;
    }).length
    readonly property string btIcon: !btPowered ? "󰂲" : (btCount > 0 ? "󰂱" : shell.icoBtOn)
    property real netPrevBytes: -1
    property bool burstArmed: false
    readonly property var _wifiBarsRamp: ["󰤯", "󰤟", "󰤢", "󰤥", "󰤨"]

    function wifiBarsGlyph(pct) {
        const idx = pct >= 80 ? 4 : pct >= 60 ? 3 : pct >= 40 ? 2 : pct >= 20 ? 1 : 0;
        return root._wifiBarsRamp[idx];
    }

    function refreshWifi() {
        if (wifiScanProbe.running)
            return;

        root.wifiScanning = true;
        wifiScanProbe.running = false;
        wifiScanProbe.running = true;
    }

    function connectWifi(ssid) {
        if (!ssid)
            return;

        shell.run(["bash", "-c",
            "DEV=$(iwctl --dont-ask device list 2>/dev/null"
            + " | sed 's/\\x1b\\[[0-9;]*m//g'"
            + " | awk '/station/{print $1; exit}');"
            + " [ -n \"$DEV\" ] && iwctl --dont-ask station \"$DEV\" connect \"$1\"",
            "wifi-connect", ssid]);
        wifiPostConnectTimer.restart();
    }

    function disconnectWifi() {
        shell.run("DEV=$(iwctl --dont-ask device list 2>/dev/null" + " | sed 's/\\x1b\\[[0-9;]*m//g'" + " | awk '/station/{print $1; exit}');" + " [ -n \"$DEV\" ] && iwctl --dont-ask station \"$DEV\" disconnect");
        wifiPostConnectTimer.restart();
    }

    function toggleWifiRadio() {
        const target = root.wifiRadioOn ? "off" : "on";
        root.wifiRadioOn = !root.wifiRadioOn;
        shell.run("DEV=$(iwctl --dont-ask device list 2>/dev/null" + " | sed 's/\\x1b\\[[0-9;]*m//g'" + " | awk '/^[[:space:]]+[a-z][a-z0-9]+/{print $1; exit}');" + " [ -n \"$DEV\" ] && iwctl --dont-ask device \"$DEV\" set-property Powered " + target);
        wifiPostConnectTimer.restart();
    }

    function btConnect(mac) {
        const device = root._btDeviceObjects.find((candidate) => {
            return candidate.address.toLowerCase() === String(mac).toLowerCase();
        });
        if (device)
            device.connect();
    }

    function btDisconnect(mac) {
        const device = root._btDeviceObjects.find((candidate) => {
            return candidate.address.toLowerCase() === String(mac).toLowerCase();
        });
        if (device)
            device.disconnect();
    }

    function btTogglePower() {
        if (root._btAdapter)
            root._btAdapter.enabled = !root._btAdapter.enabled;
    }

    function btToggleScan() {
        if (!root._btAdapter || !root._btAdapter.enabled)
            return;
        root._btAdapter.discovering = !root._btAdapter.discovering;
        if (root._btAdapter.discovering)
            btScanStopTimer.restart();
    }

    Timer {
        id: wifiPostConnectTimer

        interval: 800
        repeat: false
        onTriggered: root.refreshWifi()
    }

    Timer {
        id: btScanStopTimer

        interval: 15000
        repeat: false
        onTriggered: {
            if (root._btAdapter)
                root._btAdapter.discovering = false;
        }
    }

    Process {
        id: netProbe

        running: false
        command: ["bash", "-c", "type=none; " + "if ip -o addr show | grep -qE '^[0-9]+: (en|eth)[^ ]*.*inet '; then type=eth; fi; " + "if [ \"$type\" = none ]; then " + "  for w in $(iw dev 2>/dev/null | awk '/Interface/{print $2}'); do " + "    link=$(iw dev \"$w\" link 2>/dev/null); " + "    dbm=$(printf '%s\\n' \"$link\" | awk '/signal:/{print $2}'); " + "    if [ -n \"$dbm\" ]; then " + "      pct=$((2 * (dbm + 100))); " + "      [ $pct -lt 0 ] && pct=0; " + "      [ $pct -gt 100 ] && pct=100; " + "      ssid=$(printf '%s\\n' \"$link\" | sed -n 's/^[[:space:]]*SSID: //p'); " + "      type=\"wifi:$pct:$ssid\"; break; " + "    fi; " + "  done; " + "fi; printf '%s' \"$type\""]

        stdout: StdioCollector {
            onStreamFinished: {
                const t = this.text.trim();
                if (t === "eth") {
                    root.netIcon = "󰀂";
                    root.netKind = "eth";
                    root.wifiSsid = "";
                    root.wifiSignal = 0;
                } else if (t.startsWith("wifi:")) {
                    const rest = t.slice(5);
                    const c = rest.indexOf(":");
                    const sig = parseInt(c < 0 ? rest : rest.slice(0, c)) || 0;
                    const ssid = c < 0 ? "" : rest.slice(c + 1);
                    root.netIcon = root.wifiBarsGlyph(sig);
                    root.netKind = "wifi";
                    root.wifiSignal = sig;
                    root.wifiSsid = ssid;
                } else {
                    root.netIcon = "󰤮";
                    root.netKind = "none";
                    root.wifiSsid = "";
                    root.wifiSignal = 0;
                }
            }
        }

    }

    Timer {
        interval: 10000
        running: !shell.isIdle
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            netProbe.running = false;
            netProbe.running = true;
        }
    }

    Timer {
        interval: 2500
        running: true
        repeat: false
        onTriggered: root.burstArmed = true
    }

    Timer {
        id: burstCooldown

        interval: 2000
        repeat: false
        onTriggered: root.burstArmed = true
    }

    Process {
        id: wifiScanProbe

        running: false
        command: ["bash", "-c", "DEV=$(iwctl --dont-ask device list 2>/dev/null" + "   | sed 's/\\x1b\\[[0-9;]*m//g'" + "   | awk '/station/{print $1; exit}');" + " if [ -z \"$DEV\" ]; then echo 'RADIO|off'; exit 0; fi;" + " powered=$(iwctl --dont-ask device \"$DEV\" show 2>/dev/null" + "   | sed 's/\\x1b\\[[0-9;]*m//g'" + "   | awk '/Powered/{print $NF; exit}');" + " if [ \"$powered\" != on ]; then echo 'RADIO|off'; exit 0; fi;" + " echo 'RADIO|on';" + " iwctl --dont-ask station \"$DEV\" scan >/dev/null 2>&1;" + " iwctl --dont-ask station \"$DEV\" get-networks rssi-dbms 2>/dev/null" + "   | sed 's/\\x1b\\[[0-9;]*m//g'" + "   | awk '" + "       /^-+$/ { sep++; next }" + "       sep < 2 || $0 ~ /^[[:space:]]*$/ { next }" + "       {" + "         line=$0;" + "         conn=(index(substr(line,1,4),\">\")>0)?1:0;" + "         sub(/^[ >]+/, \"\", line);" + "         sub(/[ ]+$/, \"\", line);" + "         if (match(line, /^(.*[^ ])  +([^ ]+)  +(-?[0-9]+)$/, m))" + "           printf \"%d\\t%s\\t%s\\t%s\\n\", conn, m[1], m[2], m[3];" + "       }'"]

        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.split("\n").filter((s) => {
                    return s.length > 0;
                });
                let radioOn = false;
                const networks = [];
                for (const line of lines) {
                    if (line.startsWith("RADIO|")) {
                        radioOn = line.slice(6) === "on";
                        continue;
                    }
                    const f = line.split("\t");
                    if (f.length < 4)
                        continue;

                    const dbm = parseInt(f[3]) / 100;
                    const pct = Math.max(0, Math.min(100, Math.round(2 * (dbm + 100))));
                    networks.push({
                        "inUse": f[0] === "1",
                        "ssid": f[1],
                        "signal": pct,
                        "security": f[2]
                    });
                }
                networks.sort((a, b) => {
                    return (b.inUse - a.inUse) || (b.signal - a.signal);
                });
                if (root.wifiRadioOn !== radioOn)
                    root.wifiRadioOn = radioOn;

                const ser = JSON.stringify(networks);
                if (ser !== root._wifiNetworksSer) {
                    root._wifiNetworksSer = ser;
                    root.wifiNetworks = networks;
                }
                root.wifiScanning = false;
            }
        }

    }

    function _updateNetworkBurst() {
        const current = telemetry.networkBytes;
        if (current < 0)
            return;
        if (root.netPrevBytes < 0 || current < root.netPrevBytes) {
            root.netPrevBytes = current;
            return;
        }
        const delta = current - root.netPrevBytes;
        root.netPrevBytes = current;
        if (root.burstArmed && delta > 1.5 * 1024 * 1024) {
            root.burstArmed = false;
            shell.netBurst();
            burstCooldown.restart();
        }
    }

    Connections {
        target: root.telemetry

        function onNetworkBytesChanged() {
            root._updateNetworkBurst();
        }
    }

    Connections {
        target: root.shell

        function onIsIdleChanged() {
            if (!root.shell.isIdle)
                root.netPrevBytes = -1;
        }
    }

}
