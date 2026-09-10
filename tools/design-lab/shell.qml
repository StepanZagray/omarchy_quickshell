// Design lab: the standing preview harness for this shell's visual work. One
// window, one page at a time, rendered against the real theme.
// A page lives in pages/<Name>Page.qml and is an Item that publishes
// `pageTitle` plus the canvas it wants through implicitWidth/implicitHeight.
// `capturePreset` is injected from DESIGN_LAB_VARIANT so a page can pose
// itself for a still capture (a cursor position, a mid-transition beat).
// Pages are permanent. When an agent designs something itself, the candidates
// it showed have to stay here as the regression surface for the next change —
// see AGENTS.md "Design lab".
//   DESIGN_LAB_PAGE=level-meter bin/omarchy-design-lab
//   tools/design-lab/render-headless.sh -p level-meter -o /tmp/meter.png
// The user runs bin/omarchy-design-lab and can keep this window open while an
// agent edits; saved changes reload here for live feedback. Agents never drive
// or inspect this live window and verify through render-headless.sh instead.

import QtQuick
import Quickshell
import qs.Commons
// Imported by the root document on purpose, even though only pages
// instantiate from it. Without qs.Ui registered here, the `import "../fx"`
// inside its types resolves as "BorderGlow is not a type" once a page is
// loaded, and the page silently renders blank.
import qs.Ui
import "plugins/osd" as Osd

ShellRoot {
    FloatingWindow {
        id: win

        // Add a page here and it is immediately reachable from both the
        // window command and the headless renderer.
        readonly property var pages: ({
            "list-item": "pages/ListItemPage.qml",
            "level-meter": "pages/LevelMeterPage.qml",
            "keyboard-language": "pages/KeyboardLanguagePage.qml",
            "calendar": "pages/CalendarPage.qml",
            "shell-surfaces": "pages/ShellSurfacesPage.qml",
            "osd": "pages/OsdPage.qml",
            "network": "pages/NetworkPage.qml",
            "bluetooth": "pages/BluetoothPage.qml",
            "lock": "pages/LockPage.qml",
            "media": "pages/MediaPage.qml",
            "sound-visualizer": "pages/SoundVisualizerPage.qml",
            "media-panel": "pages/MediaPanelPage.qml"
        })
        readonly property string requestedPage: {
            var name = String(Quickshell.env("DESIGN_LAB_PAGE") || "").trim();
            return win.pages[name] ? name : "list-item";
        }
        readonly property string capturePreset: Quickshell.env("DESIGN_LAB_VARIANT")

        title: "omarchy design lab — " + (pageLoader.item ? pageLoader.item.pageTitle : win.requestedPage)
        // The loaded page owns the canvas; falling back keeps the window sane
        // for the frame before it resolves.
        implicitWidth: pageLoader.item ? pageLoader.item.implicitWidth : 1280
        implicitHeight: pageLoader.item ? pageLoader.item.implicitHeight : 720
        color: Color.background

        Loader {
            id: pageLoader

            anchors.fill: parent
            source: win.pages[win.requestedPage]
            onLoaded: item.capturePreset = win.capturePreset
        }

    }

}
