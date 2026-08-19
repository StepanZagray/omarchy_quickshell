import QtQuick
import QtQuick.Layouts
import Quickshell.Hyprland
import qs.Commons
import qs.Ui

BarWidget {
    id: root

    readonly property real sideMargin: root.vertical ? 0 : Style.space(3)

    function workspaceById(id) {
        var values = Hyprland.workspaces.values;
        for (var i = 0; i < values.length; i++) {
            if (values[i].id === id)
                return values[i];

        }
        return null;
    }

    function workspaceIds() {
        return [1, 2, 3, 4, 5, 6, 7, 8, 9, 10];
    }

    function focusWorkspace(id) {
        if (!root.bar)
            return ;

        root.bar.run("hyprctl dispatch " + Util.shellQuote("hl.dsp.focus({ workspace = \"" + id + "\" })"));
    }

    moduleName: "omarchy.workspaces"
    implicitWidth: grid.implicitWidth + sideMargin * 2
    implicitHeight: grid.implicitHeight

    GridLayout {
        id: grid

        anchors.fill: parent
        anchors.leftMargin: root.sideMargin
        anchors.rightMargin: root.sideMargin
        columns: root.vertical ? 1 : root.workspaceIds().length
        columnSpacing: 0
        rowSpacing: root.vertical ? Style.space(2) : 0

        Repeater {
            model: root.workspaceIds()

            WidgetButton {
                id: workspaceButton

                required property int modelData
                readonly property var workspace: root.workspaceById(modelData)
                readonly property bool present: workspace !== null
                readonly property bool focused: Hyprland.focusedWorkspace !== null && Hyprland.focusedWorkspace.id === modelData
                readonly property color barInk: root.bar ? root.bar.barForeground : Color.foreground

                fixedWidth: root.vertical ? root.barSize : Style.space(22)
                bar: root.bar
                text: String(modelData).padStart(2, "0")
                fontSize: Style.space(12)
                fontWeight: focused ? Font.Bold : Font.Normal
                textRenderType: Text.QtRendering
                active: focused
                activeColor: Color.accent2
                foreground: present ? barInk : Qt.rgba(barInk.r, barInk.g, barInk.b, 0.44)
                opacity: focused ? 1 : (present ? 0.85 : 0.5)
                horizontalMargin: 0
                hitSlop: 2
                verticalPadding: 6
                fixedHeight: root.barSize
                onPressed: function() {
                    root.focusWorkspace(modelData);
                }

                GlitchUnderline {
                    anchors.horizontalCenter: workspaceButton.contentItem.horizontalCenter
                    anchors.bottom: workspaceButton.contentItem.bottom
                    shown: workspaceButton.focused
                    extent: workspaceButton.labelWidth * 0.8
                    thickness: Style.space(2)
                    color: Color.accent1
                }

            }

        }

    }

}
