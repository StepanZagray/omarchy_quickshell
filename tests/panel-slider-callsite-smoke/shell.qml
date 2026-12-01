// Resolve the production PanelSlider callers without instantiating their
// panels, processes, IPC handlers, or windows. Configuration Loaded proves
// that Quickshell parsed each imported type and its inline components.
import QtQuick
import Quickshell
import "plugins/dev-gallery" as GalleryPlugin
import "plugins/panels/audio" as AudioPlugin
import "plugins/panels/monitor" as MonitorPlugin

ShellRoot {

    Component {
        AudioPlugin.Panel {}
    }

    Component {
        MonitorPlugin.Panel {}
    }

    Component {
        GalleryPlugin.GalleryPanel {}
    }



    Timer {
        interval: 50
        running: true
        onTriggered: console.info("PANELSLIDER_CALLSITES_LOADED")
    }
}
