import QtQuick
import Quickshell.Hyprland

Item {
    id: root

    property int activeWs: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : root._lastActiveWs
    readonly property var existingWs: Hyprland.workspaces.values.map((workspace) => {
        return workspace.id;
    }).filter((id) => {
        return id > 0 && id <= 9;
    }).sort((a, b) => {
        return a - b;
    })
    property int lastDirection: 0
    property int _lastActiveWs: 1

    onActiveWsChanged: {
        if (root.activeWs > root._lastActiveWs)
            root.lastDirection = 1;
        else if (root.activeWs < root._lastActiveWs)
            root.lastDirection = -1;
        root._lastActiveWs = root.activeWs;
    }

}
