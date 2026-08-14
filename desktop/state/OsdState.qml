import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    required property var shell
    required property var telemetry

    property bool osdVisible: false
    property string osdKind: "" // volume | brightness | kbd-brightness | caps | mic | touchpad
    property int osdValue: 0
    property bool osdMuted: false
    property bool osdActive: false
    property string osdLabel: ""
    property string osdScreen: ""

    property bool _lastCaps: false
    property bool _capsSeeded: false

    // Prefer the internal panel backlight on eDP/LVDS; otherwise walk sysfs in
    // Omarchy order (amdgpu → intel → acpi → nvidia).
    readonly property string _brightnessDeviceScript: "focus=$(hyprctl monitors -j 2>/dev/null | jq -r '.[] | select(.focused) | .name' 2>/dev/null); " + "device=\"\"; " + "if [[ \"$focus\" == eDP* || \"$focus\" == LVDS* ]] && [ -e /sys/class/backlight/intel_backlight ]; then device=intel_backlight; " + "else for c in amdgpu_bl* intel_backlight acpi_video* nvidia_*; do " + "[ -e \"/sys/class/backlight/$c\" ] && device=\"$c\" && break; done; fi"

    readonly property string _kbdLedScript: "for c in /sys/class/leds/*kbd_backlight*; do " + "[ -e \"$c\" ] && basename \"$c\" && break; done"

    readonly property string _touchpadStatePath: Quickshell.env("HOME") + "/.local/state/omarchy/toggles/hypr/touchpad-disabled.conf"

    function _screenName() {
        const name = shell.chromeState.focusedScreenName();
        return name.length > 0 ? name : shell.chromeState.focusedMonitorName;
    }

    function show(kind, value, muted, label, active) {
        root.osdKind = kind;
        root.osdValue = Math.max(0, Math.min(100, Math.round(value)));
        root.osdMuted = !!muted;
        root.osdLabel = label || "";
        root.osdActive = active !== undefined ? !!active : false;
        root.osdScreen = root._screenName();
        root.osdVisible = true;
        hideTimer.restart();
    }

    function showBar(kind, value, muted) {
        root.show(kind, value, muted, "", false);
    }

    function showStatus(kind, label, active) {
        root.show(kind, active ? 100 : 0, false, label, active);
    }

    function hide() {
        root.osdVisible = false;
    }

    function volumeRaise() { root.volumeAdjust("raise"); }
    function volumeLower() { root.volumeAdjust("lower"); }
    function volumeMute() { root.volumeAdjust("mute"); }
    function volumeUp1() { root.volumeAdjust("+1"); }
    function volumeDown1() { root.volumeAdjust("-1"); }
    function brightnessUp(step) { root.brightnessAdjust(step); }
    function brightnessDown(step) { root.brightnessAdjust(-step); }
    function brightnessMax() { root.brightnessSet(100); }
    function brightnessMin() { root.brightnessSet(1); }
    function kbdBrightnessUp() { root.kbdBrightnessAdjust("up"); }
    function kbdBrightnessDown() { root.kbdBrightnessAdjust("down"); }
    function kbdBrightnessCycle() { root.kbdBrightnessAdjust("cycle"); }
    function micMuteToggle() {
        const muted = shell.audioState.toggleMicrophoneMute();
        if (muted === null)
            return;
        root.showStatus("mic", muted ? "Mic muted" : "Mic on", !muted);
    }
    function touchpadToggle() { root.touchpadAdjust("toggle"); }
    function touchpadOn() { root.touchpadAdjust("on"); }
    function touchpadOff() { root.touchpadAdjust("off"); }

    function volumeAdjust(mode) {
        if (mode === "mute") {
            const muted = shell.audioState.toggleMute();
            if (muted !== null)
                root.showBar("volume", shell.audioState.audioVol, muted);
            return;
        }

        let delta = 0;
        if (mode === "raise")
            delta = 5;
        else if (mode === "lower")
            delta = -5;
        else if (mode === "+1")
            delta = 1;
        else if (mode === "-1")
            delta = -1;
        else
            return;

        const volume = Math.max(0, Math.min(150, shell.audioState.audioVol + delta));
        shell.audioState.setVolume(volume);
        root.showBar("volume", volume, shell.audioState.audioMuted);
    }

    function brightnessSet(target) {
        const pct = Math.max(1, Math.min(100, Math.round(target)));
        root.showBar("brightness", pct, false);
        root._runBrightnessProbe("omarchy-brightness-display " + pct + "%");
    }

    function brightnessAdjust(delta) {
        const step = Math.round(delta);
        if (step === 0)
            return;

        const est = Math.max(1, Math.min(100, shell.displayState.brightnessPct + step));
        root.showBar("brightness", est, false);

        const arg = step > 0 ? "+" + step + "%" : (-step) + "%-";
        root._runBrightnessProbe("omarchy-brightness-display " + arg);
    }

    function _runBrightnessProbe(adjustCmd) {
        brightnessProbe.command = ["bash", "-c", adjustCmd + " >/dev/null 2>&1; " + root._brightnessDeviceScript + "; " + "pct=$(brightnessctl -d \"$device\" -m 2>/dev/null | cut -d',' -f4 | tr -d '%'); " + "printf '%s' \"${pct:-0}\""];
        brightnessProbe.running = false;
        brightnessProbe.running = true;
    }

    function kbdBrightnessAdjust(direction) {
        kbdBrightnessProbe.command = ["bash", "-c", "device=$(" + root._kbdLedScript + "); " + "[ -n \"$device\" ] || exit 1; " + "max=$(brightnessctl -d \"$device\" max 2>/dev/null); " + "cur=$(brightnessctl -d \"$device\" get 2>/dev/null); " + "step=$(( max / 10 )); [ \"$step\" -lt 1 ] && step=1; " + "dir=\"" + direction + "\"; " + "if [ \"$dir\" = cycle ]; then n=$((cur + step)); [ \"$n\" -gt \"$max\" ] && n=0; " + "elif [ \"$dir\" = up ]; then n=$((cur + step)); [ \"$n\" -gt \"$max\" ] && n=$max; " + "else n=$((cur - step)); [ \"$n\" -lt 0 ] && n=0; fi; " + "brightnessctl -d \"$device\" set \"$n\" >/dev/null; " + "pct=$(( n * 100 / max )); printf '%s' \"$pct\""];
        kbdBrightnessProbe.running = false;
        kbdBrightnessProbe.running = true;
    }

    function touchpadAdjust(mode) {
        touchpadProbe.command = ["bash", "-c", "device=$(omarchy-hw-touchpad 2>/dev/null || true); " + "[ -n \"$device\" ] || exit 1; " + "state=\"" + JSON.stringify(root._touchpadStatePath) + "\"; " + "action=\"" + mode + "\"; " + "enable() { hyprctl keyword \"device[$device]:enabled\" true >/dev/null; rm -f \"$state\"; echo enabled; }; " + "disable() { hyprctl keyword \"device[$device]:enabled\" false >/dev/null; mkdir -p \"$(dirname \"$state\")\"; " + "printf 'device {\\n    name = %s\\n    enabled = false\\n}\\n' \"$device\" > \"$state\"; echo disabled; }; " + "case \"$action\" in on) enable;; off) disable;; toggle) if [ -f \"$state\" ]; then enable; else disable; fi;; esac"];
        touchpadProbe.running = false;
        touchpadProbe.running = true;
    }

    Timer {
        id: hideTimer

        interval: 1200
        onTriggered: root.hide()
    }

    Process {
        id: brightnessProbe

        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                const pct = parseInt(this.text.trim(), 10);
                if (isNaN(pct))
                    return;

                root.showBar("brightness", pct, false);
                shell.displayState.brightnessPct = pct;
            }
        }
    }

    Process {
        id: kbdBrightnessProbe

        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                const pct = parseInt(this.text.trim());
                if (isNaN(pct))
                    return;

                root.showBar("kbd-brightness", pct, false);
            }
        }
    }

    Process {
        id: touchpadProbe

        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                const state = this.text.trim();
                if (state === "enabled")
                    root.showStatus("touchpad", "Touchpad on", true);
                else if (state === "disabled")
                    root.showStatus("touchpad", "Touchpad off", false);
            }
        }
    }

    function _syncCapsLock() {
        if (!telemetry.capsLockKnown)
            return;
        const on = telemetry.capsLock;
        if (!root._capsSeeded) {
            root._capsSeeded = true;
            root._lastCaps = on;
            return;
        }
        if (on === root._lastCaps)
            return;

        root._lastCaps = on;
        root.showStatus("caps", on ? "Caps on" : "Caps off", on);
    }

    Connections {
        target: root.telemetry

        function onCapsLockChanged() {
            root._syncCapsLock();
        }

        function onCapsLockKnownChanged() {
            root._syncCapsLock();
        }
    }
}
