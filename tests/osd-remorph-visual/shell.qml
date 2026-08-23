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
    }
}
