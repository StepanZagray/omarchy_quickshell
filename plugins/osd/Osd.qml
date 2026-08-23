import "../../fx"
import "OsdModel.js" as OsdModel
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Ui

// Presentation source: omarchy_quickshell@0584eb5, OsdPopup.qml.
// The IPC/model contract remains Quattro's, so existing volume, brightness,
// media, and status producers do not need compatibility shims.
Item {
    id: root

    property var shell: null
    property bool opened: false
    property string icon: ""
    property string message: ""
    property string iconKey: ""
    property int value: 0
    property int maxValue: 100
    property bool hasProgress: true
    property int duration: 1200
    property string targetScreenName: ""
    readonly property int chipPad: Style.space(12)
    readonly property int chipGap: Style.space(16)
    readonly property int iconSlot: Style.space(16)
    readonly property int barSlot: Style.space(120)
    readonly property int valueSlot: Style.space(16)
    readonly property int chipHeight: Style.space(32)
    readonly property int barChipWidth: chipPad * 2 + iconSlot + chipGap + barSlot + chipGap + valueSlot
    readonly property int statusChipWidth: Math.max(Style.space(120), Math.ceil(statusMetrics.advanceWidth) + chipPad * 2)
    readonly property int chipWidth: hasProgress ? barChipWidth : statusChipWidth
    readonly property int cardHeight: chipHeight + Style.space(8)
    readonly property color ink: shell ? shell.chromeTheme.ink : Color.popups.text
    readonly property color seal: shell ? shell.chromeTheme.accent : Color.accent
    readonly property color inkDeep: shell ? shell.chromeTheme.inkDeep : Color.inkDeep
    readonly property bool inactiveIcon: iconKey.indexOf("mute") !== -1 || iconKey.indexOf("muted") !== -1 || iconKey.indexOf("off") !== -1
    readonly property color iconColor: inactiveIcon ? seal : ink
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
        targetScreenName = focusedScreenName();
        iconKey = next.iconKey;
        maxValue = next.maxValue;
        hasProgress = next.hasProgress;
        value = next.value;
        message = next.message;
        icon = next.icon;
        duration = next.duration;
        opened = true;
        if (duration > 0)
            hideTimer.restart();
        else
            hideTimer.stop();
    }

    function open(payloadJson) {
        try {
            var payload = JSON.parse(payloadJson || "{}");
            show(payload.icon || "", payload.message || "", payload.value === undefined ? "" : String(payload.value), payload.max === undefined ? "100" : String(payload.max), payload.progressText || "", payload.duration === undefined ? "1200" : String(payload.duration));
        } catch (error) {
            console.warn("osd.open: invalid payload", error);
        }
    }

    function close() {
        opened = false;
    }

    Timer {
        id: hideTimer

        interval: root.duration
        onTriggered: root.opened = false
    }

    TextMetrics {
        id: statusMetrics

        font.family: root.mono
        font.pixelSize: Style.space(15)
        font.letterSpacing: 1
        text: root.message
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
            readonly property bool targetScreen: root.targetScreenName === "" || modelData.name === root.targetScreenName
            readonly property bool frameAttached: !!root.shell && !!root.shell.chromeState
            readonly property int frameThickness: frameAttached ? root.shell.chromeState.frameThickness : Style.gapsOut
            readonly property int frameEdgeInset: frameAttached ? Style.space(2) : 0
            readonly property int joinRadius: frameAttached ? root.shell.frameCornerRadius : 0
            readonly property string chromeOwner: "osd:" + modelData.name

            function publishChrome() {
                if (!frameAttached || !screen)
                    return ;

                if (!targetScreen || !root.opened) {
                    root.shell.chromeState.clear(chromeOwner);
                    return ;
                }
                if (!OsdModel.canPublishGeometry(panel.width, panel.height,
                                                 card.x, card.y,
                                                 card.width, card.height))
                    return ;

                root.shell.chromeState.publish(chromeOwner, screen.name, card.x, card.y, card.width, card.height, false, true, true);
            }

            screen: modelData
            visible: (targetScreen && root.opened) || contentTransition.phase > 0.001
            color: "transparent"
            WlrLayershell.namespace: "omarchy-osd"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            onWidthChanged: publishChrome()
            onHeightChanged: publishChrome()
            Component.onCompleted: contentTransition.stopAt(root.opened && targetScreen ? 1 : 0)

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Connections {
                function onOpenedChanged() {
                    if (root.opened && panel.targetScreen)
                        contentTransition.open(contentTransition.phase < 0.001);
                    else
                        contentTransition.close();
                    panel.publishChrome();
                }

                function onTargetScreenNameChanged() {
                    if (root.opened && panel.targetScreen)
                        contentTransition.open(contentTransition.phase < 0.001);
                    else
                        contentTransition.close();
                    panel.publishChrome();
                }

                target: root
            }

            BorderSurface {
                id: card

                width: root.chipWidth
                height: root.cardHeight
                x: Math.round(parent.width - panel.frameThickness - panel.frameEdgeInset - width)
                y: Math.round(parent.height - panel.frameThickness - panel.frameEdgeInset - height)
                color: panel.frameAttached ? "transparent" : Util.alpha(Color.background, 0.97)
                borderSpec: panel.frameAttached ? Border.none() : Border.surfaceSpec("popups", "border", Color.popups.border, Math.max(1, Style.space(2)))
                padding: 0
                radius: root.shell ? root.shell.frameCornerRadius : Style.frameCornerRadius
                onXChanged: panel.publishChrome()
                onYChanged: panel.publishChrome()
                onWidthChanged: panel.publishChrome()
                onHeightChanged: panel.publishChrome()

                Item {
                    anchors.fill: parent
                    anchors.topMargin: Style.space(8)
                    anchors.rightMargin: Style.space(8) + panel.joinRadius
                    anchors.leftMargin: Style.space(16) + panel.joinRadius
                    visible: contentTransition.contentVisible
                    layer.enabled: contentTransition.layerRequired
                    layer.smooth: false

                    Row {
                        id: progressRow

                        visible: root.hasProgress
                        anchors.centerIn: parent
                        spacing: root.chipGap
                        height: root.chipHeight

                        Item {
                            width: root.iconSlot
                            height: parent.height

                            Text {
                                anchors.centerIn: parent
                                text: root.icon
                                color: root.iconColor
                                font.family: root.mono
                                font.pixelSize: Style.space(18)
                            }

                        }

                        Item {
                            width: root.barSlot
                            height: parent.height

                            Item {
                                width: parent.width
                                height: Style.space(8)
                                anchors.verticalCenter: parent.verticalCenter

                                Rectangle {
                                    anchors.fill: parent
                                    color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.12)
                                    radius: height / 2
                                    antialiasing: true
                                }

                                Rectangle {
                                    height: parent.height
                                    width: parent.width * Math.max(0, Math.min(1, root.value / root.maxValue))
                                    color: root.seal
                                    radius: Math.min(width, height) / 2
                                    antialiasing: true

                                }

                            }

                        }

                        Item {
                            width: root.valueSlot
                            height: parent.height

                            Text {
                                anchors.centerIn: parent
                                text: Math.round(root.value * 100 / root.maxValue)
                                color: root.inkDeep
                                font.family: root.mono
                                font.pixelSize: Style.space(14)
                                font.letterSpacing: 1
                            }

                        }

                    }

                    Row {
                        visible: !root.hasProgress && root.icon !== ""
                        anchors.centerIn: parent
                        spacing: root.chipGap
                        height: root.chipHeight

                        Item {
                            width: root.iconSlot
                            height: parent.height

                            Text {
                                anchors.centerIn: parent
                                text: root.icon
                                color: root.iconColor
                                font.family: root.mono
                                font.pixelSize: Style.space(15)
                            }

                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.message
                            color: root.inkDeep
                            font.family: root.mono
                            font.pixelSize: Style.space(15)
                            font.letterSpacing: 1
                        }

                    }

                    Text {
                        visible: !root.hasProgress && root.icon === ""
                        anchors.centerIn: parent
                        text: root.message
                        color: root.inkDeep
                        font.family: root.mono
                        font.pixelSize: Style.space(15)
                        font.letterSpacing: 1
                    }

                    layer.effect: ContentGlitch {
                        sectionReveal: true
                        sectionDirectional: panel.frameAttached
                        progress: contentTransition.progress
                        quality: contentTransition.quality
                        resolutionPixels: contentTransition.resolutionPixels
                        direction: Qt.vector2d(0, 1)
                        seed: contentTransition.seed
                        splitStrength: contentTransition.splitStrength
                        splitPixels: contentTransition.splitPixels
                        corner: panel.frameAttached ? 0 : (root.shell ? root.shell.contentCornerRadius : Style.contentCornerRadius)
                        cornerPower: root.shell ? root.shell.contentCornerPower : 4
                        accent: root.seal
                    }

                }

            }

            PopupContentTransition {
                id: contentTransition

                duration: root.shell ? root.shell.animationDuration : Style.animationDuration
                onClosed: panel.publishChrome()
            }

            mask: Region {
            }

        }

    }

}
