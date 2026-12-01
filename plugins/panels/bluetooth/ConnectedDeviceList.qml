import QtQuick
import qs.Commons
import qs.Ui

// The CONNECTED section of the Bluetooth panel: a header and one DeviceRow per
// connected device, rendered above the scroll area. Rows come from the
// panel-owned keyed ListModel passed in as `rowModel` (see syncRowModel).
Column {
    id: connectedList

    required property var panel
    required property ListModel rowModel

    visible: panel.connectedDevices.length > 0
    width: parent.width
    spacing: Style.space(10)

    PanelSectionHeader {
        text: "CONNECTED"
        foreground: panel.bar.foreground
        fontFamily: panel.bar.fontFamily
    }

    Repeater {
        model: connectedList.rowModel

        DeviceRow {
            id: connectedRow

            required property var model

            // Rows arriving after the panel is built ease in;
            // the ones present at construction are already there.
            Component.onCompleted: {
                if (connectedList.panel.rowModelsReady)
                    connectedFade.restart();

            }
            panel: connectedList.panel
            width: connectedList.width
            dev: connectedList.panel.rowDevice(model)
            rowIndex: model.indexInSection
            sectionName: "connected"
            isDiscovered: false

            RowFadeIn {
                id: connectedFade

                target: connectedRow
            }

        }

    }

    move: rowMotion.move

    RowMotion {
        id: rowMotion
    }

}
