import QtQuick
import "PopupMorph.js" as PopupMorph
import "PopupResolution.js" as PopupResolution

// One uninterrupted timeline for a live popup's geometry delta. Repeated
// layout updates retarget the destination without restarting the beat.
Item {
    id: root

    property int duration: 200
    property real inset: PopupMorph.effectInset()
    property real outset: PopupMorph.effectOutset()
    property rect fromRect: Qt.rect(0, 0, 0, 0)
    property rect toRect: Qt.rect(0, 0, 0, 0)
    property real phase: 1
    property real seed: 0

    readonly property bool active: phaseAnimation.running
    readonly property real progress: phase
    readonly property real quality: PopupResolution.qualityAt(phase)
    readonly property real resolutionPixels: PopupResolution.pixelsAt(phase)
    readonly property bool hasAddition: PopupMorph.hasAddition(fromRect, toRect)
    readonly property bool hasRemoval: PopupMorph.hasRemoval(fromRect, toRect)
    readonly property var effectBounds: PopupMorph.effectRect(fromRect, toRect,
                                                               inset, outset)
    readonly property rect effectRect: Qt.rect(effectBounds.x,
                                                effectBounds.y,
                                                effectBounds.width,
                                                effectBounds.height)

    signal finished()

    function copy(rect) {
        const value = PopupMorph.copyRect(rect);
        return Qt.rect(value.x, value.y, value.width, value.height);
    }

    function retarget(previousRect, nextRect) {
        const previous = copy(previousRect);
        const next = copy(nextRect);
        if (!PopupMorph.isUsableRect(nextRect)) {
            stopAtTarget(next);
            return;
        }

        if (!PopupMorph.isUsableRect(previousRect)) {
            stopAtTarget(next);
            return;
        }

        if (!PopupMorph.changed(previous, next))
            return;

        if (active) {
            toRect = next;
            return;
        }

        fromRect = previous;
        toRect = next;
        seed = Math.random() * 997;
        phase = 0;
        phaseAnimation.restart();
    }

    function stopAtTarget(rect) {
        phaseAnimation.stop();
        const target = copy(rect);
        fromRect = target;
        toRect = target;
        phase = 1;
    }

    NumberAnimation {
        id: phaseAnimation

        target: root
        property: "phase"
        from: 0
        to: 1
        duration: root.duration
        easing.type: Easing.Linear
        onFinished: {
            root.fromRect = root.copy(root.toRect);
            root.finished();
        }
    }
}
