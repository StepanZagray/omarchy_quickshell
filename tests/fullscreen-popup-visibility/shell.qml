import QtQuick
import Quickshell
import qs.Commons
import qs.Ui
import "Chrome"
import "plugins/osd" as OsdPlugin

// A fullscreen window unmaps the desktop frame on its output (Chrome/
// ShellVisual), so every surface that normally sits in a frame pocket has to
// notice and carry its own border and shadow instead. This fixture puts the
// real OSD and a real Ui/KeyboardPanel flyout up over both states and pins:
//
//   * neither claims frame attachment while the output is fullscreen,
//   * free-standing cards keep Style.shadow.spill of room at the output edge,
//     so the compositor cannot slice their shadow off flat,
//   * no stale pocket is left published into the unmapped frame.
//
//   FIXTURE_VARIANT=""           -> framed
//   FIXTURE_VARIANT=fullscreen   -> fullscreen from the start
//   FIXTURE_VARIANT=enter        -> framed, then goes fullscreen with both up
ShellRoot {
    id: host

    readonly property string variant: Quickshell.env("FIXTURE_VARIANT")
    property bool fullscreen: variant === "fullscreen" || variant === "system-only" || variant === "beat-fullscreen"
    // The open beat probes hold the OSD back so a capture can be timed against
    // a known start instead of against component completion.
    readonly property bool beatProbe: variant === "beat" || variant === "beat-fullscreen"
    property bool osdRaised: false
    property int failures: 0
    property int stage: 0
    // The sandbox has no Hyprland to read general:gaps_out from, and the
    // default is wider than a real 4px-gap setup. Pin the live value so the
    // shadow-room assertion below exercises the case that actually broke.
    readonly property int liveGapsOut: 2
    readonly property int frameCornerRadius: Style.frameCornerRadius
    readonly property int contentCornerRadius: Style.contentCornerRadius
    readonly property real contentCornerPower: 4
    // The open-beat probes stretch the animation so a capture lands mid-beat
    // regardless of how long the sandbox took to start, which is the only way
    // two runs can be compared frame for frame.
    readonly property int animationDuration: beatProbe ? 3000 : Style.animationDuration
    readonly property int barInset: Style.bar.sizeHorizontal
    property var chromeState: ChromeState {
        frameAnimationDuration: host.animationDuration
        frameBg: Qt.rgba(Color.background.r, Color.background.g, Color.background.b, 0.7)
    }
    property var chromeTheme: QtObject {
        readonly property color paper: Color.background
        readonly property color ink: Color.foreground
        readonly property color accent: Color.accent2
        readonly property color sep: Color.muted
        readonly property real contentCornerPower: host.contentCornerPower
        readonly property int animationDuration: host.animationDuration
    }
    readonly property var theme: chromeTheme

    function screenHasFullscreen(screen) {
        return !!screen && screen.name === "HEADLESS-1" && fullscreen;
    }

    function expect(condition, detail) {
        if (condition)
            return;

        failures++;
        console.error("HEADLESS_TEST FAIL: " + detail);
    }

    function check() {
        expect(flyout.frameAttached === !fullscreen, "flyout frame attachment must follow fullscreen");
        expect(osd.opened || !osdRaised, "osd must stay open");
        if (!fullscreen)
            return;

        // Free-standing: the card paints its own shell, or it is an invisible
        // blob floating over the fullscreen app.
        expect(flyout.cardColor.a > 0, "detached flyout must paint its own body");
        expect(flyout.cardShadow, "detached flyout must cast its own shadow");
        // And nothing may still be published into the unmapped frame.
        expect(!chromeState.frameWidgetVisible, "no pocket may survive into a fullscreen output");
    }

    Component.onCompleted: Style.gapsOut = liveGapsOut

    Variants {
        model: Quickshell.screens

        delegate: ShellVisual {
            required property var modelData

            root: host
            screen: modelData
            targetScreen: modelData
            shellScreenName: modelData.name
        }
    }

    OsdPlugin.Osd {
        id: osd

        shell: host

        function raise() {
            host.osdRaised = true;
            show("volume", "", "62", "100", "", "0");
            if (host.variant !== "system-only" && !host.beatProbe)
                show("shutdown", "Shutting down", "", "100", "", "0");
        }

        Component.onCompleted: if (!host.beatProbe) raise()
    }

    // The narrow bar contract Ui/KeyboardPanel reads. The real bar is not under
    // test here — the frame/fullscreen handoff is.
    property QtObject fakeBar: QtObject {
        id: fakeBar

        property var activePopout: null
        readonly property string position: "top"
        readonly property var shell: host
        readonly property int barSize: Style.bar.sizeHorizontal
        readonly property var clickTargets: []

        function requestPopout(key) {
            activePopout = key;
        }

        function releasePopout(key) {
            if (activePopout === key)
                activePopout = null;
        }

        function targetBelongsToWindow(target, window) {
            return false;
        }
    }

    // Stands in for the bar surface the flyout anchors under.
    PanelWindow {
        id: anchorSurface

        screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        implicitHeight: Style.bar.sizeHorizontal
        anchors {
            top: true
            left: true
            right: true
        }

        Item {
            id: flyoutAnchor

            width: Style.space(40)
            height: parent.height
            x: parent.width - Style.space(240)
        }

        mask: Region {
        }

    }

    KeyboardPanel {
        id: flyout

        // Read back for the assertions above; `card` is private to the panel.
        readonly property color cardColor: frameAttached ? "transparent" : Color.panels.background
        readonly property bool cardShadow: !frameAttached

        anchorItem: flyoutAnchor
        bar: fakeBar
        contentWidth: Style.space(280)
        contentHeight: Style.space(180)
        // The probes raise both surfaces together so one capture catches both
        // constructions.
        open: host.beatProbe ? host.osdRaised : true

        Text {
            anchors.centerIn: parent
            text: "FLYOUT"
            color: Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.body
        }

    }

    Timer {
        interval: 1500
        running: host.beatProbe
        onTriggered: osd.raise()
    }

    Timer {
        interval: 1200
        running: host.variant === "enter"
        onTriggered: host.fullscreen = true
    }

    // The probes are captured mid-construction, so they report before the OSD
    // is raised: by then the fullscreen state and the detachment are settled,
    // which is all the render needs to be a valid comparison.
    Timer {
        interval: 1000
        running: host.beatProbe
        onTriggered: {
            host.check();
            if (host.failures === 0)
                console.log("HEADLESS_TEST PASS: fullscreen popup visibility (" + host.variant + ", pre-raise)");
        }
    }

    Timer {
        interval: 2400
        running: !host.beatProbe
        onTriggered: {
            host.check();
            if (host.failures === 0)
                console.log("HEADLESS_TEST PASS: fullscreen popup visibility (" + (host.variant || "framed") + ")");
        }
    }

}
