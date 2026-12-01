import QtQuick
import qs.Commons

// Rotates a status phrase with a fade cross-swap: every `interval` ms it
// fades `target[targetProperty]` out, steps to the next of `phrases` while the
// text is invisible (then emits advance()), and fades back in. Hosts bind
// their text to `current`. Both legs are fractions of Style.animationDuration
// (150 ms out, ~218 ms in at the 250 ms base), so every panel that rotates
// phrases swaps on the same beat.
//
// `active` says the host is in a state whose text rotates. Leaving it stops a
// swap mid-flight and snaps the property back to 1, so the settled text is
// never left dimmed. `running` gates only the timer (typically on the panel
// being open); clearing it lets an in-flight swap finish normally.
//
// The position persists across `active` and `phrases` changes and is read
// modulo the current list's length, so swapping to another list of phrases
// keeps the beat. An empty list reads as "" and never steps.
QtObject {
    id: root

    required property QtObject target
    property string targetProperty: "opacity"
    property bool active: true
    property bool running: active
    property int interval: 2800
    property var phrases: []
    readonly property int index: position.index
    readonly property string current: phrases.length > 0 ? phrases[position.index % phrases.length] : ""

    signal advance()

    readonly property QtObject position: QtObject {
        id: position

        property int index: 0
    }

    function step() {
        var n = root.phrases.length;
        if (n > 0)
            position.index = (position.index + 1) % n;
        root.advance();
    }

    function stop() {
        swap.stop();
        if (root.target)
            root.target[root.targetProperty] = 1;
    }

    onActiveChanged: {
        if (!active)
            stop();
    }

    readonly property Timer timer: Timer {
        interval: root.interval
        running: root.running && root.active
        repeat: true
        onTriggered: swap.restart()
    }

    readonly property SequentialAnimation animation: SequentialAnimation {
        id: swap

        PropertyAnimation {
            target: root.target
            property: root.targetProperty
            to: 0
            duration: Math.round(Style.animationDuration * 0.6)
            easing.type: Easing.OutCubic
        }

        ScriptAction {
            script: root.step()
        }

        PropertyAnimation {
            target: root.target
            property: root.targetProperty
            to: 1
            duration: Math.round(Style.animationDuration * 0.87)
            easing.type: Easing.OutCubic
        }

    }

}
