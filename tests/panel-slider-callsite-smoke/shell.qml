// Resolve the production PanelSlider callers without instantiating their
// panels, processes, IPC handlers, or windows. Configuration Loaded proves
// that Quickshell parsed each imported type and its inline components.
import QtQuick
import Quickshell
import "plugins/dev-gallery" as GalleryPlugin
import "plugins/panels/audio" as AudioPlugin
import "plugins/panels/monitor" as MonitorPlugin
import "desktop/quick" as Quick

ShellRoot {
    Item {
        id: quickTheme

        property color bg: "#101315"
        property color fg: "#cacccc"
        property color ink: "#cacccc"
        property color inkDeep: "#8a9092"
        property color seal: "#c8a96b"
        property color sep: "#3b4042"
        property int contentCornerRadius: 8
        property real contentCornerPower: 4
        property int animationDuration: 0
        property string mono: "monospace"
        property string icoMute: "M"
        property string icoPower: "P"
    }

    Component {
        AudioPlugin.Panel {}
    }

    Component {
        MonitorPlugin.Panel {}
    }

    Component {
        GalleryPlugin.GalleryPanel {}
    }

    Quick.QuickAudioBody {
        width: 480
        root: quickTheme
        shell: null
        visible: false
    }

    Quick.QuickDisplayBody {
        width: 480
        root: quickTheme
        shell: null
        visible: false
    }

    Timer {
        interval: 50
        running: true
        onTriggered: console.info("PANELSLIDER_CALLSITES_LOADED")
    }
}
