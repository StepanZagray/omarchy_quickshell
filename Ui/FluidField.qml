pragma Singleton

import QtQuick

// Registry seam between controls and the one shell-wide fluid renderer.
// Buttons publish themselves, not rendering details: the renderer asks each
// live button for a screen-space snapshot only when its mask needs repainting.
QtObject {
    id: root

    property var _buttons: []
    property int revision: 0
    // True while at least one registered control is on screen. Recomputed from
    // `revision`, which Button bumps on create, destroy, and visibility change.
    property bool hasVisibleButtons: false

    function _refreshVisibility() {
        var any = false;
        for (var i = 0; i < _buttons.length; i++) {
            var button = _buttons[i];
            if (button && button.visible) {
                any = true;
                break;
            }
        }
        hasVisibleButtons = any;
    }

    onRevisionChanged: _refreshVisibility()

    function registerButton(button) {
        if (!button || _buttons.indexOf(button) !== -1)
            return;

        var next = _buttons.slice();
        next.push(button);
        _buttons = next;
        revision += 1;
    }

    function unregisterButton(button) {
        var next = _buttons.filter(function(candidate) {
            return candidate && candidate !== button;
        });
        if (next.length === _buttons.length)
            return;

        _buttons = next;
        revision += 1;
    }

    function buttonChanged() {
        revision += 1;
    }

    function snapshotsForScreen(screenName) {
        var wanted = String(screenName || "");
        var snapshots = [];
        var survivors = [];

        for (var i = 0; i < _buttons.length; i++) {
            var button = _buttons[i];
            if (!button)
                continue;

            survivors.push(button);
            if (typeof button.fluidMaskSnapshot !== "function")
                continue;

            var snapshot = button.fluidMaskSnapshot(wanted);
            if (snapshot)
                snapshots.push(snapshot);
        }

        // A destroyed QML object normally unregisters itself. Filtering here
        // also makes the registry self-healing across asynchronous Loader tears.
        if (survivors.length !== _buttons.length)
            _buttons = survivors;

        return snapshots;
    }
}
