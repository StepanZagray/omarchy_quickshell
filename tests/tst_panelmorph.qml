import QtQuick
import QtTest
import "../fx"
import "../fx/PanelMorph.js" as PanelMorph

TestCase {
    name: "PanelMorph"

    PanelMorphTransition {
        id: transition

        duration: 10000
    }

    function cleanup() {
        transition.stopAtTarget(Qt.rect(4, 40, 240, 180));
    }

    function geometry(rect, left, right, bottom, screen) {
        return {
            "rect": rect,
            "attachLeft": !!left,
            "attachRight": !!right,
            "attachBottom": !!bottom,
            "screenName": screen || "HEADLESS-1"
        };
    }

    function test_shared_corner_reuses_space() {
        verify(PanelMorph.sharesSpace(
            geometry(Qt.rect(4, 40, 240, 180), true, false, false),
            geometry(Qt.rect(4, 40, 420, 360), true, false, false)));
    }

    function test_unrelated_corners_stay_independent() {
        verify(!PanelMorph.sharesSpace(
            geometry(Qt.rect(4, 40, 240, 180), true, false, false),
            geometry(Qt.rect(1276, 40, 240, 180), false, true, false)));
    }

    function test_usable_bottom_right_resize_still_remorphs_locally() {
        const previous = Qt.rect(1074, 652, 200, 60);
        const target = Qt.rect(1014, 652, 260, 60);

        transition.stopAtTarget(previous);
        transition.retarget(previous, target);

        verify(transition.active);
        compare(transition.fromRect, previous);
        compare(transition.toRect, target);
        verify(transition.effectRect.x >= 1000);
        verify(transition.effectRect.width < 100);
    }

    function test_separate_top_pockets_stay_independent() {
        verify(!PanelMorph.sharesSpace(
            geometry(Qt.rect(100, 40, 200, 180), false, false, false),
            geometry(Qt.rect(900, 40, 200, 180), false, false, false)));
    }

    // A bottom-centre pocket — the OSD notice — runs along the bottom rail the
    // same way a top-centre one runs along the top. Being glued to the bottom
    // is not on its own a claim to the whole rail.
    function test_separate_bottom_pockets_stay_independent() {
        verify(!PanelMorph.sharesSpace(
            geometry(Qt.rect(100, 600, 200, 60), false, false, true),
            geometry(Qt.rect(900, 600, 200, 60), false, false, true)));
    }

    function test_overlapping_bottom_pockets_hand_off() {
        verify(PanelMorph.sharesSpace(
            geometry(Qt.rect(500, 600, 200, 60), false, false, true),
            geometry(Qt.rect(520, 600, 260, 60), false, false, true)));
    }

    // The notice sits on the same rail as the corner chip but is a different
    // pocket: they must never take each other's slot.
    function test_bottom_centre_and_corner_chip_are_independent() {
        verify(!PanelMorph.sharesSpace(
            geometry(Qt.rect(500, 600, 200, 60), false, false, true),
            geometry(Qt.rect(1014, 652, 260, 60), false, true, true)));
    }

    function test_effect_bounds_include_eight_pixels_inside_and_outside() {
        const effect = PanelMorph.effectRect(Qt.rect(4, 40, 240, 180),
                                              Qt.rect(4, 40, 240, 300));
        compare(PanelMorph.effectInset(), 8);
        compare(PanelMorph.effectOutset(), 8);
        compare(effect.x, -4);
        compare(effect.y, 212);
        compare(effect.width, 256);
        compare(effect.height, 136);
    }

    function test_effect_bounds_clamp_outward_band_to_workspace_hole() {
        const effect = PanelMorph.effectRect(Qt.rect(4, 40, 240, 180),
                                              Qt.rect(4, 40, 240, 300));
        const clamped = PanelMorph.intersectRect(
            effect, Qt.rect(4, 40, 1592, 856));
        compare(clamped.x, 4);
        compare(clamped.y, 212);
        compare(clamped.width, 248);
        compare(clamped.height, 136);
    }

    function test_effect_bounds_do_not_union_zero_geometry_with_target() {
        const target = Qt.rect(1320, 820, 260, 60);
        const effect = PanelMorph.effectRect(Qt.rect(4, 40, 0, 0), target);

        compare(effect.x, target.x);
        compare(effect.y, target.y);
        compare(effect.width, target.width);
        compare(effect.height, target.height);
    }

    function test_width_and_height_delta_bounds_union() {
        const effect = PanelMorph.effectRect(Qt.rect(100, 40, 200, 180),
                                              Qt.rect(60, 40, 240, 260));
        compare(effect.x, 52);
        compare(effect.y, 32);
        compare(effect.width, 256);
        compare(effect.height, 276);
    }

    function test_addition_and_removal_are_independent() {
        verify(PanelMorph.hasAddition(Qt.rect(100, 40, 200, 180),
                                      Qt.rect(60, 40, 240, 160)));
        verify(PanelMorph.hasRemoval(Qt.rect(100, 40, 200, 180),
                                     Qt.rect(60, 40, 240, 160)));
    }

    function test_shrink_chrome_runs_for_full_global_duration() {
        verify(PanelMorph.removalEffectActive(0.49));
        verify(PanelMorph.removalEffectActive(0.90));
        verify(PanelMorph.removalEffectActive(0.999));
        verify(!PanelMorph.removalEffectActive(1.0));
    }

    function test_geometry_uses_global_duration_and_remaining_phase() {
        compare(PanelMorph.geometryDurationFactor(Qt.rect(4, 40, 300, 360),
                                                  Qt.rect(4, 40, 240, 180)),
                1.0);
        compare(PanelMorph.geometryDurationFactor(Qt.rect(4, 40, 300, 360),
                                                  Qt.rect(4, 40, 240, 180),
                                                  0.25),
                0.75);
        compare(PanelMorph.geometryDurationFactor(Qt.rect(4, 40, 300, 360),
                                                  Qt.rect(4, 40, 240, 180),
                                                  0.50),
                0.5);
        compare(PanelMorph.geometryDurationFactor(Qt.rect(4, 40, 240, 180),
                                                  Qt.rect(4, 40, 300, 360)),
                1.0);
        compare(PanelMorph.geometryDurationFactor(Qt.rect(4, 40, 240, 180),
                                                  Qt.rect(4, 40, 300, 360),
                                                  0.25),
                0.75);
        compare(PanelMorph.geometryDurationFactor(Qt.rect(100, 40, 240, 180),
                                                  Qt.rect(60, 40, 240, 160),
                                                  0.25),
                0.75);
    }

    function test_remorph_requires_finite_positive_geometry() {
        verify(PanelMorph.isUsableRect(Qt.rect(1014, 654, 260, 60)));
        verify(!PanelMorph.isUsableRect(Qt.rect(4, 40, 0, 60)));
        verify(!PanelMorph.isUsableRect({
            "x": NaN, "y": 40, "width": 260, "height": 60
        }));
        verify(!PanelMorph.isUsableRect({
            "x": 1014, "y": 654, "width": Infinity, "height": 60
        }));
    }

    function test_zero_sized_previous_geometry_snaps_to_bottom_right_target() {
        const previous = Qt.rect(4, 40, 0, 0);
        const target = Qt.rect(1320, 820, 260, 60);

        transition.stopAtTarget(previous);
        transition.retarget(previous, target);

        verify(!transition.active);
        compare(transition.phase, 1);
        compare(transition.fromRect, target);
        compare(transition.toRect, target);
    }

    function test_zero_sized_target_stops_stale_remorph() {
        const previous = Qt.rect(1014, 652, 260, 60);
        const target = Qt.rect(4, 40, 0, 0);

        transition.stopAtTarget(previous);
        transition.retarget(previous, target);

        verify(!transition.active);
        compare(transition.phase, 1);
        compare(transition.fromRect, target);
        compare(transition.toRect, target);
    }
}
