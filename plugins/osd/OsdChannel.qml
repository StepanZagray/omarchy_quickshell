import QtQuick

// One OSD channel: the state behind a single card, plus its dwell timer.
//
// The shell runs two of these — see OsdModel.channelFor. They are deliberately
// independent: nudging the volume must not wipe a sticky "Launching …" notice,
// and a notice arriving must not cut a volume chip short. Each keeps its own
// payload and its own countdown.
QtObject {
    id: channel

    property bool opened: false
    property string icon: ""
    property string message: ""
    property string iconKey: ""
    property int value: 0
    property int maxValue: 100
    property bool hasProgress: false
    // 0 means "stay until someone closes me" — the launcher's sticky notice.
    property int duration: 1200
    property string targetScreenName: ""

    // Muted / off states paint their glyph in the accent so the icon itself
    // reports the state, not just the value beside it.
    readonly property bool inactiveIcon: iconKey.indexOf("mute") !== -1
        || iconKey.indexOf("muted") !== -1
        || iconKey.indexOf("off") !== -1

    // `state` is an OsdModel.stateForShow result.
    function show(state, screenName) {
        targetScreenName = screenName;
        iconKey = state.iconKey;
        maxValue = state.maxValue;
        hasProgress = state.hasProgress;
        value = state.value;
        message = state.message;
        icon = state.icon;
        duration = state.duration;
        opened = true;
        if (duration > 0)
            hideTimer.restart();
        else
            hideTimer.stop();
    }

    function close() {
        hideTimer.stop();
        opened = false;
    }

    property Timer hideTimer: Timer {
        id: hideTimer

        interval: channel.duration
        onTriggered: channel.opened = false
    }

}
