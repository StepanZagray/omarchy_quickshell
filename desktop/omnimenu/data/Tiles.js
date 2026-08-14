.pragma library

// Static base list for the Quick-mode tile grid. Order matches the
// Samsung-style quick panel - most glanced (battery/audio/wifi/bt)
// first. The Repeater's 12 delegates are built once from this array and
// never torn down; per-tile live data lives in the parallel `dyn` map
// the QuickContainer builds from navbar telemetry on every tick.
var base = [
    { key: "battery",     keywords: "battery power charge plugged ac percent watt",
      action: "omarchy-menu power" },
    { key: "audio",       keywords: "audio sound speaker volume mute pulse pipewire",
      action: "omarchy-launch-audio", longAction: "pamixer -t" },
    { key: "network",     keywords: "wifi wireless network internet ssid signal ethernet eth",
      action: "omarchy-launch-wifi" },
    { key: "bluetooth",   keywords: "bluetooth bt pair device headset speaker keyboard",
      action: "omarchy-launch-bluetooth" },
    { key: "display",     keywords: "display monitor brightness warmth gamma night light blue temperature dim",
      action: "qs -c desktop ipc call display toggle",
      longAction: "qs -c desktop ipc call display reset" },
    { key: "aether",      keywords: "aether theme blueprint palette swatch picker wallpaper",
      action: "qs -c desktop ipc call aether toggle",
      longAction: "sh -c 'aether --generate \"$(aether --random-wallpaper)\"'" },
    { key: "cpu",         keywords: "cpu processor memory monitor btop top htop performance load",
      action: "omarchy-launch-or-focus-tui btop" },
    { key: "calendar",    keywords: "calendar date month day today schedule planner",
      action: "qs -c desktop ipc call calendar toggle" },
    { key: "screenshots", keywords: "screenshots shots browse pictures captures images gallery",
      action: "qs -c desktop ipc call screenshots toggle",
      longAction: "omarchy-capture-screenshot" },
    { key: "videos",      keywords: "videos films clips recordings browse gallery library",
      action: "qs -c desktop ipc call videos toggle" },
    { key: "power",       keywords: "power menu suspend hibernate logout restart shutdown lock",
      action: "qs -c desktop ipc call power open" }
];

// Build the per-tile dynamic map (glyph/label/sub/tone) from live
// navbar state. Caller passes the navbar instance; this function does
// not retain it. Returns {} when navbar is missing so delegate
// bindings can still chain `.glyph`/`.sub` reads via `({}).foo`.
function buildDyn(n) {
    if (!n) return ({});
    const power = n.powerState;
    const audio = n.audioState;
    const connectivity = n.connectivityState;
    const display = n.displayState;
    const system = n.systemStateModel;
    const chargingTag = power.batState === "Charging"    ? " · CHARGING"
                      : power.batState === "Full"        ? " · FULL"
                      : power.batState === "Not charging" ? " · PLUGGED"
                      : "";
    return {
        battery: {
            glyph: power.batteryIcon(),
            label: "BATTERY",
            sub: power.batVal + "%" + chargingTag
                 + (power.batPower >= 0.05
                    ? "  " + power.batPower.toFixed(1) + "W"
                    : ""),
            tone: power.batVal <= 10 ? n.seal
                                     : power.batVal <= 20 ? n.indigo
                                                          : n.ink
        },
        audio: {
            glyph: audio.audioIcon,
            label: "AUDIO",
            sub: audio.audioMuted ? "MUTED" : (audio.audioVol + "%"),
            tone: audio.audioMuted ? n.seal : n.ink
        },
        network: {
            glyph: connectivity.netIcon,
            label: connectivity.netKind === "wifi" ? "WI-FI"
                   : connectivity.netKind === "eth"  ? "ETHERNET"
                                                     : "OFFLINE",
            sub: connectivity.netKind === "wifi"
                 ? ((connectivity.wifiSsid || "(hidden)") + " · " + connectivity.wifiSignal + "%")
                 : connectivity.netKind === "eth" ? "CONNECTED" : "—",
            tone: connectivity.netKind === "none" ? n.inkDeep : n.ink
        },
        bluetooth: {
            glyph: connectivity.btIcon,
            label: "BLUETOOTH",
            sub: !connectivity.btPowered ? "OFF"
                                         : (connectivity.btCount > 0 ? connectivity.btCount + " CONN" : "ON"),
            tone: !connectivity.btPowered ? n.inkDeep : n.ink
        },
        display: {
            glyph: n.icoDisplay,
            label: "DISPLAY",
            sub: display.brightnessPct + "%"
                 + (display.warmthK < 6500 ? "  " + display.warmthK + "K" : ""),
            tone: (display.warmthK < 6500 || display.gammaPct !== 100 || display.brightnessPct < 100)
                  ? n.seal : n.ink
        },
        aether:      { glyph: n.icoAether, label: "AETHER", sub: "THEMES", tone: n.ink },
        cpu: {
            glyph: "󰍛",
            label: "CPU",
            sub: Math.round(system.cpuVal) + "%",
            tone: system.cpuVal > 80 ? n.seal : n.ink
        },
        calendar:    { glyph: "󰃭",          label: "CALENDAR",    sub: power.dd + " " + power.mon, tone: n.ink },
        screenshots: { glyph: n.icoCamera,  label: "SHOTS",       sub: "BROWSE",           tone: n.ink },
        videos:      { glyph: n.icoFilm,    label: "VIDEOS",      sub: "BROWSE",           tone: n.ink },
        power:       { glyph: n.icoPower,   label: "POWER",       sub: "MENU",             tone: n.ink }
    };
}
