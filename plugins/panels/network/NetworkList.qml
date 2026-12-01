// The scrolling Wi-Fi network list: section headers and NetworkRow entries
// from the panel's keyed ListModel, the row motion transitions, scroll-follows-
// cursor, and the eased reveal of an opened passphrase prompt. Panel.qml keeps
// the model in step with wifiNetworks (syncWifiListModel).
import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Ui

ListView {
    id: list

    // The network Panel whose rows and cursor this shows.
    required property var panel
    // The panel's keyed entry model (Panel.wifiListModel).
    required property var entries
    // Room the "Scanning" header and its column gap take out of the reserved
    // height while a scan is pending.
    property real scanHeaderSpace: 0

    // Scrolls the list just far enough to show the row at `index` (into
    // wifiNetworks), taking the section header that opens it along, so
    // walking up to the first row of a section never leaves its title cut off.
    function positionWifiRow(index) {
        var net = index >= 0 && index < panel.wifiNetworks.length ? panel.wifiNetworks[index] : null;
        var at = net ? panel.wifiListIndexForSsid(net.ssid) : -1;
        if (at < 0)
            return ;

        list.positionViewAtIndex(at, ListView.Contain);
        if (at > 0 && entries.get(at - 1).header !== "")
            list.positionViewAtIndex(at - 1, ListView.Contain);

    }

    // Opening the prompt grows its row, and the row may sit past the visible
    // window. The target is measured once, against the row at its real height,
    // and the view eases there -- positioning directly scrolled in two jumps,
    // once against ListView's estimate for a row it had not created yet and
    // again when the created row reported its real height.
    function revealPasswordEditor() {
        if (!panel.opened || panel.passwordSsid === "")
            return ;

        var index = panel.wifiIndexForSsid(panel.passwordSsid);
        if (index < 0)
            return ;

        var from = list.contentY;
        // Twice: the first pass creates the row, the second sees its height.
        list.forceLayout();
        positionWifiRow(index);
        list.forceLayout();
        positionWifiRow(index);
        var to = list.contentY;
        list.contentY = from;
        if (revealScroll.running && Math.abs(revealScroll.to - to) < 0.5)
            return ;

        revealScroll.stop();
        if (Math.abs(to - from) < 0.5)
            return ;

        revealScroll.from = from;
        revealScroll.to = to;
        revealScroll.start();
    }

    visible: panel.wifiStationAvailable
    width: parent.width
    // Never below the height the last settled scan needed, until
    // this one settles: the rows stream in inside a box that is
    // already the right size instead of pushing the card open.
    // The scanning header above takes its room out of that reserve,
    // so the card neither grows when it appears nor shrinks when the
    // scan lands and it goes.
    height: Math.max(0, Math.min(panel.wifiListCap, Math.max(contentHeight, panel.scanPending ? panel.wifiListReserve : 0)) - (panel.scanHeaderShown && panel.wifiListReserve > 0 ? scanHeaderSpace : 0))
    spacing: Style.space(4)
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height
    model: entries
    onContentHeightChanged: {
        panel.captureWifiListReserve();
        if (panel.passwordSsid !== "")
            Qt.callLater(list.revealPasswordEditor);

    }

    // Scrolling follows the panel's cursor. ListView's own
    // currentIndex would follow whichever row it sat on as rows
    // move, and drag the view after a network that only re-sorted.
    Connections {
        function onSelectedIndexChanged() {
            // A row that only re-sorted carries the cursor with it
            // but not the view, and an open prompt is revealed by
            // revealPasswordEditor's eased scroll instead.
            if (panel.selectedIndex >= 0 && !panel.followingSelection && panel.passwordSsid === "")
                list.positionWifiRow(panel.selectedIndex);

        }

        target: list.panel
    }

    NumberAnimation {
        id: revealScroll

        target: list
        property: "contentY"
        duration: Style.animationDuration
        easing.type: Easing.OutCubic
    }

    // Scans re-sort, insert and drop rows in place (see
    // syncWifiListModel); Ui/RowMotion and the delegate's Ui/RowFadeIn turn
    // that into the shell's row motion.
    move: rowMotion.move
    displaced: rowMotion.displaced

    RowMotion {
        id: rowMotion
    }

    ScrollBar.vertical: ScrollBar {
        policy: ScrollBar.AsNeeded
    }

    // Wrapper takes the required props from ListView's delegate context
    // (which doesn't bind into nested `component` declarations like
    // NetworkRow) and passes them down explicitly. Everything is
    // looked up by SSID rather than by the delegate's index, so each
    // binding stays on its own network while the model catches up
    // with a wifiNetworks change. An entry is either a section
    // header or a network row.
    delegate: Item {
        id: entry

        required property string ssid
        required property string header
        readonly property bool isHeader: header !== ""
        readonly property int rowIndex: isHeader ? -1 : panel.wifiIndexForSsid(ssid)
        readonly property var net: rowIndex >= 0 ? panel.wifiNetworks[rowIndex] : null
        // sortWifiRows pins the connected network to index 0, so the
        // entry after it -- row 1, or the header opening row 1's
        // section -- opens the connected-to-rest gap up to a total of
        // Style.space(8) (the ListView spacing already contributes
        // space(4)). Only exists while a connected entry leads the list.
        readonly property bool afterConnectedLeader: !!(panel.wifiNetworks[0] && panel.wifiNetworks[0].place.connected) && (isHeader ? panel.wifiSectionTitle(1) === header : rowIndex === 1 && panel.wifiSectionTitle(1) === "")

        width: ListView.view.width
        height: delegateColumn.implicitHeight + (afterConnectedLeader ? Style.space(8) - Style.space(4) : 0)
        ListView.onAdd: arrive.restart()

        RowFadeIn {
            id: arrive

            target: entry
        }

        Column {
            id: delegateColumn

            width: parent.width
            anchors.bottom: parent.bottom
            spacing: Style.space(4)

            PanelSectionHeader {
                visible: parent.parent.isHeader
                text: parent.parent.header
                foreground: panel.bar.foreground
                fontFamily: panel.bar.fontFamily
            }

            NetworkRow {
                id: row

                visible: !parent.parent.isHeader
                width: parent.width
                panel: list.panel
            net: parent.parent.net
                index: parent.parent.rowIndex
            }

        }

    }

}
