import QtQuick
import Quickshell
import Quickshell.Wayland

// Click-through visual shell: unified frame + widget glass in FrameBorder.
PanelWindow {
    id: shellVisual

    required property var root
    // Keep visibility independent of the backing QWindow's screen: mapping
    // and unmapping it can emit screenChanged inside the fullscreen binding.
    required property var targetScreen
    property string shellScreenName: ""
    // A fullscreen window owns the whole output: the frame unmaps on that
    // screen so no rail or pocket can sit above it. Guarded so fixtures that
    // hand in a bare root still load.
    readonly property bool fullscreen: !!root && typeof root.screenHasFullscreen === "function"
        && root.screenHasFullscreen(shellVisual.targetScreen)

    visible: !fullscreen
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "omarchy-shell-visual"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    FrameBorder {
        root: shellVisual.root
        screen: shellVisual.screen
        shellScreenName: shellVisual.shellScreenName
    }

    mask: Region {
    }

}
