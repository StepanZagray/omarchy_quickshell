import "OsdModel.js" as OsdModel
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons

// Presentation source: omarchy_quickshell@0584eb5, OsdPopup.qml.
// The IPC/model contract remains Quattro's, so existing volume, brightness,
// media, and status producers do not need compatibility shims.
//
// OsdModel.channelFor reserves the bottom-right system chip for volume and
// brightness meters. All messages and other progress requests use the notice
// at bottom centre, including shutdown and other system status.
//
// The two channels are independent (see OsdChannel): each keeps its own
// payload and dwell timer, so a volume nudge cannot wipe a sticky launcher
// notice and vice versa.
Item {
    id: root

    property var shell: null
    readonly property OsdChannel system: OsdChannel {
    }
    readonly property OsdChannel notice: OsdChannel {
    }
    // The plugin contract the shell reads through `isPluginOpen`.
    readonly property bool opened: system.opened || notice.opened
    readonly property color ink: shell ? shell.chromeTheme.ink : Color.panels.text
    readonly property color seal: shell ? shell.chromeTheme.accent : Color.accent
    readonly property string mono: Style.font.family

    function iconFor(name, percent) {
        return OsdModel.iconFor(name, percent);
    }

    function focusedScreenName() {
        var monitor = Hyprland.focusedMonitor;
        if (monitor && monitor.name)
            return String(monitor.name);

        return Quickshell.screens.length > 0 ? String(Quickshell.screens[0].name) : "";
    }

    function show(iconName, rawMessage, rawValue, rawMax, rawProgressText, rawDuration) {
        var next = OsdModel.stateForShow(iconName, rawMessage, rawValue, rawMax, rawProgressText, rawDuration);
        var channel = next.channel === "system" ? system : notice;
        channel.show(next, focusedScreenName());
    }

    function open(payloadJson) {
        try {
            var payload = JSON.parse(payloadJson || "{}");
            show(payload.icon || "", payload.message || "", payload.value === undefined ? "" : String(payload.value), payload.max === undefined ? "100" : String(payload.max), payload.progressText || "", payload.duration === undefined ? "1200" : String(payload.duration));
        } catch (error) {
            console.warn("osd.open: invalid payload", error);
        }
    }

    // `close` has always meant "dismiss the OSD", and callers that send it —
    // the launcher after its app appears, shell.hide() — have no channel to
    // name, so it clears both.
    function close() {
        system.close();
        notice.close();
    }

    IpcHandler {
        function show(payloadJson: string) : string {
            root.open(payloadJson);
            return "ok";
        }

        function close() : string {
            root.close();
            return "ok";
        }

        function state() : string {
            return root.opened ? "open" : "closed";
        }

        function ping() : string {
            return "ok";
        }

        target: "osd"
    }

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: panel

            required property var modelData
            readonly property bool systemOnScreen: root.system.targetScreenName === "" || modelData.name === root.system.targetScreenName
            readonly property bool noticeOnScreen: root.notice.targetScreenName === "" || modelData.name === root.notice.targetScreenName
            // While a fullscreen window has the frame unmapped on this screen
            // there is no pocket to sit in, so the chip carries its own shell.
            readonly property bool screenFullscreen: !!root.shell && typeof root.shell.screenHasFullscreen === "function"
                && root.shell.screenHasFullscreen(modelData)
            readonly property bool frameAttached: !!root.shell && !!root.shell.chromeState && !screenFullscreen
            // Free-standing, each card casts its own shadow (OsdCard.shadow)
            // into a surface that stops at the output edge, so it has to keep
            // the tail's room clear or the compositor slices the shadow off
            // flat — the same contract Ui/PanelCard's `edgeInset` keeps.
            // `Style.gapsOut` alone is half of Hyprland's gap (2px on a
            // 4px-gap setup), which pinned the chip into the very corner with
            // its shadow cut on two sides the moment a window went fullscreen.
            readonly property int freeEdgeInset: Math.max(Style.gapsOut, Style.shadow.spill)
            readonly property int frameThickness: frameAttached ? root.shell.chromeState.frameThickness : freeEdgeInset
            readonly property int frameEdgeInset: frameAttached ? Style.space(2) : 0
            readonly property int joinRadius: frameAttached ? root.shell.frameCornerRadius : 0
            // Free-standing only — with no frame to cut into, the notice floats
            // clear of the screen edge by the same inset the chip keeps.
            // Attached, it is flush with the rail it grows out of.
            readonly property int noticeBottomGap: freeEdgeInset
            // Two owners, because the two channels are independent:
            // ChromeState keeps one entry per owner and FrameBorder holds a
            // slot for each live one, so a volume chip in the corner and a
            // notice on the bottom rail are two live pockets at once. Neither
            // owner's publish or clear touches the other's pocket.
            readonly property string chromeOwner: "osd:" + modelData.name
            readonly property string noticeChromeOwner: "osd-notice:" + modelData.name

            // An output's OSD window dies with the output; its pockets must
            // not outlive it in ChromeState.
            Component.onDestruction: {
                if (root.shell && root.shell.chromeState) {
                    root.shell.chromeState.clear(chromeOwner);
                    root.shell.chromeState.clear(noticeChromeOwner);
                }
            }

            // Both cards are cut into the frame: the chip into the bottom-right
            // corner (attachBottom + attachRight), the notice into the bottom
            // rail alone (attachBottom only — FrameBorder's "bottom" kind).
            function publishChrome() {
                if (!frameAttached || !screen)
                    return ;

                if (!systemOnScreen || !root.system.opened) {
                    root.shell.chromeState.clear(chromeOwner);
                    return ;
                }
                if (!OsdModel.canPublishGeometry(panel.width, panel.height, systemCard.x, systemCard.y, systemCard.width, systemCard.height))
                    return ;

                root.shell.chromeState.publish(chromeOwner, screen.name, systemCard.x, systemCard.y, systemCard.width, systemCard.height, false, true, true, systemCard.resizing);
            }

            function publishNoticeChrome() {
                if (!frameAttached || !screen)
                    return ;

                if (!noticeOnScreen || !root.notice.opened) {
                    root.shell.chromeState.clear(noticeChromeOwner);
                    return ;
                }
                if (!OsdModel.canPublishGeometry(panel.width, panel.height, noticeCard.x, noticeCard.y, noticeCard.width, noticeCard.height))
                    return ;

                root.shell.chromeState.publish(noticeChromeOwner, screen.name, noticeCard.x, noticeCard.y, noticeCard.width, noticeCard.height, false, false, true, noticeCard.resizing);
            }

            // Detaching mid-OSD (a window went fullscreen while the chip was
            // up) must drop the pocket, or the frame would return with a
            // stale one until the next publication.
            onFrameAttachedChanged: {
                if (!frameAttached && root.shell && root.shell.chromeState) {
                    root.shell.chromeState.clear(chromeOwner);
                    root.shell.chromeState.clear(noticeChromeOwner);
                } else {
                    publishChrome();
                    publishNoticeChrome();
                }
            }

            screen: modelData
            visible: (systemOnScreen && root.system.opened) || (noticeOnScreen && root.notice.opened) || systemCard.busy || noticeCard.busy
            color: "transparent"
            WlrLayershell.namespace: "omarchy-osd"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            onWidthChanged: {
                publishChrome();
                publishNoticeChrome();
            }
            onHeightChanged: {
                publishChrome();
                publishNoticeChrome();
            }

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Connections {
                function onOpenedChanged() {
                    panel.publishChrome();
                }

                function onTargetScreenNameChanged() {
                    panel.publishChrome();
                }

                target: root.system
            }

            Connections {
                function onOpenedChanged() {
                    panel.publishNoticeChrome();
                }

                function onTargetScreenNameChanged() {
                    panel.publishNoticeChrome();
                }

                target: root.notice
            }

            OsdCard {
                id: systemCard

                placement: "corner"
                shell: root.shell
                open: root.system.opened && panel.systemOnScreen
                icon: root.system.icon
                message: root.system.message
                value: root.system.value
                maxValue: root.system.maxValue
                hasProgress: root.system.hasProgress
                ink: root.ink
                seal: root.seal
                iconColor: root.system.inactiveIcon ? root.seal : root.ink
                mono: root.mono
                frameAttached: panel.frameAttached
                joinRadius: panel.joinRadius
                x: Math.round(parent.width - panel.frameThickness - panel.frameEdgeInset - width)
                y: Math.round(parent.height - panel.frameThickness - panel.frameEdgeInset - height)
                settledX: Math.round(parent.width - panel.frameThickness - panel.frameEdgeInset - targetWidth)
                settledY: Math.round(parent.height - panel.frameThickness - panel.frameEdgeInset - targetHeight)
                onXChanged: panel.publishChrome()
                onYChanged: panel.publishChrome()
                onWidthChanged: panel.publishChrome()
                onHeightChanged: panel.publishChrome()
                onDismissed: panel.publishChrome()
            }

            OsdCard {
                id: noticeCard

                placement: "centre"
                shell: root.shell
                open: root.notice.opened && panel.noticeOnScreen
                icon: root.notice.icon
                message: root.notice.message
                value: root.notice.value
                maxValue: root.notice.maxValue
                hasProgress: root.notice.hasProgress
                ink: root.ink
                seal: root.seal
                iconColor: root.notice.inactiveIcon ? root.seal : root.ink
                mono: root.mono
                frameAttached: panel.frameAttached
                // Leave the shadow room the card needs on both sides.
                availableWidth: Math.max(0, parent.width - (Style.shadow.spill + Style.gapsOut) * 2)
                x: Math.round((parent.width - width) / 2)
                // Attached, the card is a pocket growing out of the bottom rail,
                // so it sits flush against it; free-standing, it floats clear.
                y: Math.round(parent.height - (panel.frameAttached ? panel.frameThickness : panel.noticeBottomGap) - height)
                // Where it lands once a message change has finished easing;
                // the content holds still there while the edges move.
                settledX: Math.round((parent.width - targetWidth) / 2)
                settledY: Math.round(parent.height - (panel.frameAttached ? panel.frameThickness : panel.noticeBottomGap) - targetHeight)
                onXChanged: panel.publishNoticeChrome()
                onYChanged: panel.publishNoticeChrome()
                onWidthChanged: panel.publishNoticeChrome()
                onHeightChanged: panel.publishNoticeChrome()
                onDismissed: panel.publishNoticeChrome()
            }

            mask: Region {
            }

        }

    }

}
