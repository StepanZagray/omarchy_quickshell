#!/usr/bin/env bash
# Renders three ListItem rows — resting, cursored, current — and reads the
# state paint off two captures. Guards what source review will not catch:
# that rows carry the signal-rail states (nothing at rest, quiet hover wash +
# the rail's glowing accent1 hover state as a 3px compact square, a 2px glowing
# accent1 rail with a left-to-right gradient bleed when current), that moving
# the cursor releases the old row completely, and that standalone horizontal
# and vertical indicators inherit the same glow.
set -euo pipefail

# Own PID namespace (--unshare-pid): bwrap keeps a reaper between the wrapper
# and the program, so look for the named process anywhere below the wrapper.
descendant_named() {
  local parent="$1" name="$2" child found
  for child in $(pgrep -P "$parent" 2>/dev/null); do
    if [[ "$(cat "/proc/$child/comm" 2>/dev/null)" == "$name" ]]; then
      echo "$child"
      return 0
    fi
    found="$(descendant_named "$child" "$name")" && { echo "$found"; return 0; }
  done
  return 1
}

root_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d /tmp/quickshell-cursor-row-visual.XXXXXX)"
runtime_dir="$test_dir/runtime"
config_dir="$test_dir/config-root"
mkdir -m 700 "$runtime_dir" "$test_dir/config" "$test_dir/cache" \
  "$test_dir/data" "$test_dir/state"
mkdir "$config_dir"
ln -s "$root_dir/tests/cursor-row-visual/shell.qml" "$config_dir/shell.qml"
ln -s "$root_dir/Commons" "$config_dir/Commons"
ln -s "$root_dir/shell.toml" "$config_dir/shell.toml"
ln -s "$root_dir/Ui" "$config_dir/Ui"
ln -s "$root_dir/fx" "$config_dir/fx"
ln -s "$root_dir/Chrome" "$config_dir/Chrome"
ln -s "$root_dir/plugins" "$config_dir/plugins"

sway_wrapper_pid=""
sway_pid=""
qs_wrapper_pid=""
qs_pid=""

wait_gone() {
  local pid="$1"
  local attempt
  for attempt in {1..50}; do
    [[ ! -e "/proc/$pid" ]] && return 0
    sleep 0.02
  done
  return 1
}

stop_process() {
  local pid="$1"
  [[ -z "$pid" || ! -e "/proc/$pid" ]] && return 0
  kill "$pid" 2>/dev/null || true
  wait_gone "$pid" || {
    kill -KILL "$pid" 2>/dev/null || true
    wait_gone "$pid"
  }
}

cleanup() {
  stop_process "$qs_pid" || true
  stop_process "$qs_wrapper_pid" || true
  stop_process "$sway_pid" || true
  stop_process "$sway_wrapper_pid" || true
  rm -r -- "$test_dir"
}
trap cleanup EXIT INT TERM

bwrap_common=(
  bwrap
  --unshare-user
  --unshare-pid
  --unshare-ipc
  --unshare-net
  --unshare-uts
  --unshare-cgroup-try
  --die-with-parent
  --ro-bind / /
  --dev /dev
  --proc /proc
  --tmpfs /run
  --bind "$test_dir" "$test_dir"
  --chdir "$root_dir"
)

"${bwrap_common[@]}" sh -c \
  'test ! -e /dev/dri && test ! -e /dev/input && test ! -e /dev/uinput && test ! -e /run/seatd.sock'

"${bwrap_common[@]}" env -i \
  PATH=/usr/bin:/bin \
  HOME=/home/stepan \
  XDG_RUNTIME_DIR="$runtime_dir" \
  XDG_CONFIG_HOME="$test_dir/config" \
  LC_ALL=C \
  WLR_BACKENDS=headless \
  WLR_RENDERER=pixman \
  WLR_HEADLESS_OUTPUTS=1 \
  WLR_LIBINPUT_NO_DEVICES=1 \
  WLR_NO_HARDWARE_CURSORS=1 \
  sway -d -c "$root_dir/tests/fixtures/ui-headless-sway.conf" \
  >"$test_dir/sway.log" 2>&1 &
sway_wrapper_pid=$!

for _ in {1..100}; do
  sway_socket="$(find "$runtime_dir" -maxdepth 1 -type s -name 'sway-ipc.*.sock' -print -quit)"
  wayland_socket="$(find "$runtime_dir" -maxdepth 1 -type s -name 'wayland-*' -print -quit)"
  [[ -n "$sway_socket" && -n "$wayland_socket" ]] && break
  sleep 0.02
done
[[ -n "${sway_socket:-}" && -n "${wayland_socket:-}" ]] || {
  printf 'cursor-row-visual: isolated compositor did not start\n' >&2
  sed -n '1,160p' "$test_dir/sway.log" >&2
  exit 1
}

sway_pid="$(descendant_named "$sway_wrapper_pid" sway || true)"
sway_pid="${sway_pid:-$sway_wrapper_pid}"
wayland_display="${wayland_socket##*/}"

