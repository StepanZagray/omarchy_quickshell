import QtQuick
import qs.Commons
import qs.Ui

// One entry of the scrolling PAIRED / AVAILABLE ListView in Panel.qml: an
// optional section separator and header above a DeviceRow, plus the delegate's
// own ease-in on insert. The ListView itself stays in Panel.qml.
Item {
    id: scrollDelegate

    required property var panel
    required property var model
    required property int index
    readonly property string sectionTitle: model.sectionTitle

    width: ListView.view.width
    // Summed from the parts, not delegateColumn.implicitHeight:
    // the Column only re-lays out at polish time, after a
    // remove/insert has already fixed its displaced targets, so a
    // row gaining its section header mid-update was overlapped
    // by the row below for good.
    height: (rowSeparator.visible ? rowSeparator.height + delegateColumn.spacing : 0) + (rowHeader.visible ? rowHeader.height + delegateColumn.spacing : 0) + scrollRow.height
    // A row the model just inserted eases in. Owned by the
    // delegate rather than the view's add Transition, which
    // left rows inserted during other transitions or off
    // screen parked at opacity 0 — a blank band in the list.
    ListView.onAdd: addFade.restart()

    RowFadeIn {
        id: addFade

        target: scrollDelegate
    }

    Column {
        id: delegateColumn

        width: parent.width
        spacing: Style.space(10)

        PanelSeparator {
            id: rowSeparator

            visible: scrollDelegate.index > 0 && scrollDelegate.sectionTitle !== ""
            foreground: scrollDelegate.panel.bar.foreground
        }

        PanelSectionHeader {
            id: rowHeader

            visible: scrollDelegate.sectionTitle !== ""
            text: scrollDelegate.sectionTitle
            foreground: scrollDelegate.panel.bar.foreground
            fontFamily: scrollDelegate.panel.bar.fontFamily
        }

        DeviceRow {
            id: scrollRow

            panel: scrollDelegate.panel
            width: parent.width
            dev: scrollDelegate.panel.rowDevice(scrollDelegate.model)
            rowIndex: scrollDelegate.model.indexInSection
            sectionName: scrollDelegate.model.section
            isDiscovered: scrollDelegate.model.section === "discovered"
        }

    }

}
