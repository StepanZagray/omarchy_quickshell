import QtQuick
import Quickshell
import Quickshell.Wayland
import "services" as Services
import "shell" as Shell
import "state" as State

// Desktop shell facade. The taskbar lives in bar/Bar.qml; this file owns
// shared state, popups, OSD, and layer wiring. Bars and popups bind to `root.*`.
Item {
    id: root

    required property var theme
    // Domain state is public. New UI should bind through these objects instead
    // of extending the flat pass-through facade below.
    readonly property alias chromeState: chrome
    readonly property alias workspaceState: workspaces
    readonly property alias powerState: power
    readonly property alias systemStateModel: systemState
    readonly property alias connectivityState: connectivity
    readonly property alias audioState: audio
    readonly property alias osdState: osd
    readonly property alias inputState: input
    readonly property alias displayState: display
    readonly property alias mediaState: media
    readonly property alias captureState: capture
    readonly property alias aetherState: aether
    readonly property alias calendarState: calendar
    readonly property alias weatherState: weather
    readonly property color paper: theme.paper
    readonly property color ink: theme.ink
    readonly property color inkDeep: theme.inkDeep
    readonly property color sumi: theme.inkDeep
    readonly property color indigo: theme.indigo
    readonly property color green: theme.green
    readonly property color seal: theme.seal
    readonly property color bg: theme.bg
    readonly property color fg: theme.fg
    readonly property color muted: theme.muted
    readonly property color accent: theme.accent
    readonly property color warn: theme.warn
    readonly property color sep: theme.sep
    readonly property color rowHi: theme.rowHi
    readonly property color rowSel: theme.rowSel
    readonly property string serif: theme.serif
    readonly property string mono: theme.mono
    readonly property int frameCornerRadius: theme.frameCornerRadius
    readonly property int contentCornerRadius: theme.contentCornerRadius
    readonly property real contentCornerPower: theme.contentCornerPower
    readonly property bool round: theme.round
    readonly property int animationDuration: theme.animationDuration
    readonly property int space1: theme.space1
    readonly property int space2: theme.space2
    readonly property int space3: theme.space3
    readonly property int space4: theme.space4
    readonly property int popupPadX: theme.popupPadX
    readonly property int popupPadY: theme.popupPadY
    readonly property int popupPadBottom: theme.popupPadBottom
    readonly property int popupSectionGap: theme.popupSectionGap
    readonly property int popupAnchorGap: theme.popupAnchorGap
    readonly property int shellInset: theme.shellInset
    // Native system menu visibility. The actions themselves continue to use
    // Omarchy's system commands so only the presentation layer lives here.
    property bool powerMenuVisible: false
    readonly property var notificationModel: notificationService.notifications
    readonly property int notificationCount: notificationService.notifications.values.length
    readonly property bool notificationsSilent: notificationService.silent
    readonly property string icoOmarchy: String.fromCodePoint(59648)
    readonly property string icoBtOn: String.fromCodePoint(62100)
    readonly property string icoVol1: String.fromCodePoint(61478)
    readonly property string icoVol2: String.fromCodePoint(61479)
    readonly property string icoVol3: String.fromCodePoint(61480)
    readonly property string icoMute: String.fromCodePoint(61160)
    readonly property string icoCamera: String.fromCodePoint(983296)
    readonly property string icoRefresh: String.fromCodePoint(984144)
    readonly property string icoDisplay: String.fromCodePoint(983929)
    readonly property string icoSun: String.fromCodePoint(984473)
    readonly property string icoPower: String.fromCodePoint(984101)
    readonly property string icoAether: String.fromCodePoint(984024)
    readonly property string icoFilm: String.fromCodePoint(983601)
    readonly property string icoSearch: String.fromCodePoint(983881)
    readonly property string icoUpdate: String.fromCodePoint(61473)
    readonly property string icoPlug: String.fromCodePoint(984741)
    readonly property string icoMusic: String.fromCodePoint(61441)
    readonly property string icoPlay: String.fromCodePoint(61515)
    readonly property string icoPause: String.fromCodePoint(61516)
    readonly property string icoCaps: String.fromCodePoint(983822)
    readonly property string icoLanguage: String.fromCodePoint(984522)
    readonly property string icoMic: String.fromCodePoint(61744)
    readonly property string icoMicMute: String.fromCodePoint(61745)
    readonly property string icoTouchpad: String.fromCodePoint(983833)
    readonly property string icoTouchpadOff: String.fromCodePoint(983832)
    readonly property string icoKbd: String.fromCodePoint(61724)
    // Bar thickness and the matching frame cutout on the bar edge. Keep these
    // in sync — Bar.exclusiveZone and FrameBorder bar-side cuts both read this.
    readonly property int barHeight: 28
    readonly property int barInset: barHeight
    readonly property bool isIdle: idleMonitor.isIdle

    signal paletteToggleRequested()
    signal popupOpening()
    signal netBurst()

    // One user-invoked popup at a time. OSD, notifications, and tooltips are
    // transient overlays rather than interactive popups, so they are excluded.
    function closePopupsExcept(keep) {
        if (keep !== "calendar")
            calendar.calendarVisible = false;

        if (keep !== "media")
            media.mediaVisible = false;

        if (keep !== "power")
            powerMenuVisible = false;

        if (keep !== "system")
            systemState.systemVisible = false;

        if (keep !== "screenshots")
            capture.screenshotsVisible = false;

        if (keep !== "videos")
            capture.videosVisible = false;

        if (keep !== "display")
            display.displayVisible = false;

        if (keep !== "aether")
            aether.aetherVisible = false;

    }

    function closeAllPopups() {
        closePopupsExcept("");
    }

    function preparePopup(kind) {
        closePopupsExcept(kind);
        popupOpening();
    }

    function openPowerMenu() {
        preparePopup("power");
        // Always pin to the focused monitor — power opens via IPC/keybind, not
        // a bar click, so a leftover popupAnchorScreen from calendar/media would
        // otherwise keep it on the wrong display.
        const screen = chrome.focusedScreenName();
        chrome.popupAnchorScreen = screen;
        chrome.frameWidgetScreen = screen;
        powerMenuVisible = true;
    }

    function togglePowerMenu() {
        if (powerMenuVisible)
            powerMenuVisible = false;
        else
            openPowerMenu();
    }

    function workspaceLabel(n) {
        return String(n);
    }

    // Cards listen and play close glitch before the notification is actually
    // dropped from the tracked model (which would destroy the delegate).
    signal notificationCloseRequested(var notification, string reason)

    function requestCloseNotification(notification, reason) {
        if (!notification)
            return;
        const r = reason || "dismiss";
        if (r === "dismiss")
            notificationService.lastDismissed = notificationService.snapshot(notification);
        root.notificationCloseRequested(notification, r);
    }

    function finalizeNotificationClose(notification, reason) {
        if (!notification)
            return;
        if (reason === "expire")
            notification.expire();
        else
            notification.dismiss();
    }

    function dismissLastNotification() {
        const list = notificationService.values();
        if (list.length === 0)
            return;
        root.requestCloseNotification(list[list.length - 1], "dismiss");
    }

    function dismissAllNotifications() {
        const list = notificationService.values().slice();
        if (list.length === 0)
            return;
        // Preserve prior restore target: most recent card, not the last closed.
        notificationService.lastDismissed = notificationService.snapshot(list[list.length - 1]);
        for (let i = list.length - 1; i >= 0; i--)
            root.notificationCloseRequested(list[i], "dismiss");
    }

    function invokeLastNotification() {
        notificationService.invokeLast();
    }

    function restoreLastNotification() {
        notificationService.restoreLast();
    }

    function toggleNotificationSilence() {
        notificationService.toggleSilent();
    }

    function invokeNotification(notification) {
        notificationService.invoke(notification);
    }

    function openSystem() {
        preparePopup("system");
        systemState.openSystem();
    }

    function openDisplay() {
        preparePopup("display");
        display.openDisplay();
    }

    function openMedia(screenName) {
        preparePopup("media");
        media.openMedia(screenName);
    }

    function openScreenshots() {
        preparePopup("screenshots");
        capture.openScreenshots();
    }

    function openVideos() {
        preparePopup("videos");
        capture.openVideos();
    }

    function openAether() {
        preparePopup("aether");
        aether.openAether();
    }

    function openCalendar(screenName) {
        preparePopup("calendar");
        calendar.openCalendar(screenName);
    }

    // Launch-and-forget commands have no shared Process state, so two actions
    // can overlap without either one terminating the other. Array commands
    // avoid a shell; existing string callers retain shell syntax support.
    function run(command) {
        if (Array.isArray(command))
            Quickshell.execDetached(command);
        else if (command !== undefined && command !== null && String(command).length > 0)
            Quickshell.execDetached(["bash", "-c", String(command)]);
    }

    // ---------- Notifications ----------
    Services.NotificationService {
        id: notificationService
    }

    // ---------- Placement / chrome ----------
    State.ChromeState {
        id: chrome

        shell: root
    }

    // ---------- Workspace state ----------
    State.WorkspaceState {
        id: workspaces
    }

    // One persistent, idle-aware reader replaces the short-lived processes
    // previously spawned for CPU, memory, network and Caps Lock polling.
    State.KernelTelemetry {
        id: kernelTelemetry

        shell: root
    }

    // ---------- Telemetry / system ----------
    State.PowerState {
        id: power

        shell: root
    }

    State.SystemState {
        id: systemState

        shell: root
        telemetry: kernelTelemetry
    }

    // ---------- Connectivity ----------
    State.ConnectivityState {
        id: connectivity

        shell: root
        telemetry: kernelTelemetry
    }

    // ---------- Audio ----------
    State.AudioState {
        id: audio

        shell: root
    }

    // ---------- OSD (volume / brightness toasts; see popups/OsdPopup.qml) ----------
    State.OsdState {
        id: osd

        shell: root
        telemetry: kernelTelemetry
    }

    // ---------- Input / keyboard layout ----------
    State.InputState {
        id: input

        shell: root
    }

    // ---------- Display ----------
    State.DisplayState {
        id: display

        shell: root
    }

    // ---------- Media ----------
    State.MediaState {
        id: media

        shell: root
    }

    // ---------- Screenshots / videos ----------
    State.CaptureState {
        id: capture
    }

    // ---------- Aether ----------
    State.AetherState {
        id: aether

        shell: root
    }

    // ---------- Calendar ----------
    State.CalendarState {
        id: calendar

        shell: root
    }

    // ---------- Weather ----------
    State.WeatherState {
        id: weather

        shell: root
    }

    // ---------- Idle dim ----------
    IdleMonitor {
        id: idleMonitor

        enabled: true
        timeout: 60
        respectInhibitors: true
    }

    Shell.DesktopSurfaces {
        shell: root
        osd: osd
    }

    Shell.DesktopIpc {
        shell: root
        osd: osd
    }

}