rg -q 'Loading user-specified backends due to WLR_BACKENDS: headless' "$test_dir/sway.log"
rg -q 'Creating pixman renderer' "$test_dir/sway.log"
rg -q 'Created shm allocator' "$test_dir/sway.log"
SWAYSOCK="$sway_socket" swaymsg -r -t get_outputs \
  | python3 -c 'import json,sys; outputs=json.load(sys.stdin); assert [o["name"] for o in outputs if o["active"]] == ["HEADLESS-1"]'

for fd in /proc/"$sway_pid"/fd/*; do
  target="$(readlink "$fd" 2>/dev/null || true)"
  case "$target" in
    /dev/dri/*|/dev/input/*|/dev/uinput|/dev/tty*)
      printf 'cursor-row-visual: compositor opened physical device %s\n' "$target" >&2
      exit 1
      ;;
  esac
done

"${bwrap_common[@]}" env -i \
  PATH=/usr/bin:/bin \
  HOME=/home/stepan \
  XDG_RUNTIME_DIR="$runtime_dir" \
  XDG_CONFIG_HOME="$test_dir/config" \
  XDG_CACHE_HOME="$test_dir/cache" \
  XDG_DATA_HOME="$test_dir/data" \
  XDG_STATE_HOME="$test_dir/state" \
  WAYLAND_DISPLAY="$wayland_display" \
  QT_QPA_PLATFORM=wayland \
  QSG_RHI_BACKEND=opengl \
  LIBGL_ALWAYS_SOFTWARE=1 \
  MESA_LOADER_DRIVER_OVERRIDE=llvmpipe \
  quickshell -p "$config_dir" >"$test_dir/quickshell.log" 2>&1 &
qs_wrapper_pid=$!

for _ in {1..150}; do
  rg -q 'Configuration Loaded' "$test_dir/quickshell.log" 2>/dev/null && break
  [[ -e "/proc/$qs_wrapper_pid" ]] || break
  sleep 0.02
done
rg -q 'Configuration Loaded' "$test_dir/quickshell.log" || {
  printf 'cursor-row-visual: Quickshell fixture did not load\n' >&2
  sed -n '1,220p' "$test_dir/quickshell.log" >&2
  exit 1
}

qs_pid="$(descendant_named "$qs_wrapper_pid" quickshell || descendant_named "$qs_wrapper_pid" qs || true)"
qs_pid="${qs_pid:-$qs_wrapper_pid}"

capture() {
  local path="$1"
  env -i PATH=/usr/bin:/bin XDG_RUNTIME_DIR="$runtime_dir" \
    WAYLAND_DISPLAY="$wayland_display" grim -o HEADLESS-1 "$path"
}

# Fixture beats: cursor lands on the middle row at 150ms, moves to the top row
# at 1400ms, and a dedicated long-duration hover dot begins closing at 500ms.
# The first capture catches that probe mid-close; the second captures the
# settled destination state.
sleep 0.9
capture "$test_dir/cursor-middle.png"
sleep 1.4
capture "$test_dir/cursor-top.png"

if rg -i 'failed to create.*context|failed to initialize|shader|referenceerror|typeerror|cannot assign|is not a type' \
    "$test_dir/quickshell.log"; then
  printf 'cursor-row-visual: fixture reported a rendering error\n' >&2
  exit 1
fi

python3 - "$test_dir" <<'PY'
import os
import sys
from PIL import Image

directory = sys.argv[1]
first = Image.open(os.path.join(directory, "cursor-middle.png")).convert("RGB")
second = Image.open(os.path.join(directory, "cursor-top.png")).convert("RGB")
if first.size != (1280, 720) or second.size != first.size:
    raise SystemExit("cursor-row-visual: unexpected capture dimensions")

# Fixture geometry: 400x40 rows at x=440, y 200 / 260 / 320.
TOP, MIDDLE, CURRENT = 220, 280, 340
CENTER_X = 640

def luma(image, x, y):
    r, g, b = image.getpixel((x, y))
    return 0.299 * r + 0.587 * g + 0.114 * b

# Rows wear the signal-rail states. With the fixture's red accent1:
#   rest    — nothing (backdrop luma, no left-edge paint)
#   cursor  — quiet foreground wash + the rail's hover state: the active
#             accent/glow treatment reduced to a 3px square
#   current — a 2px opaque red rail at the same left inset, a red gradient
#             bleed strongest beside the rail and spent by mid-row
ROW_L, ROW_R = 440, 839

def rail_red(image, y):
    """Strongest red-dominant pixel in the rail zone at the row's left."""
    best = 0
    for x in range(ROW_L + 1, ROW_L + 13):
        r, g, b = image.getpixel((x, y))
        if r - max(g, b) > 40:
            best = max(best, r)
    return best

def filament_luma(image, y):
    """Brightest pixel in the hover-line zone, relative to nothing painted."""
    return max(luma(image, x, y) for x in range(ROW_L + 1, ROW_L + 13))

def bleed_red(image, y):
    """Red dominance of the gradient just clear of the rail."""
    return max(r - max(g, b)
               for x in range(ROW_L + 14, ROW_L + 26)
               for (r, g, b) in (image.getpixel((x, y)),))

def red_dominance(image, x, y):
    r, g, b = image.getpixel((x, y))
    return r - max(g, b)

backdrop = luma(first, 100, 100)
resting = luma(first, CENTER_X, TOP)
cursor_fill = luma(first, CENTER_X, MIDDLE)
current_fill = luma(first, CENTER_X, CURRENT)

# Resting: bare.
if abs(resting - backdrop) > 2:
    raise SystemExit(f"cursor-row-visual: resting row is painted; delta={abs(resting - backdrop):.1f}")
if filament_luma(first, TOP) - backdrop > 8:
    raise SystemExit("cursor-row-visual: resting row shows left-edge paint")

# Cursor: quiet wash plus the active-colored square filament and its glow.
if not 2 <= cursor_fill - backdrop <= 12:
    raise SystemExit(
        f"cursor-row-visual: cursor hover wash off; delta={cursor_fill - backdrop:.1f}")
cursor_filament = filament_luma(first, MIDDLE)
if cursor_filament - backdrop < 40:
    raise SystemExit(f"cursor-row-visual: cursor filament missing; peak={cursor_filament:.1f}")
if rail_red(first, MIDDLE) < 180:
    raise SystemExit("cursor-row-visual: cursor square must use the active accent")
if max(rail_red(first, y) for y in (MIDDLE - 3, MIDDLE + 3)) > 8:
    raise SystemExit("cursor-row-visual: compact cursor indicator is taller than 3px")
if max(luma(first, x, MIDDLE) for x in range(ROW_L + 2, ROW_L + 6)) - cursor_fill < 4:
    raise SystemExit("cursor-row-visual: cursor indicator glow missing")

# Hover -> rest: the close shader must consume the same compact dot geometry
# that was visible at the start. Switching back to the active extent first
# makes the disappearing mark flash as a vertical line.
def probe_red(image, y):
    best = 0
    for x in range(996, 1009):
        r, g, b = image.getpixel((x, y))
        if r - max(g, b) > 40:
            best = max(best, r)
    return best

probe_center = max(probe_red(first, y) for y in range(MIDDLE - 2, MIDDLE + 3))
probe_outer = max(probe_red(first, y)
                  for y in (*range(MIDDLE - 10, MIDDLE - 3),
                            *range(MIDDLE + 4, MIDDLE + 11)))
if probe_center < 40:
    raise SystemExit("cursor-row-visual: hover indicator close frame is missing")
if probe_outer > 8:
    raise SystemExit(
        f"cursor-row-visual: hover indicator closes as a line; outer-red={probe_outer}")

# Current: the charged rail plus its gradient bleed, spent by mid-row.
if rail_red(first, CURRENT) < 180:
    raise SystemExit("cursor-row-visual: current accent rail missing")
if bleed_red(first, CURRENT) < 8:
    raise SystemExit("cursor-row-visual: current gradient bleed missing")
if abs(current_fill - backdrop) > 8:
    raise SystemExit(
        f"cursor-row-visual: current row mid-point should be nearly bare; delta={abs(current_fill - backdrop):.1f}")

# Second capture: the cursor moved — the top row took the wash and square
# filament, the middle row went back to nothing, the rail stayed on the
# current row.
if not 2 <= luma(second, CENTER_X, TOP) - backdrop <= 12:
    raise SystemExit("cursor-row-visual: moved cursor did not take the wash")
if filament_luma(second, TOP) - backdrop < 40:
    raise SystemExit("cursor-row-visual: moved cursor did not take the filament")
released = luma(second, CENTER_X, MIDDLE)
if abs(released - backdrop) > 2 or filament_luma(second, MIDDLE) - backdrop > 8:
    raise SystemExit("cursor-row-visual: released row kept paint")
if rail_red(second, CURRENT) < 180:
    raise SystemExit("cursor-row-visual: current rail did not persist")

# Shared primitive coverage. The standalone fixtures use the same red ink and
# sit well clear of the rows: sample two pixels beyond each visible stroke,
# where only BorderGlow can paint.
horizontal_halo = red_dominance(first, 550, 418)
vertical_halo = red_dominance(first, 898, 470)
if horizontal_halo < 8:
    raise SystemExit(
        f"cursor-row-visual: horizontal indicator glow missing; dominance={horizontal_halo}")
if vertical_halo < 8:
    raise SystemExit(
        f"cursor-row-visual: vertical indicator glow missing; dominance={vertical_halo}")

print("cursor-row-visual: "
      f"wash={cursor_fill - backdrop:.1f} filament={cursor_filament - backdrop:.1f} "
      f"hover-close-center={probe_center} hover-close-outer={probe_outer} "
      f"rail={rail_red(first, CURRENT)} bleed={bleed_red(first, CURRENT)} "
      f"horizontal-glow={horizontal_halo} vertical-glow={vertical_halo}")
PY

if [[ -n "${CURSOR_ROW_TEST_ARTIFACT_DIR:-}" ]]; then
  install -d "$CURSOR_ROW_TEST_ARTIFACT_DIR"
  install -m 0644 "$test_dir/cursor-middle.png" "$test_dir/cursor-top.png" \
    "$CURSOR_ROW_TEST_ARTIFACT_DIR/"
fi
