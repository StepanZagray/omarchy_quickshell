import "Model.js" as Model
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

Item {
    // Popup presentation source: omarchy_quickshell@0584eb5,
    // PowerMenuPopup.qml + QuickPowerBody.qml. Quattro retains command routing,
    // availability probes, focus, dismissal, and plugin lifecycle.

    id: root

    property var shell: null
    property var anchorItem: null
    property int selectedIndex: 0
    property bool suspendAvailable: true
    property bool hibernateAvailable: false
    readonly property var bar: shell ? shell.bar : null
    readonly property bool opened: controller.open
    readonly property color ink: shell ? shell.chromeTheme.ink : Color.foreground
    readonly property color seal: shell ? shell.chromeTheme.accent : Color.accent
    readonly property string mono: "JetBrainsMono Nerd Font"
    readonly property var primaryActions: [{
        "glyph": "󰌾",
        "label": "LOCK",
        "argv": ["omarchy-system-lock"],
        "available": true
    }, {
        "glyph": "󰜉",
        "label": "RESTART",
        "argv": ["omarchy-system-reboot"],
        "available": true
    }, {
        "glyph": "󰐥",
        "label": "SHUTDOWN",
        "argv": ["omarchy-system-shutdown"],
        "available": true
    }]
    readonly property var secondaryActions: [{
        "glyph": "󱄄",
        "label": "SAVER",
        "argv": ["omarchy-launch-screensaver", "force"],
        "letterSpacing": 1.5,
        "available": true
    }, {
        "glyph": "󰗽",
        "label": "LOGOUT",
        "argv": ["omarchy-system-logout"],
        "letterSpacing": 1.5,
        "available": true
    }, {
        "glyph": "󰋊",
        "label": "HIBERNATE",
        "letterSpacing": 0.25,
        "argv": ["systemctl", "hibernate"],
        "available": hibernateAvailable
    }, {
        "glyph": "󰤄",
        "label": "SUSPEND",
        "letterSpacing": 1.5,
        "argv": ["systemctl", "suspend"],
        "available": suspendAvailable
    }]
    readonly property var actions: primaryActions.concat(secondaryActions)

    function resolveAnchor() {
        if (!bar || typeof bar.moduleWidgets !== "function")
            return null;

        var items = bar.moduleWidgets("omarchy.menu");
        if (items.length === 0)
            return null;

        var wanted = typeof bar.focusedScreenName === "function" ? bar.focusedScreenName() : "";
        for (var i = 0; i < items.length; i++) {
            var window = items[i] ? items[i].QsWindow.window : null;
            if (window && window.screen && String(window.screen.name) === wanted)
                return items[i];

        }
        return items[0];
    }

    function refreshAvailability() {
        availabilityProbe.running = false;
        availabilityProbe.running = true;
    }

    function open(payloadJson) {
        anchorItem = resolveAnchor();
        selectedIndex = Model.ensureEnabledIndex(actions, 0, 1);
        refreshAvailability();
        controller.show();
    }

    // Called by the shell host after it removes this plugin from its open set.
    function close() {
        controller.hide();
    }

    // Called from this surface so the host's open-set remains in sync.
    function requestClose() {
        if (shell && typeof shell.hide === "function")
            shell.hide("omarchy.system-menu");
        else
            controller.hide();
    }

    function moveCursor(delta) {
        var next = Model.nextEnabledIndex(actions, selectedIndex, delta);
        if (next >= 0)
            selectedIndex = next;

    }

    function fire(action) {
        if (!action || !action.available)
            return ;

        requestClose();
        Quickshell.execDetached(action.argv);
    }

    PanelController {
        id: controller
    }

    Process {
        id: availabilityProbe

        running: false
        command: ["bash", "-c", "if omarchy-toggle-enabled suspend-off; then s=0; else s=1; fi; " + "if omarchy-hibernation-available; then h=1; else h=0; fi; " + "printf '%s|%s' \"$s\" \"$h\""]

        stdout: StdioCollector {
            onStreamFinished: {
                var parts = this.text.trim().split("|");
                root.suspendAvailable = parts[0] !== "0";
                root.hibernateAvailable = parts[1] === "1";
                root.selectedIndex = Model.ensureEnabledIndex(root.actions, root.selectedIndex, 1);
            }
        }

    }

    QtObject {
        id: closeProxy

        readonly property string moduleName: "omarchy.system-menu"

        function close() {
            root.requestClose();
        }

    }

    KeyboardPanel {
        id: panel

        anchorItem: root.anchorItem
        bar: root.bar
        owner: closeProxy
        open: root.opened
        focusTarget: keyCatcher
        alignToFrameLeft: true
        alignToFrameRight: false
        frameAttachLeft: true
        frameAttachRight: false
        padding: 0
        paddingTop: Style.space(8)
        paddingRight: 0
        paddingBottom: Style.space(16)
        paddingLeft: -Style.space(4)
        contentWidth: panel.fittedContentWidth(Style.space(240))
        contentHeight: panel.fittedContentHeight(actionColumn.implicitHeight)

        PanelKeyCatcher {
            id: keyCatcher

            anchors.fill: parent
            onMoveRequested: function(dx, dy) {
                root.moveCursor(dx < 0 || dy < 0 ? -1 : 1);
            }
            onActivateRequested: root.fire(root.actions[root.selectedIndex])
            onCloseRequested: root.requestClose()
            onTabRequested: function(direction) {
                root.moveCursor(direction);
            }

            Column {
                id: actionColumn

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: Style.space(4)

                Repeater {
                    model: root.primaryActions

                    delegate: Button {
                        required property var modelData
                        required property int index

                        width: parent.width
                        height: implicitHeight + Style.space(4)
                        shell: root.shell
                        iconText: modelData.glyph
                        text: modelData.label
                        fontFamily: root.mono
                        foreground: root.ink
                        accent: root.seal
                        enabled: modelData.available
                        hasCursor: modelData.available && root.selectedIndex === index
                        onHovered: function(isHovered) {
                            if (isHovered && modelData.available)
                                root.selectedIndex = index;

                        }
                        onClicked: root.fire(modelData)
                        letterSpacing: 1.5
                    }

                }

                Grid {
                    width: parent.width
                    columns: 2
                    columnSpacing: Style.space(4)
                    rowSpacing: Style.space(4)

                    Repeater {
                        model: root.secondaryActions

                        delegate: Button {
                            required property var modelData
                            required property int index

                            width: (parent.width - parent.columnSpacing) / 2
                            height: implicitHeight + Style.space(4)
                            shell: root.shell
                            iconText: modelData.glyph
                            text: modelData.label
                            fontFamily: root.mono
                            letterSpacing: modelData.letterSpacing === undefined ? 1.5 : modelData.letterSpacing
                            foreground: root.ink
                            accent: root.seal
                            enabled: modelData.available
                            hasCursor: modelData.available && root.selectedIndex === root.primaryActions.length + index
                            onHovered: function(isHovered) {
                                if (isHovered && modelData.available)
                                    root.selectedIndex = root.primaryActions.length + index;

                            }
                            onClicked: root.fire(modelData)
                        }

                    }

                }

            }

        }

    }

}
