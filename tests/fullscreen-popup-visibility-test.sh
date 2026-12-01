#!/usr/bin/env bash
# A fullscreen window unmaps the desktop frame on its output, so the OSD and
# every bar flyout must detach and carry their own border, body and shadow.
# Renders the fixture in all three states and asserts the pixels agree.
set -euo pipefail

root_dir="$(cd "$(dirname "$0")/.." && pwd)"
out_dir="${1:-$(mktemp -d /tmp/fullscreen-popup-visibility.XXXXXX)}"
mkdir -p "$out_dir"
# -T: the body-coverage thresholds below are calibrated against the stock
# (opaque) palette, not the project shell.toml's translucent popups.
renderer() { "$root_dir/tools/headless/render.sh" -T "$@"; }
fixture="$root_dir/tests/fullscreen-popup-visibility/shell.qml"

renderer -f "$fixture" -W 1280 -H 720 -s 3.2 -o "$out_dir/framed.png"
renderer -f "$fixture" -W 1280 -H 720 -s 3.2 -v fullscreen -o "$out_dir/fullscreen.png"
renderer -f "$fixture" -W 1280 -H 720 -s 3.2 -v enter -o "$out_dir/enter.png"
renderer -f "$fixture" -W 1280 -H 720 -s 3.2 -v system-only -o "$out_dir/system-only.png"
# Mid-beat. The probe variants stretch the animation to 3s and raise the OSD at
# 1.5s, so this lands partway through the construction however slowly the
# sandbox started.
renderer -f "$fixture" -W 1280 -H 720 -s 2.6 -v beat-fullscreen -o "$out_dir/beat-mid.png"

python3 - "$out_dir" <<'PY'
from pathlib import Path
import sys
from PIL import Image

out = Path(sys.argv[1])
# Style.shadow.spill is 14 + 2; allow the AA/shadow tail its first pixels.
SPILL = 16
TOLERANCE = 4


def gray(name):
    return Image.open(out / name).convert("L")


def corner_margins(image):
    """Distance from the output's bottom-right corner to the OSD chip."""
    width, height = image.size
    pixels = image.load()
    right = bottom = None
    for y in range(height - 140, height):
        for x in range(width - 300, width):
            if pixels[x, y] > 12:
                right = x if right is None else max(right, x)
                bottom = y if bottom is None else max(bottom, y)
    assert right is not None, "the OSD chip must paint at all"
    return width - 1 - right, height - 1 - bottom


def flyout_has_body(image):
    """The detached flyout card paints a body, not just its label."""
    # The card sits in the upper right; its interior is Color.panels.background,
    # which is lighter than the empty output but darker than the label.
    band = image.crop((940, 40, 1180, 90))
    lit = sum(band.histogram()[6:])
    return lit > band.width * band.height * 0.5


fullscreen = gray("fullscreen.png")
right, bottom = corner_margins(fullscreen)
assert right >= SPILL - TOLERANCE, f"free-standing OSD chip is {right}px from the right edge, shadow would be cut"
assert bottom >= SPILL - TOLERANCE, f"free-standing OSD chip is {bottom}px from the bottom edge, shadow would be cut"
assert flyout_has_body(fullscreen), "flyout over a fullscreen output must paint its own card body"
assert flyout_has_body(gray("enter.png")), "flyout must pick up its own card body when the output goes fullscreen"
# Framed: the frame owns the pocket, so the chip is flush against the rail.
framed_right, framed_bottom = corner_margins(gray("framed.png"))
assert framed_right < SPILL - TOLERANCE, "framed OSD chip must stay tucked into the frame rail"

# One request must map to exactly one card. Free-standing, Ui/BorderSurface
# paints its body for as long as it is mapped, so an idle channel that stays
# mapped shows up as an empty box beside the live one.
system_only = gray("system-only.png")
centre = system_only.crop((400, 600, 900, 720))
assert sum(centre.histogram()[6:]) == 0, "a volume-only OSD must not also paint a notice at bottom centre"

# And the chip's row sits square in the card rather than low and right, which
# is what the frame-join bias does once there is no join.
def chip_content_offsets(image):
    width, height = image.size
    pixels = image.load()
    box = [None, None, None, None]
    for y in range(height - 140, height):
        for x in range(width - 300, width):
            if pixels[x, y] > 55:
                box = [min(box[0], x) if box[0] is not None else x,
                       min(box[1], y) if box[1] is not None else y,
                       max(box[2], x) if box[2] is not None else x,
                       max(box[3], y) if box[3] is not None else y]
    rows = [y for y in range(box[1] + 6, box[3] - 5)
            if any(pixels[x, y] > 70 for x in range(box[0] + 8, box[2] - 7))]
    return rows[0] - box[1], box[3] - rows[-1]


above, below = chip_content_offsets(system_only)
assert abs(above - below) <= 2, f"free-standing chip content is off centre: {above}px above, {below}px below"


# A free-standing card owns its own background, so the background is part of
# what constructs. Layering only the glyphs left the body appearing whole on
# frame one and the construction visible only inside it — mid-beat coverage of
# the card's own footprint was 99%, i.e. the card simply appeared.
def body_coverage(image, box):
    crop = image.crop(box)
    pixels = crop.load()
    lit = sum(1 for y in range(crop.height) for x in range(crop.width) if pixels[x, y] > 14)
    return lit / (crop.width * crop.height)


def chip_box(image):
    width, height = image.size
    pixels = image.load()
    points = [(x, y) for y in range(height - 140, height)
              for x in range(width - 320, width) if pixels[x, y] > 14]
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    return min(xs), min(ys), max(xs) + 1, max(ys) + 1


box = chip_box(system_only)
assert body_coverage(system_only, box) > 0.9, "the settled chip must fill its own footprint"
beat = gray("beat-mid.png")
mid = body_coverage(beat, box)
assert 0.02 < mid < 0.85, f"free-standing OSD body must construct, not appear: {mid:.0%} covered mid-beat"


def flyout_box(image):
    pixels = image.load()
    points = [(x, y) for y in range(20, 260) for x in range(880, 1240)
              if pixels[x, y] > 14]
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    return min(xs), min(ys), max(xs) + 1, max(ys) + 1


# Ui/KeyboardPanel backs every bar flyout, and free-standing it has to construct
# its background the same way — layering only the glyphs left it at 99.9%
# covered mid-beat, i.e. the card appeared and only its contents resolved.
flyout = flyout_box(gray("fullscreen.png"))
assert body_coverage(gray("fullscreen.png"), flyout) > 0.9, "the settled flyout must fill its own footprint"
flyout_mid = body_coverage(beat, flyout)
assert 0.02 < flyout_mid < 0.85, f"free-standing flyout body must construct, not appear: {flyout_mid:.0%} covered mid-beat"
print("PASS fullscreen popup detachment, card body, shadow room, single card, centred chip, constructing backgrounds")
PY
