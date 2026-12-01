#!/usr/bin/env bash
# Pixel regression for the media artwork glow fixture. --captures DIR reuses freshly
# rendered media-glow{,-changed,-off}.png evidence instead of rendering again.
set -euo pipefail
root_dir="$(cd "$(dirname "$0")/.." && pwd)"
if [[ "${1:-}" == --captures ]]; then
  captures="$2"
else
  captures="$(mktemp -d /tmp/media-glow-test.XXXXXX)"
  trap 'rm -r -- "$captures"' EXIT
  for variant in probe probe-changed probe-off; do
    suffix="${variant#probe}"
    "$root_dir/tools/headless/render.sh" -f "$root_dir/tests/fixtures/panels/media.qml" -v "$variant" \
      -o "$captures/media-glow$suffix.png"
  done
fi

python3 - "$root_dir" "$captures" <<'PY'
import sys
from pathlib import Path
from PIL import Image

root, captures = map(Path, sys.argv[1:])
widget = (root / 'plugins/services/media/BarWidget.qml').read_text()
block = widget.split('id: artGlow', 1)[1].split('SquircleClipHost', 1)[0]
for binding in ('anchors.fill: artFrame', 'sourceItem: artFrame',
                'radius: artFrame.effectiveRadius', 'power: artFrame.power',
                'coverArt.status === Image.Ready', 'opacity: glowTransition.progress'):
    assert binding in block, f'Production artwork glow lost {binding}'
assert 'variant:' not in block, 'BarWidget now overrides the glow variant; the probe sheet no longer guards production'

# The probe sheet renders ArtworkGlow's default variant. If the two drift the
# pixel assertions below still pass while guarding something nobody ships.
glow_default = (root / 'fx/ArtworkGlow.qml').read_text()
page = (root / 'tests/fixtures/panels/media.qml').read_text()
shipped = glow_default.split('property string variant:', 1)[1].split('\n', 1)[0].strip().strip('"')
probed = page.split('readonly property string productionVariant:', 1)[1].split('\n', 1)[0].strip().strip('"')
assert shipped == probed, f'Probe sheet guards {probed!r} but ArtworkGlow ships {shipped!r}'
assert shipped in glow_default.split('readonly property var tuning:', 1)[1], f'Unknown default variant {shipped!r}'

on, changed, off = [Image.open(captures / f'media-glow{s}.png').convert('RGB')
                    for s in ('', '-changed', '-off')]
assert on.size == changed.size == off.size
background = off.getpixel((0, 0))
# Find solid covers in the glow-off capture, avoiding fixed screen coordinates.
mask = {(x, y) for y in range(off.height) for x in range(off.width)
        if max(abs(a-b) for a, b in zip(off.getpixel((x, y)), background)) > 55}
boxes = []
while mask:
    todo = [mask.pop()]
    xs, ys = [], []
    while todo:
        x, y = todo.pop()
        xs.append(x)
        ys.append(y)
        for neighbor in ((x-1, y), (x+1, y), (x, y-1), (x, y+1)):
            if neighbor in mask:
                mask.remove(neighbor)
                todo.append(neighbor)
    if max(xs)-min(xs) > 90 and max(ys)-min(ys) > 90:
        boxes.append((min(xs), min(ys), max(xs)+1, max(ys)+1))
boxes.sort(key=lambda b: (b[1], b[0]))
assert len(boxes) == 7, f'Expected seven loaded artwork samples, found {boxes}'

def delta(x, y, first=on, second=off):
    return max(abs(a-b) for a, b in zip(first.getpixel((x, y)), second.getpixel((x, y))))

_, normal, half, large, square, wide, rounder = boxes
x, y, right, bottom = normal
step = round((bottom-y) / 24)
cy = (y+bottom)//2
contact = delta(x-step, cy)
assert contact > 25, 'Shader did not render a visible halo'
assert delta(x-3*step, cy) < contact, 'Glow must fall off away from the artwork'
assert delta(x-6*step, cy) <= 2, 'Glow leaks past its finite bounds'
assert delta(x-step, y-step) < contact, 'Corner halo became rectangular'
assert delta(x-step, cy, changed, on) > 15, 'Artwork replacement left a stale glow'
half_contact = delta(half[0]-step, (half[1]+half[3])//2)
assert 0.35 < half_contact/contact < 0.65, 'Transition opacity is not respected'
assert delta(large[0]-step, large[1]-step) < contact*0.5, 'Large corner radius was lost'
assert delta(large[0]-step, large[1]+3*step) > delta(rounder[0]-step, rounder[1]+3*step)*1.5, 'Squircle power was lost'
assert delta(wide[0]-step, (wide[1]+wide[3])//2) > 25
assert delta(wide[2]+step, (wide[1]+wide[3])//2) > 25, 'Wide artwork glow was stretched or cropped'
assert off.getpixel((x-step, cy)) == background, 'Hidden glow left a stale halo'
print('PASS media glow: squircle radius/power, falloff, wide art, transition, artwork replacement, hidden state')
PY
