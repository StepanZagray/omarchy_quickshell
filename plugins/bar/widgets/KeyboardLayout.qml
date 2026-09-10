import "KeyboardLayoutModel.js" as KeyboardLayoutModel
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Ui

BarWidget {
    id: root

    property string layoutFull: ""
    // The keyboard the last reading spoke for, which is the one a selection switches,
    // and separately the one activelayout named as being typed on. A reading
    // confirms the first is really there, so a panel choice has a keyboard
    // from the first reading onwards rather than only after a switch, and stops
    // naming one that has been unplugged.
    property string keyboardName: ""
    property string typedKeyboardName: ""
    // Keyboards on the seat, buttons and virtual ones excluded, and whether the
    // last reading left that shape in doubt.
    property int keyboardCount: 0
    property bool keyboardUnresolved: false
    // Nothing to read or switch on the single-layout install most people run, so
    // the widget ships on the bar and stays out of the way until there are two.
    // An older Hyprland that doesn't report the list keeps showing the label.
    property bool multipleLayouts: true
    // Short language code per layout description ("English (US)": "en"), read from
    // xkb's own table rather than maintained by hand.
    property var layoutBriefs: ({
    })
    property var layoutCatalog: ({
    })
    property string layoutCodes: ""
    property string layoutVariants: ""
    property int activeLayoutIndex: 0
    readonly property string layoutLabel: KeyboardLayoutModel.shortLabel(layoutFull, layoutBriefs)
    readonly property var layoutOptions: KeyboardLayoutModel.layoutOptions(layoutCodes, layoutVariants, layoutCatalog)
    // Shape contract for Bar.findPanelWidget and one-popout coordination.
    readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
    readonly property real openPanelIndicatorWidth: button.labelWidth
    readonly property real openPanelIndicatorHeight: Math.max(Style.space(10), Math.round(Style.bar.iconSlot * 0.55))
    readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false
    // A query already in flight was started before this event, so it may read the
    // layout the switch replaced. Remember the request and re-run once it lands
    // rather than dropping it; nothing else would correct the label afterwards.
    property bool refreshPending: false

    function refresh() {
        if (queryProc.running) {
            refreshPending = true;
            return ;
        }
        refreshPending = false;
        queryProc.running = true;
    }

    // Keyboards someone can actually type on, which is not everything Hyprland
    // calls a keyboard.
    function typedKeyboards(keyboards) {
        return keyboards.filter((k) => {
            return KeyboardLayoutModel.isTypedKeyboard(k.name);
        });
    }

    // The main flag names no keyboard for long: fcitx5 takes it with the virtual
    // keyboard it binds to inject, which leaves no typed keyboard holding it and
    // nothing to read at all, and once that unbinds it lands on whichever device
    // Hyprland saw last, a power button included. Go by layout progress instead,
    // and by the keyboard activelayout named.
    function selectKeyboard(typed) {
        return KeyboardLayoutModel.selectKeyboard(typed, root.typedKeyboardName);
    }

    // switchxkblayout is a hyprctl command rather than a dispatcher. Apply a
    // panel choice to every keyboard: Hyprland's main device may be an input
    // method, and its device list can put receiver controls before real keys.
    function selectLayout(index) {
        const target = Math.round(Number(index));
        if (!root.bar || target < 0 || target >= root.layoutOptions.length)
            return ;

        const option = root.layoutOptions[target];
        root.bar.run(KeyboardLayoutModel.switchCommand(target));
        // Reflect the choice immediately while Hyprland's event/query round-trip
        // confirms it, so the bar never appears to ignore a selection.
        root.activeLayoutIndex = target;
        root.layoutFull = option.description;
        root.typedKeyboardName = root.keyboardName;
        root.close();
        refreshTimer.restart();
    }

    function open() {
        root.refresh();
        if (panelLoader.item)
            panelLoader.item.open();

    }

    function close() {
        if (panelLoader.item)
            panelLoader.item.close();

    }

    function togglePanel() {
        if (panelLoader.item)
            panelLoader.item.toggle();

    }

    function closeForPopoutSwitch() {
        if (panelLoader.item)
            panelLoader.item.closeForPopoutSwitch();

    }

    function injectPanel() {
        const target = panelLoader.item;
        if (!target)
            return ;

        if ("bar" in target)
            target.bar = root.bar;

        if ("settings" in target)
            target.settings = root.settings;

        if ("anchorItem" in target)
            target.anchorItem = button;

        if ("hostWidget" in target)
            target.hostWidget = root;

    }

    moduleName: "omarchy.keyboard-layout"
    Component.onCompleted: {
        briefsProc.running = true;
        refresh();
    }
    visible: layoutLabel !== "" && multipleLayouts
    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight
    onBarChanged: injectPanel()
    onSettingsChanged: injectPanel()

    Connections {
        function onRawEvent(event) {
            if (!event || !event.name)
                return ;

            var name = String(event.name);
            // The event names the keyboard that switched ahead of the layout it moved
            // to, and that is the keyboard being typed on whatever holds the main flag.
            if (name === "activelayout") {
                const named = KeyboardLayoutModel.eventKeyboardName(event);
                if (named)
                    root.typedKeyboardName = named;

            }
            // A reload that adds a layout to kb_layout decides whether the widget
            // shows at all, and leaves every keyboard on the layout it was already
            // reading, so it raises no activelayout to notice it by.
            if (name.indexOf("activelayout") !== -1 || name === "configreloaded")
                root.refresh();

        }

        target: Hyprland
    }

    Process {
        id: queryProc

        command: ["hyprctl", "-j", "devices"]
        onRunningChanged: {
            if (running) {
                stallTimer.restart();
                return ;
            }
            stallTimer.stop();
            if (root.refreshPending)
                root.refresh();

        }

        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                let listed;
                try {
                    listed = JSON.parse(text || "{}").keyboards;
                } catch (e) {
                    return ;
                }
                // A query the watchdog killed reports nothing at all, and an empty
                // string parses into the same shape a seat with no keyboards would.
                // Tell them apart by the list itself, so only a reading that reached
                // hyprctl gets to speak for the seat.
                if (!Array.isArray(listed))
                    return ;

                const typed = root.typedKeyboards(listed);
                const kb = root.selectKeyboard(typed);
                if (!kb || !kb.active_keymap) {
                    // Either the last keyboard has been unplugged, which the label has to
                    // stop describing and switch actions stop naming, or keyboards are
                    // there and none of them reports a keymap. Both leave the shape in
                    // doubt, so keep asking rather than letting a count from before it
                    // changed settle the poll.
                    root.keyboardUnresolved = true;
                    if (typed.length === 0) {
                        root.layoutFull = "";
                        root.keyboardName = "";
                        root.layoutCodes = "";
                        root.layoutVariants = "";
                        root.activeLayoutIndex = 0;
                    }
                    return ;
                }
                root.keyboardUnresolved = false;
                root.keyboardCount = typed.length;
                root.keyboardName = String(kb.name || "");
                root.multipleLayouts = kb.layout === undefined || String(kb.layout).indexOf(",") !== -1;
                root.layoutCodes = kb.layout === undefined ? "" : String(kb.layout);
                root.layoutVariants = kb.variant === undefined ? "" : String(kb.variant);
                root.activeLayoutIndex = Math.max(0, Math.round(Number(kb.active_layout_index) || 0));
                root.layoutFull = kb.active_keymap;
            }
        }

    }

    // The table only changes when xkb data is upgraded, so read it at startup and
    // leave it alone. The bar is built per monitor, so this runs once per widget.
    // The exotic rulesets cover layouts like trans (IPA) that ship in the same xkb
    // package and set just as well, so load them or those labels lose their code.
    Process {
        id: briefsProc

        command: ["xkbcli", "list", "--load-exotic"]

        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                const data = KeyboardLayoutModel.layoutData(text);
                root.layoutBriefs = data.briefs;
                root.layoutCatalog = data.catalog;
            }
        }

    }

    Timer {
        id: refreshTimer

        interval: 600
        onTriggered: root.refresh()
    }

    // A query that never returns would freeze the label until the shell restarts,
    // since a Process that is already running can't be re-run. Give up on one that
    // overstays so the next refresh gets through, and ask again: the reading it
    // never delivered may have been the only one due on a settled seat, and
    // nothing else would come back for it.
    Timer {
        id: stallTimer

        interval: 5000
        onTriggered: {
            queryProc.running = false;
            refreshTimer.restart();
        }
    }

    // Which keyboard on a crowded seat the label is describing can change without
    // Hyprland announcing it, since a device arriving or leaving raises no event
    // of its own, and that can only be learned by asking. Poll while there is that
    // ambiguity, until a first reading lands so a query that failed at login still
    // recovers, and while a reading has left the seat's shape in doubt. The
    // one-keyboard install has none of those, and is left alone rather than
    // spawning hyprctl forever for an answer that cannot change.
    Timer {
        interval: 10000
        running: !root.keyboardName || root.keyboardUnresolved || root.keyboardCount > 1
        repeat: true
        onTriggered: root.refresh()
    }

    Loader {
        id: panelLoader

        active: true
        source: Qt.resolvedUrl("KeyboardLayoutPanel.qml")
        visible: false
        onLoaded: {
            root.injectPanel();
            Qt.callLater(root.injectPanel);
        }
    }

    WidgetButton {
        id: button

        anchors.fill: parent
        bar: root.bar
        text: root.layoutLabel
        fontSize: 11
        leftMargin: 8
        rightMargin: 7
        // The layout code is all caps, so its painted box has no descender.
        // Centering that box geometrically leaves it reading low against the
        // icons either side of it; lift it a pixel to sit on their optical line.
        labelOffsetY: -Style.space(1)
        tooltipText: root.layoutFull
        active: root.opened
        useActiveColor: false
        onPressed: root.togglePanel()
    }

}
