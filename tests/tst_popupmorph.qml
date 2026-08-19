import QtQuick
import QtTest
import "../fx/PopupMorph.js" as PopupMorph

TestCase {
    name: "PopupMorph"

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
        verify(PopupMorph.sharesSpace(
            geometry(Qt.rect(4, 40, 240, 180), true, false, false),
            geometry(Qt.rect(4, 40, 420, 360), true, false, false)));
    }

    function test_unrelated_corners_stay_independent() {
        verify(!PopupMorph.sharesSpace(
            geometry(Qt.rect(4, 40, 240, 180), true, false, false),
            geometry(Qt.rect(1276, 40, 240, 180), false, true, false)));
    }

    function test_separate_top_pockets_stay_independent() {
        verify(!PopupMorph.sharesSpace(
            geometry(Qt.rect(100, 40, 200, 180), false, false, false),
            geometry(Qt.rect(900, 40, 200, 180), false, false, false)));
    }

    function test_effect_bounds_include_eight_pixels_inside_and_outside() {
        const effect = PopupMorph.effectRect(Qt.rect(4, 40, 240, 180),
                                              Qt.rect(4, 40, 240, 300));
        compare(PopupMorph.effectInset(), 8);
        compare(PopupMorph.effectOutset(), 8);
        compare(effect.x, -4);
        compare(effect.y, 212);
        compare(effect.width, 256);
        compare(effect.height, 136);
    }

    function test_effect_bounds_clamp_outward_band_to_workspace_hole() {
        const effect = PopupMorph.effectRect(Qt.rect(4, 40, 240, 180),
                                              Qt.rect(4, 40, 240, 300));
        const clamped = PopupMorph.intersectRect(
            effect, Qt.rect(4, 40, 1592, 856));
        compare(clamped.x, 4);
        compare(clamped.y, 212);
        compare(clamped.width, 248);
        compare(clamped.height, 136);
    }

    function test_width_and_height_delta_bounds_union() {
        const effect = PopupMorph.effectRect(Qt.rect(100, 40, 200, 180),
                                              Qt.rect(60, 40, 240, 260));
        compare(effect.x, 52);
        compare(effect.y, 32);
        compare(effect.width, 256);
        compare(effect.height, 276);
    }

    function test_addition_and_removal_are_independent() {
        verify(PopupMorph.hasAddition(Qt.rect(100, 40, 200, 180),
                                      Qt.rect(60, 40, 240, 160)));
        verify(PopupMorph.hasRemoval(Qt.rect(100, 40, 200, 180),
                                     Qt.rect(60, 40, 240, 160)));
    }

    function test_shrink_chrome_runs_for_full_global_duration() {
        verify(PopupMorph.removalEffectActive(0.49));
        verify(PopupMorph.removalEffectActive(0.90));
        verify(PopupMorph.removalEffectActive(0.999));
        verify(!PopupMorph.removalEffectActive(1.0));
    }

    function test_geometry_uses_global_duration_and_remaining_phase() {
        compare(PopupMorph.geometryDurationFactor(Qt.rect(4, 40, 300, 360),
                                                  Qt.rect(4, 40, 240, 180)),
                1.0);
        compare(PopupMorph.geometryDurationFactor(Qt.rect(4, 40, 300, 360),
                                                  Qt.rect(4, 40, 240, 180),
                                                  0.25),
                0.75);
        compare(PopupMorph.geometryDurationFactor(Qt.rect(4, 40, 300, 360),
                                                  Qt.rect(4, 40, 240, 180),
                                                  0.50),
                0.5);
        compare(PopupMorph.geometryDurationFactor(Qt.rect(4, 40, 240, 180),
                                                  Qt.rect(4, 40, 300, 360)),
                1.0);
        compare(PopupMorph.geometryDurationFactor(Qt.rect(4, 40, 240, 180),
                                                  Qt.rect(4, 40, 300, 360),
                                                  0.25),
                0.75);
        compare(PopupMorph.geometryDurationFactor(Qt.rect(100, 40, 240, 180),
                                                  Qt.rect(60, 40, 240, 160),
                                                  0.25),
                0.75);
    }
}
