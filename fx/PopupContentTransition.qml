import QtQuick
import qs.Commons

// Content-only popup timeline. The desktop frame keeps its independent,
// immediate FrameBorder transition; content waits for half of the global
// animation duration on opening, then uses the unchanged popup glitch for one
// full global duration. Closing starts immediately and reverses that glitch
// toward the top for the same full duration.
Item {
    id: root

    property int duration: Style.animationDuration
    property real delayFactor: 0.5

    readonly property int delayDuration: Math.max(0, Math.round(duration * delayFactor))
    readonly property real phase: animation.phase
    readonly property real progress: animation.progress
    readonly property real quality: animation.quality
    readonly property real resolutionPixels: animation.resolutionPixels
    readonly property real seed: animation.seed
    readonly property real splitStrength: animation.splitStrength
    readonly property real splitPixels: animation.splitPixels
    readonly property bool running: openDelay.running || animation.running
    readonly property bool effectActive: running || animation.effectActive
    readonly property bool layerRequired: openDelay.running || animation.layerRequired
    // The host binds its content item's visible property here. Phase remains
    // exactly zero throughout the opening delay, preventing a raw source frame
    // from appearing before the shader timeline begins.
    readonly property bool contentVisible: phase > 0.0001

    signal opened()
    signal closed()

    function open(resetSeed) {
        const fresh = resetSeed === undefined ? phase < 0.0001 : resetSeed;

        if (fresh && phase < 0.0001 && delayDuration > 0) {
            animation.stopAt(0);
            openDelay.restart();
            return;
        }

        openDelay.stop();
        animation.open(fresh, 1);
    }

    function close() {
        openDelay.stop();
        animation.close(1);
    }

    function stopAt(value) {
        openDelay.stop();
        animation.stopAt(value);
    }

    Timer {
        id: openDelay

        interval: root.delayDuration
        repeat: false
        onTriggered: animation.open(true, 1)
    }

    PopupGlitchTransition {
        id: animation

        duration: root.duration
        closeDurationFactor: 1
        // Popup content always uses the full non-frame/Omni treatment. Frame-
        // attached popups differ only in which surface owns their chrome.
        freeStanding: true
        // PopupContentTransition owns the one intentional delay.
        openDelayFactor: 0
        onOpened: root.opened()
        onClosed: root.closed()
    }
}
