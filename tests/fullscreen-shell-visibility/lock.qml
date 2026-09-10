import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Ui
import "plugins/bar" as BarPlugin
import "services"
import "Chrome"

// A real private compositor lock overlaps fullscreen exit. The Wayland proxy
// withholds frame callbacks if a bar commits a negative margin. QML state alone
// cannot catch the stranded native surface; the runner also checks its pixels.
ShellRoot {
    id: host

    property bool firstFullscreen: false
    property int stage: 0
    property int failures: 0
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
        return !!screen && screen.name === "HEADLESS-1" && firstFullscreen;
    }

    function expect(condition, detail) {
        if (condition) return;
        failures++;
        console.error("HEADLESS_TEST FAIL: stage " + stage + ": " + detail);
    }

    function check() {
        expect(!!barLoader.item, "bar must be loaded");
        if (!barLoader.item) return;
        var widgets = barLoader.item.moduleWidgets("test.label");
        expect(widgets.length === 2, "one bar widget on each output");
        for (var i = 0; i < widgets.length; i++) {
            var window = widgets[i].QsWindow.window;
            var name = window.modelData.name;
            expect(window.visible, name + " bar must finish remapping");
            expect(!window.parked, name + " bar must be restored");
            expect(window.margins.top === 0, name + " bar margin must recover");
            expect(window.exclusionMode === ExclusionMode.Normal, name + " bar reservation must recover");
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
        sourceComponent: BarPlugin.Bar {
            omarchyPath: ""
            barWidgetRegistry: host.registry
            barConfig: ({position: "top", transparent: false, layout: {left: [{id: "test.label"}], center: [], right: []}})
            shell: host
        }
    }

    Variants {
        id: frames
        model: Quickshell.screens
        delegate: ShellVisual {
            required property var modelData
            root: host
            screen: modelData
            targetScreen: modelData
            shellScreenName: modelData.name
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: false
        WlSessionLockSurface { color: Color.background }
        onSecureStateChanged: console.log("LOCK_TEST secure", secure)
    }
    Timer {
        interval: 800
        running: true
        repeat: true
        onTriggered: {
            host.stage++;
            switch (host.stage) {
            case 1: host.firstFullscreen = true; break;
            case 2: sessionLock.locked = true; break;
            case 3:
                host.expect(sessionLock.secure, "private session lock must be secure");
                host.firstFullscreen = false;
                break;
            case 5: sessionLock.locked = false; break;
            case 7:
                host.expect(!sessionLock.secure && !sessionLock.locked, "private session lock must unlock");
                host.check();
                if (host.failures === 0)
                    console.log("HEADLESS_TEST PASS: fullscreen exit while compositor is locked");
                stop();
                break;
            }
        }
    }
}
