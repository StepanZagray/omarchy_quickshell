import QtQuick
import Quickshell
import Quickshell.Services.UPower

Item {
    id: root

    required property var shell

    readonly property var _battery: UPower.displayDevice
    readonly property int batVal: _battery.ready && _battery.isLaptopBattery
                                      ? Math.round(_battery.percentage * 100)
                                      : 0
    readonly property string batState: root._batteryState(_battery.state)
    readonly property real batPower: _battery.ready ? Math.abs(_battery.changeRate) : 0
    readonly property string hh: Qt.formatDateTime(clock.date, "HH")
    readonly property string mm: Qt.formatDateTime(clock.date, "mm")
    readonly property string dd: Qt.formatDateTime(clock.date, "dd")
    readonly property string mon: Qt.formatDateTime(clock.date, "MMM")
    readonly property string powerProfile: root._profileName(PowerProfiles.profile)
    readonly property var powerProfiles: PowerProfiles.hasPerformanceProfile
                                         ? ["power-saver", "balanced", "performance"]
                                         : ["power-saver", "balanced"]

    function _batteryState(state) {
        switch (state) {
        case UPowerDeviceState.Charging:
            return "Charging";
        case UPowerDeviceState.Discharging:
            return "Discharging";
        case UPowerDeviceState.Empty:
            return "Empty";
        case UPowerDeviceState.FullyCharged:
            return "Full";
        case UPowerDeviceState.PendingCharge:
        case UPowerDeviceState.PendingDischarge:
            return "Not charging";
        default:
            return "Unknown";
        }
    }

    function _profileName(profile) {
        switch (profile) {
        case PowerProfile.PowerSaver:
            return "power-saver";
        case PowerProfile.Performance:
            return "performance";
        default:
            return "balanced";
        }
    }

    function setPowerProfile(name) {
        if (name === "power-saver")
            PowerProfiles.profile = PowerProfile.PowerSaver;
        else if (name === "balanced")
            PowerProfiles.profile = PowerProfile.Balanced;
        else if (name === "performance" && PowerProfiles.hasPerformanceProfile)
            PowerProfiles.profile = PowerProfile.Performance;
    }

    function batteryIcon() {
        if (root.batState === "Charging" || root.batState === "Full" || root.batState === "Not charging")
            return shell.icoPlug;

        const charge = root.batVal;
        const icons = ["󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"];
        return icons[Math.min(9, Math.floor(charge / 10))];
    }

    SystemClock {
        id: clock

        precision: SystemClock.Seconds
    }
}
