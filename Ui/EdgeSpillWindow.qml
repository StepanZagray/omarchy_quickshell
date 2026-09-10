// Edge-attached native surface with two distinct geometries:
//   native window = visual surface + one desktop-facing effect gutter
//   visualRect    = the bar/control surface callers position content inside

import QtQuick
import Quickshell
import qs.Commons

// QML items can paint outside their own bounds, but never outside their native
// window. Keeping that distinction here prevents glows and shadows from being
// clipped without forcing each effect caller to know about window geometry.
// The transparent gutter is excluded from both the compositor reservation and
// the input region.
PanelWindow {
    id: root

    property string edge: "top"
    property real visualThickness: 0
    property real spill: Style.borderGlow.spill
    property color visualColor: "transparent"
    property bool reserveSpace: true
    property bool parked: false
    property alias visualData: visualContent.data
    readonly property alias visualItem: visualContent
    readonly property bool vertical: edge === "left" || edge === "right"
    readonly property int nativeThickness: Math.max(1, Math.ceil(visualThickness + spill))
    readonly property real visualX: edge === "right" ? nativeThickness - visualThickness : 0
    readonly property real visualY: edge === "bottom" ? nativeThickness - visualThickness : 0
    readonly property rect visualRect: Qt.rect(visualX, visualY, vertical ? visualThickness : width, vertical ? height : visualThickness)

    function syncExclusion() {
        // Setting exclusiveZone itself selects Normal mode in Quickshell, so
        // assign the mode last to make the parked/overlay contract explicit.
        exclusiveZone = Math.round(visualThickness);
        exclusionMode = reserveSpace && !parked ? ExclusionMode.Normal : ExclusionMode.Ignore;
    }

    implicitWidth: vertical ? nativeThickness : 0
    implicitHeight: vertical ? 0 : nativeThickness
    color: "transparent"
    surfaceFormat.opaque: false
    onVisualThicknessChanged: syncExclusion()
    onReserveSpaceChanged: syncExclusion()
    onParkedChanged: syncExclusion()
    Component.onCompleted: syncExclusion()

    anchors {
        top: root.edge === "top" || root.vertical
        bottom: root.edge === "bottom" || root.vertical
        left: root.edge === "left" || !root.vertical
        right: root.edge === "right" || !root.vertical
    }

    // Park the entire native surface, including the effect gutter. Moving only
    // visualThickness would hide the bar while allowing its glow to leak back
    // through the transparent strip left onscreen.
    margins {
        top: root.parked && root.edge === "top" ? -root.nativeThickness : 0
        bottom: root.parked && root.edge === "bottom" ? -root.nativeThickness : 0
        left: root.parked && root.edge === "left" ? -root.nativeThickness : 0
        right: root.parked && root.edge === "right" ? -root.nativeThickness : 0
    }

    Rectangle {
        visible: !root.parked
        x: root.visualRect.x
        y: root.visualRect.y
        width: root.visualRect.width
        height: root.visualRect.height
        color: root.visualColor
    }

    Item {
        id: visualContent

        // Parking beyond one output can put the native surface on its neighbor.
        // Switch paint off immediately. Keep effective visibility (and child
        // Loaders) alive so restoring the bar does not rebuild its widgets.
        opacity: root.parked ? 0 : 1
        x: root.visualRect.x
        y: root.visualRect.y
        width: root.visualRect.width
        height: root.visualRect.height
    }

    // Decoration may paint through the gutter, but the gutter must never
    // enlarge pointer hit areas.
    mask: Region {
        x: root.visualRect.x
        y: root.visualRect.y
        width: root.parked ? 0 : root.visualRect.width
        height: root.parked ? 0 : root.visualRect.height
    }

}
