#!/usr/bin/env bash
set -euo pipefail

root_dir="$(cd "$(dirname "$0")/.." && pwd)"
out_dir="${1:-$root_dir/tools/design-lab/out/fullscreen-visibility}"
mkdir -p "$out_dir"
renderer="$root_dir/tools/design-lab/render-headless.sh"
fixture="$root_dir/tests/fullscreen-shell-visibility/shell.qml"

"$renderer" -f "$fixture" -m -W 1600 -H 1000 -s 7 -o "$out_dir/restored.png"
"$renderer" -f "$fixture" -m -W 1600 -H 1000 -s 1 -v fullscreen -o "$out_dir/fullscreen.png"
"$renderer" -f "$root_dir/tests/fullscreen-shell-visibility/lock.qml" \
  -P "$root_dir/tests/fixtures/wayland-frame-stall.py" \
  -m -W 1600 -H 1000 -s 7 -o "$out_dir/unlocked.png"

# Inspect actual compositor pixels: the lower output loses its chrome in
# fullscreen, the upper keeps its own bar, and no parked glyphs leak below it.
python3 - "$out_dir" <<'PY'
from pathlib import Path
import sys
from PIL import Image

out = Path(sys.argv[1])
def bright(image):
    return sum(image.convert("L").histogram()[81:])

restored = Image.open(out / "restored.png")
fullscreen = Image.open(out / "fullscreen.png")
neighbor = Image.open(out / "fullscreen-second.png")
unlocked = Image.open(out / "unlocked.png")
assert bright(restored.crop((0, 0, 200, 40))) > 20, "restored laptop bar must paint its label"
assert fullscreen.convert("RGB").getbbox() is None, "fullscreen output must have no bar or frame content"
assert bright(neighbor.crop((0, 0, 200, 40))) > 20, "neighbor must keep its own bar"
assert bright(neighbor.crop((0, neighbor.height - 64, neighbor.width, neighbor.height))) == 0, "parked bar must not paint on its neighbor"
assert bright(unlocked.crop((0, 0, 200, 40))) > 20, "bar must reappear after unlock even when hidden surfaces receive no frame callbacks"
print("PASS fullscreen, recovery, and stalled-frame unlock pixels on both outputs")
PY
