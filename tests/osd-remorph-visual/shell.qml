import QtQuick
import Quickshell
import qs.Commons
import "Chrome"
import "plugins/osd"

ShellRoot {
    id: shell

    readonly property int frameCornerRadius: 14
    readonly property int contentCornerRadius: 10
    readonly property real contentCornerPower: 4
    readonly property int animationDuration: 300
    readonly property int barInset: 40

    property QtObject chromeTheme: QtObject {
        readonly property color paper: "#171920"
        readonly property color ink: "#f0f0f4"
        readonly property color inkDeep: "#d8d8e0"
        readonly property color accent: "#ff4f64"
        readonly property real contentCornerPower: shell.contentCornerPower
        readonly property int animationDuration: shell.animationDuration
    }
    readonly property QtObject theme: chromeTheme

    property ChromeState chromeState: ChromeState {
        frameAnimationDuration: shell.animationDuration
        frameBg: "#cc171920"
    }

    Variants {
        model: Quickshell.screens

        delegate: ShellVisual {
            required property var modelData

            root: shell
            screen: modelData
            targetScreen: modelData
            shellScreenName: modelData.name
        }
    }

    Osd {
        id: osd

        shell: shell
    }

    Component.onCompleted: {
        if (Quickshell.env("OSD_REMORPH_VISUAL_OPEN") === "1")
            osd.show("volume", "", "67", "100", "", "0");

        // The notice channel is independent of the system chip: opening both
        // must put the volume chip bottom-right and the notice bottom-centre,
        // with neither cancelling the other.
        if (Quickshell.env("OSD_NOTICE_VISUAL_OPEN") === "1")
            osd.show("\u{f14de}", "Launching Firefox", "", "100", "", "0");
    }
}
