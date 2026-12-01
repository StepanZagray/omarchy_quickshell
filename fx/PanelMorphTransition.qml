// TEST-ONLY: no shell surface instantiates this component; it exists so
// tests/tst_panelmorph.qml (qmltestrunner) can exercise PanelMorph.js retarget
// and snap rules on a standalone timeline. Chrome/FrameBorder runs its own morph
// timeline from the same PanelMorph.js helpers.
import QtQuick
import "PanelMorph.js" as PanelMorph
import "PanelResolution.js" as PanelResolution

// One uninterrupted timeline for a live panel's geometry delta. Repeated
// layout updates retarget the destination without restarting the beat.
Item {
    id: root

    property int duration: 200
    property real inset: PanelMorph.effectInset()
    property real outset: PanelMorph.effectOutset()
    property rect fromRect: Qt.rect(0, 0, 0, 0)
    property rect toRect: Qt.rect(0, 0, 0, 0)
    property real phase: 1
    property real seed: 0

    readonly property bool active: phaseAnimation.running
    readonly property real progress: phase
    readonly property real quality: PanelResolution.qualityAt(phase)
    readonly property real resolutionPixels: PanelResolution.pixelsAt(phase)
    readonly property bool hasAddition: PanelMorph.hasAddition(fromRect, toRect)
    readonly property bool hasRemoval: PanelMorph.hasRemoval(fromRect, toRect)
    readonly property var effectBounds: PanelMorph.effectRect(fromRect, toRect,
                                                               inset, outset)
    readonly property rect effectRect: Qt.rect(effectBounds.x,
                                                effectBounds.y,
                                                effectBounds.width,
                                                effectBounds.height)

    signal finished()

    function copy(rect) {
        const value = PanelMorph.copyRect(rect);
        return Qt.rect(value.x, value.y, value.width, value.height);
    }

    function retarget(previousRect, nextRect) {
        const previous = copy(previousRect);
        const next = copy(nextRect);
        if (!PanelMorph.isUsableRect(nextRect)) {
            stopAtTarget(next);
            return;
        }

        if (!PanelMorph.isUsableRect(previousRect)) {
            stopAtTarget(next);
            return;
        }

        if (!PanelMorph.changed(previous, next))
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
