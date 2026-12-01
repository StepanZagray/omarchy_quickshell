#!/usr/bin/env bash
# Renders one free-standing card with and without BorderSurface.shadow and
# reads the falloff off the capture. Guards three things the shader can get
# wrong in ways source review will not catch: that it runs at all (a bad .qsb
# renders opaque black), that it stays outside the card, and that it decays.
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
test_dir="$(mktemp -d /tmp/quickshell-card-shadow-visual.XXXXXX)"
runtime_dir="$test_dir/runtime"
config_dir="$test_dir/config-root"
mkdir -m 700 "$runtime_dir" "$test_dir/config" "$test_dir/cache" \
  "$test_dir/data" "$test_dir/state"
mkdir "$config_dir"
ln -s "$root_dir/tests/card-shadow-visual/shell.qml" "$config_dir/shell.qml"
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
  printf 'card-shadow-visual: isolated compositor did not start\n' >&2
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
      printf 'card-shadow-visual: compositor opened physical device %s\n' "$target" >&2
      exit 1
      ;;
  esac
done

start_shell() {
  local shadow_on="$1"
  local log_path="$2"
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
    CARD_SHADOW_VISUAL_ON="$shadow_on" \
    quickshell -p "$config_dir" >"$log_path" 2>&1 &
  qs_wrapper_pid=$!

  for _ in {1..150}; do
    rg -q 'Configuration Loaded' "$log_path" 2>/dev/null && break
    [[ -e "/proc/$qs_wrapper_pid" ]] || break
    sleep 0.02
  done
  rg -q 'Configuration Loaded' "$log_path" || {
    printf 'card-shadow-visual: Quickshell fixture did not load\n' >&2
    sed -n '1,220p' "$log_path" >&2
    exit 1
  }

  qs_pid="$(descendant_named "$qs_wrapper_pid" quickshell || descendant_named "$qs_wrapper_pid" qs || true)"
  qs_pid="${qs_pid:-$qs_wrapper_pid}"
}

stop_shell() {
  stop_process "$qs_pid"
  stop_process "$qs_wrapper_pid"
  qs_pid=""
  qs_wrapper_pid=""
}

capture() {
  local path="$1"
  env -i PATH=/usr/bin:/bin XDG_RUNTIME_DIR="$runtime_dir" \
    WAYLAND_DISPLAY="$wayland_display" grim -o HEADLESS-1 "$path"
}

start_shell 0 "$test_dir/quickshell-off.log"
sleep 0.35
capture "$test_dir/off.png"
stop_shell

start_shell 1 "$test_dir/quickshell-on.log"
sleep 0.35
capture "$test_dir/on.png"
stop_shell

if rg -i 'failed to create.*context|failed to initialize|shader|referenceerror|typeerror' \
    "$test_dir/quickshell-off.log" "$test_dir/quickshell-on.log"; then
  printf 'card-shadow-visual: fixture reported a rendering error\n' >&2
  exit 1
fi

python3 - "$test_dir" <<'PY'
import os
import sys
from PIL import Image

directory = sys.argv[1]
off = Image.open(os.path.join(directory, "off.png")).convert("RGB")
on = Image.open(os.path.join(directory, "on.png")).convert("RGB")
if off.size != (1280, 720) or on.size != off.size:
    raise SystemExit("card-shadow-visual: unexpected capture dimensions")

# Fixture geometry: a 400x240 card centred on a 1280x720 output.
card = (440, 240, 840, 480)
mid_y = 360

def luma(image, x, y):
    r, g, b = image.getpixel((x, y))
    return 0.299 * r + 0.587 * g + 0.114 * b

# The card itself must be untouched: the shadow is masked out of its interior.
for x, y in ((640, mid_y), (card[0] + 6, mid_y), (card[2] - 6, mid_y)):
    delta = abs(luma(on, x, y) - luma(off, x, y))
    if delta > 2:
        raise SystemExit(f"card-shadow-visual: shadow bled into the card at ({x},{y}); delta={delta:.1f}")

# Far backdrop must be untouched: the tail has to actually end.
for x, y in ((60, 60), (1220, 60), (60, 660), (1220, 660)):
    delta = abs(luma(on, x, y) - luma(off, x, y))
    if delta > 1:
        raise SystemExit(f"card-shadow-visual: shadow reached the far backdrop at ({x},{y}); delta={delta:.1f}")

# No unpainted hairline between the shadow and the card. SquircleSurface holds
# its paint back from the layout box, so a shadow masked against the box instead
# of the painted silhouette leaves a ring of full-strength backdrop right where
# the contact shadow should be darkest — a pale line tracing the whole card.
# Probing from d=2 outward, as the falloff walk below does, steps straight over
# it, so check the boundary pixels explicitly.
for d in (0, 1):
    for x, y in ((card[0] - 1 - d, mid_y), (card[2] + d, mid_y),
                 (640, card[1] - 1 - d), (640, card[3] + d)):
        darkening = luma(off, x, y) - luma(on, x, y)
        if darkening < 8:
            raise SystemExit(
                f"card-shadow-visual: unpainted gap between shadow and card at "
                f"({x},{y}), {d}px out; darkening={darkening:.1f}")

# Walk out from the right edge: darkened at contact, monotonically lighter,
# gone by the end of the tail. `spill` is depth + 2 = 16.
samples = [(d, luma(off, card[2] + d, mid_y) - luma(on, card[2] + d, mid_y))
           for d in range(2, 17)]
contact = samples[0][1]
if contact < 8:
    raise SystemExit(f"card-shadow-visual: no shadow at the card edge; darkening={contact:.1f}")
if samples[-1][1] > 1:
    raise SystemExit(f"card-shadow-visual: tail has not landed on zero; darkening={samples[-1][1]:.1f}")
for (d0, a), (d1, b) in zip(samples, samples[1:]):
    if b > a + 0.6:
        raise SystemExit(
            f"card-shadow-visual: falloff is not monotonic between {d0}px ({a:.1f}) and {d1}px ({b:.1f})")

# Every side casts, and the corners too. The corner probe sits just outside the
# superellipse arc, not outside the bounding box: with radius 20 the arc crosses
# the diagonal about 4.5px inside the box corner, so a box-corner sample would be
# reading the far tail and legitimately come back faint.
edges = {
    "left": luma(off, card[0] - 3, mid_y) - luma(on, card[0] - 3, mid_y),
    "right": luma(off, card[2] + 3, mid_y) - luma(on, card[2] + 3, mid_y),
    "top": luma(off, 640, card[1] - 3) - luma(on, 640, card[1] - 3),
    "bottom": luma(off, 640, card[3] + 3) - luma(on, 640, card[3] + 3),
    "corner": luma(off, card[0] + 1, card[1] + 1) - luma(on, card[0] + 1, card[1] + 1),
}
weak = {name: value for name, value in edges.items() if value < 6}
if weak:
    raise SystemExit(f"card-shadow-visual: sides missing their shadow: {weak}")

print("card-shadow-visual: "
      + " ".join(f"{name}={value:.1f}" for name, value in edges.items())
      + f" contact={contact:.1f} tail={samples[-1][1]:.1f}")
PY

if [[ -n "${CARD_SHADOW_TEST_ARTIFACT_DIR:-}" ]]; then
  install -d "$CARD_SHADOW_TEST_ARTIFACT_DIR"
  install -m 0644 "$test_dir/off.png" "$test_dir/on.png" \
    "$CARD_SHADOW_TEST_ARTIFACT_DIR/"
fi
