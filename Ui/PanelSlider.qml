// Slider control used by panel rows. The row surface belongs to the caller so
// each panel can compose the slider with its own labels, meters, or actions.
import QtQuick
import qs.Commons

Item {
    id: root

    property QtObject bar: null
    property real value: 0
    property real minimum: 0
    property real maximum: 1
    property real step: 0.05
    property bool integer: false
    property color trackColor: Style.selectedFillFor(bar ? bar.foreground : Color.foreground, Color.accent)
    property color fillColor: bar ? bar.foreground : Color.foreground
    property color knobColor: bar ? bar.foreground : Color.foreground
    property color tickColor: bar ? bar.background : Color.background
    property real sliderOpacity: 1
    property bool dragging: false
    property real trackHeight: Math.max(4, Math.round(Style.spacing.controlHeight * 0.11))
    property real knobSize: Math.max(14, Math.round(Style.spacing.controlHeight * 0.38))
    property real liveValue: value
    // macOS-style notches. When > 1, that many evenly-spaced tick marks are cut
    // into the track. Snapping remains the caller's job via integer/step.
    property int tickCount: 0
    readonly property real range: Math.max(0.0001, maximum - minimum)
    readonly property real progress: Math.max(0, Math.min(1, (liveValue - minimum) / range))
    readonly property real sliderImplicitHeight: Math.max(Style.space(22), knobSize + Style.spacing.md)
    readonly property bool _trackHot: mouseArea.containsMouse || root.dragging
    // After a drag the knob holds the released value until the bound `value`
    // catches up with it. Backends echo asynchronously (PipeWire, brightnessctl,
    // a D-Bus round trip), and resetting to `value` on release snapped the knob
    // back to the stale pre-release value for a frame or two — or to a late
    // echo of an intermediate drag position. `releaseHoldMs` bounds the wait
    // for a backend that clamps or never answers.
    property int releaseHoldMs: 600
    property bool _holdingRelease: false
    property real _heldValue: 0
    readonly property real _echoTolerance: integer ? 0.5 : Math.max(0.0001, step * 0.5)

    signal moved(real value)
    signal released(real value)
    // Right-click is a secondary action on the track — audio uses it to mute
    // the channel the slider belongs to. Dragging stays left-button only.
    signal rightClicked()

    function _valueFromX(x) {
        var width = Math.max(1, track.width)
        var clamped = Math.max(0, Math.min(width, x))
        var raw = root.minimum + (clamped / width) * root.range
        if (root.integer)
            raw = Math.round(raw)

        return Math.max(root.minimum, Math.min(root.maximum, raw))
    }

    function _moveFromX(x) {
        var next = _valueFromX(x)
        liveValue = next
        moved(next)
    }

    function _beginDrag(x) {
        _holdingRelease = false
        releaseHold.stop()
        dragging = true
        _moveFromX(x)
    }

    function _endDrag() {
        dragging = false
        released(liveValue)
        if (Math.abs(value - liveValue) <= _echoTolerance) {
            _holdingRelease = false
            releaseHold.stop()
            liveValue = value
            return
        }
        _heldValue = liveValue
        _holdingRelease = true
        releaseHold.restart()
    }

    function _settleRelease() {
        _holdingRelease = false
        releaseHold.stop()
        liveValue = value
    }

    implicitWidth: Style.space(200)
    implicitHeight: sliderImplicitHeight
    onValueChanged: {
        if (dragging)
            return
        if (_holdingRelease) {
            // Ignore stale echoes of earlier drag positions; take the bound
            // value once it reports what was released.
            if (Math.abs(value - _heldValue) <= _echoTolerance)
                _settleRelease()
            return
        }
        liveValue = value
    }

    Timer {
        id: releaseHold

        interval: root.releaseHoldMs
        repeat: false
        onTriggered: root._settleRelease()
    }

    Rectangle {
        id: track

        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.trackHeight
        radius: height / 2
        color: root.trackColor
    }

    Rectangle {
        id: fill

        anchors.verticalCenter: track.verticalCenter
        anchors.left: track.left
        height: track.height
        radius: track.radius
        color: root.fillColor
        width: track.width * root.progress

        Behavior on width {
            enabled: !root.dragging

            NumberAnimation {
                duration: Math.round(Style.animationDuration * 0.47)
                easing.type: Easing.OutCubic
            }
        }
    }

    Repeater {
        model: root.tickCount > 1 ? root.tickCount : 0

        Rectangle {
            required property int index

            width: Math.max(1, Style.space(2))
            height: root.trackHeight + Style.space(4)
            radius: 1
            color: root.tickColor
            anchors.verticalCenter: track.verticalCenter
            x: Math.max(0, Math.min(track.width - width, track.width * (index / (root.tickCount - 1)) - width / 2))
        }
    }

    BorderSurface {
        id: knob

        width: root.knobSize
        height: root.knobSize
        radius: root.knobSize / 2
        color: root.knobColor
        borderSpec: Border.flat(root.bar ? root.bar.background : Color.background, Math.max(1, Style.space(2)))
        anchors.verticalCenter: track.verticalCenter
        x: Math.max(0, Math.min(track.width - width, track.width * root.progress - width / 2))
        scale: root._trackHot ? 1.15 : 1

        Behavior on x {
            enabled: !root.dragging

            NumberAnimation {
                duration: Math.round(Style.animationDuration * 0.47)
                easing.type: Easing.OutCubic
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Math.round(Style.animationDuration * 0.37)
                easing.type: Easing.OutCubic
            }
        }
    }

    MouseArea {
        id: mouseArea

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: function(mouse) {
            if (mouse.button !== Qt.LeftButton)
                return

            root._beginDrag(mouse.x)
        }
        onClicked: function(mouse) {
            if (mouse.button === Qt.RightButton)
                root.rightClicked()
        }
        onPositionChanged: function(mouse) {
            if (!root.dragging)
                return

            root._moveFromX(mouse.x)
        }
        onReleased: function(mouse) {
            if (mouse.button !== Qt.LeftButton)
                return

            root._endDrag()
        }
        onWheel: function(wheel) {
            var delta = wheel.angleDelta.y > 0 ? root.step : -root.step
            var next = Math.max(root.minimum, Math.min(root.maximum, root.liveValue + delta))
            if (root.integer)
                next = Math.round(next)

            root._holdingRelease = false
            releaseHold.stop()
            root.liveValue = next
            root.moved(next)
            root.released(next)
        }
    }
}
