import "Model.js" as Model
import QtQuick
import qs.Commons
import qs.Ui

// Quattro-native panel lifecycle and frame integration around a faithful port
// of the previous custom calendar presentation.
Panel {
    id: root

    property var anchorItem: null
    property var hostWidget: null
    readonly property var barIdentity: hostWidget || root
    readonly property var visualShell: bar && bar.shell ? bar.shell : null
    readonly property color paper: visualShell ? visualShell.chromeTheme.paper : Color.background
    readonly property color ink: visualShell ? visualShell.chromeTheme.ink : Color.foreground
    readonly property color inkDeep: visualShell ? visualShell.chromeTheme.inkDeep : Color.inkDeep
    readonly property color seal: visualShell ? visualShell.chromeTheme.accent : Color.urgent
    readonly property color sep: visualShell ? visualShell.chromeTheme.sep : Qt.rgba(ink.r, ink.g, ink.b, 0.18)
    readonly property string mono: "JetBrainsMono Nerd Font"
    readonly property int animationDuration: visualShell ? visualShell.animationDuration : Style.animationDuration
    readonly property int contentCornerRadius: visualShell ? visualShell.contentCornerRadius : 16
    readonly property real contentCornerPower: visualShell ? visualShell.contentCornerPower : 4
    readonly property int weekStart: Model.normalizedWeekStart(setting("weekStart", "monday"), 1)

    function open() {
        stateModel.reset();
        calendarBody.preferredDay = stateModel.selectedDay;
        controller.show();
        Qt.callLater(function() {
            if (root.opened && root.bar && "centerHoverRevealSuppressed" in root.bar)
                root.bar.centerHoverRevealSuppressed = true;

        });
    }

    function close() {
        if (root.bar && "centerHoverRevealSuppressed" in root.bar)
            root.bar.centerHoverRevealSuppressed = false;

        controller.hide();
    }

    function toggle() {
        opened ? close() : open();
    }

    // Keep Quattro's configurable week-start contract while retaining the
    // previous calendar's Monday-first appearance as the default.
    function toggleWeekStart() {
        var next = Model.toggledWeekStart(root.weekStart);
        root.settings = Object.assign({
        }, root.settings, {
            "weekStart": Model.weekStartSettingName(next)
        });
        if (root.bar && root.bar.shell && typeof root.bar.shell.updateEntryInline === "function")
            root.bar.shell.updateEntryInline(root.moduleName, root.settings);

    }

    moduleName: "omarchy.clock"
    ipcTarget: "omarchy.clock"
    manageIpc: false

    CalendarState {
        id: stateModel

        weekStart: root.weekStart
    }

    // Preserve the legacy body's shell.calendarState boundary locally without
    // importing or instantiating the legacy desktop shell.
    QtObject {
        id: calendarShell

        readonly property var calendarState: stateModel
    }

    KeyboardPanel {
        id: panel

        anchorItem: root.anchorItem
        owner: root.barIdentity
        bar: root.bar
        open: root.opened
        centerOnBar: true
        alignToFrameLeft: false
        alignToFrameRight: false
        frameAttachLeft: false
        frameAttachRight: false
        focusTarget: keyCatcher
        paddingTop: 8
        // Tuned against the frame join; see Ui/KeyboardPanel.
        paddingRight: panel.frameAttached ? -8 : panel.padding
        paddingBottom: 10
        paddingLeft: panel.frameAttached ? -8 : panel.padding
        contentWidth: panel.fittedContentWidth(300)
        contentHeight: panel.fittedContentHeight(calendarBody.implicitHeight)

        Item {
            id: keyCatcher

            anchors.fill: parent
            focus: true
            Keys.priority: Keys.BeforeItem
            Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Escape || event.key === Qt.Key_Q) {
                    root.close();
                    event.accepted = true;
                    return ;
                }
                event.accepted = calendarBody.kbdHandle(event);
            }

            CalendarBody {
                id: calendarBody

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                root: root
                shell: calendarShell
            }

        }

    }

}
