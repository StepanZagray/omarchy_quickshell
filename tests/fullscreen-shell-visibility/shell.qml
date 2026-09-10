import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "plugins/bar" as BarPlugin
import "services"
import "Chrome"

// Real native bars and frames; only the compositor's fullscreen policy is
// supplied by the fixture. Two outputs touch vertically, so parking the lower
// bar moves it onto the upper output and changes QWindow.screen under Qt.
ShellRoot {
    id: host

    property bool firstFullscreen: true
    property bool secondFullscreen: false
    property bool surfacesActive: true
    property bool barHidden: false
    property int stage: 0
    property int failures: 0
    readonly property bool captureFullscreen: Quickshell.env("DESIGN_LAB_VARIANT") === "fullscreen"
    readonly property int barInset: Style.bar.sizeHorizontal
    readonly property int frameCornerRadius: Style.frameCornerRadius
    readonly property real contentCornerPower: 4
    property var chromeState: ChromeState { frameBg: Color.background }
    property var chromeTheme: QtObject {
        readonly property color sep: Color.muted
        readonly property color accent: Color.accent
        readonly property color ink: Color.foreground
        readonly property real contentCornerPower: host.contentCornerPower
        readonly property int animationDuration: Style.animationDuration
    }
    readonly property var theme: chromeTheme
    property var registry: BarWidgetRegistry {}

    function screenHasFullscreen(screen) {
        return !!screen && (screen.name === "HEADLESS-1" ? firstFullscreen : secondFullscreen);
    }

    function expect(condition, detail) {
        if (condition) return;
        failures++;
        console.error("HEADLESS_TEST FAIL: stage " + stage + ": " + detail);
    }

    function check() {
        if (!surfacesActive) {
            expect(!barLoader.item && frames.instances.length === 0, "screensaver must unload bars and frames");
            return;
        }
        expect(!!barLoader.item, "bar must be loaded");
        if (!barLoader.item) return;
        var first = Quickshell.screens.find(function(screen) { return screen.name === "HEADLESS-1"; });
        expect(!!first && first.y === (stage === 9 || stage === 10 ? 100 : 0), "output move must reach the requested position");
        var surfaces = barLoader.item.debugBarSurfaces();
        expect(surfaces.length === 2, "one bar surface on each output");
        for (var i = 0; i < surfaces.length; i++) {
            var surface = surfaces[i];
            var name = surface.screen;
            var hidden = barHidden || screenHasFullscreen({name: name});
            expect(surface.visible === !hidden, name + " native bar visibility must recover");
            expect(!surface.parked, name + " bar must never park offscreen");
            expect(surface.topMargin === 0, name + " bar margin must remain at the visible edge");
            expect(surface.exclusionMode === ExclusionMode.Normal, name + " mapped bar must reserve space");
        }
        expect(frames.instances.length === 2, "one frame on each output");
        for (var j = 0; j < frames.instances.length; j++) {
            var frame = frames.instances[j];
            expect(frame.visible === !screenHasFullscreen(frame.modelData), frame.modelData.name + " frame visibility must recover");
        }
    }

    Component {
        id: labelComponent
        BarWidget {
            implicitWidth: label.implicitWidth + Style.spacing.rowPaddingX * 2
            implicitHeight: barSize
            Text {
                id: label
                anchors.centerIn: parent
                text: "VISIBLE BAR"
                color: Color.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.body
            }
        }
    }
    Component.onCompleted: registry.register("test.label", labelComponent, {})

    Loader {
        id: barLoader
        active: host.surfacesActive
        sourceComponent: BarPlugin.Bar {
            omarchyPath: ""
            barWidgetRegistry: host.registry
            barConfig: ({position: "top", transparent: false, layout: {left: [{id: "test.label"}], center: [], right: []}})
            shell: host
        }
    }

    Variants {
        id: frames
        model: host.surfacesActive ? Quickshell.screens : []
        delegate: ShellVisual {
            required property var modelData
            root: host
            screen: modelData
            targetScreen: modelData
            shellScreenName: modelData.name
        }
    }

    Process {
        id: moveOutput
        // The renderer provides only the verified private compositor socket.
        command: ["swaymsg", "-s", Quickshell.env("SWAYSOCK"), "output", "HEADLESS-1", "position", "0", host.stage === 9 ? "100" : "0"]
        onExited: function(exitCode) { host.expect(exitCode === 0, "private compositor output move must succeed"); }
    }

    Timer {
        interval: 500
        running: true
        repeat: true
        onTriggered: {
            host.check();
            if (host.captureFullscreen || host.stage === 12) {
                if (host.failures === 0)
                    console.log("HEADLESS_TEST PASS: " + (host.captureFullscreen ? "per-output fullscreen" : "startup, fullscreen, screensaver recreation, unhide, and output movement"));
                stop();
                return;
            }
            host.stage++;
            switch (host.stage) {
            case 1: host.secondFullscreen = true; break;
            case 2: host.surfacesActive = false; break;
            case 3: host.surfacesActive = true; break;
            case 4: host.secondFullscreen = false; break;
            case 5: host.firstFullscreen = false; break;
            case 6: host.firstFullscreen = true; break;
            case 7: host.firstFullscreen = false; break;
            case 8: host.barHidden = true; barLoader.item.barHidden = true; break;
            case 9: moveOutput.running = true; break;
            case 10: host.barHidden = false; barLoader.item.barHidden = false; break;
            case 11: moveOutput.running = true; break;
            }
        }
    }
}
