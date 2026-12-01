#!/usr/bin/env bash
# Measures the frame-attached pocket shadow (Chrome/shaders/pocketShadow.frag,
# wired by Chrome/WidgetBorder) and the free-standing card shadow
# (fx/shaders/cardShadow.frag, wired by fx/CardShadow via Ui/BorderSurface) in
# one capture, over one flat opaque backdrop, and reports the darkening profile
# of each as a function of perpendicular distance from its casting edge.
#
# Both are sampled along a long straight edge, far from any corner, join or
# rail, so the pocket shader's union-with-the-frame term is inert and the two
# are being compared on the part of the field they are supposed to share.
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
test_dir="$(mktemp -d /tmp/quickshell-shadow-parity.XXXXXX)"
runtime_dir="$test_dir/runtime"
config_dir="$test_dir/config-root"
mkdir -m 700 "$runtime_dir" "$test_dir/config" "$test_dir/cache" \
  "$test_dir/data" "$test_dir/state"
mkdir "$config_dir"
ln -s "$root_dir/tests/shadow-parity/shell.qml" "$config_dir/shell.qml"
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
  printf 'shadow-parity: isolated compositor did not start\n' >&2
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
      printf 'shadow-parity: compositor opened physical device %s\n' "$target" >&2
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
    SHADOW_PARITY_ON="$shadow_on" \
    quickshell -p "$config_dir" >"$log_path" 2>&1 &
  qs_wrapper_pid=$!

  for _ in {1..300}; do
    rg -q 'Configuration Loaded' "$log_path" 2>/dev/null && break
    [[ -e "/proc/$qs_wrapper_pid" ]] || break
    sleep 0.02
  done
  rg -q 'Configuration Loaded' "$log_path" || {
    printf 'shadow-parity: Quickshell fixture did not load\n' >&2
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

# Both presentations settle on the same PanelContentTransition beat; give them
# far longer than one animation duration before reading anything.
start_shell 0 "$test_dir/quickshell-off.log"
sleep 2.5
capture "$test_dir/off.png"
stop_shell

start_shell 1 "$test_dir/quickshell-on.log"
sleep 2.5
capture "$test_dir/on.png"
# A second capture a beat later: if either shadow is still animating, the two
# frames differ and the comparison would be meaningless.
sleep 1.0
capture "$test_dir/on2.png"
stop_shell

rg -N 'shadow-parity: dpr' "$test_dir/quickshell-on.log" || true

if rg -i 'failed to create.*context|failed to initialize|shader|referenceerror|typeerror' \
    "$test_dir/quickshell-off.log" "$test_dir/quickshell-on.log"; then
  printf 'shadow-parity: fixture reported a rendering error\n' >&2
  exit 1
fi

python3 - "$test_dir" <<'PY'
import math
import os
import sys
from PIL import Image

directory = sys.argv[1]
off = Image.open(os.path.join(directory, "off.png")).convert("RGB")
on = Image.open(os.path.join(directory, "on.png")).convert("RGB")
on2 = Image.open(os.path.join(directory, "on2.png")).convert("RGB")
if off.size != (1280, 720) or on.size != off.size or on2.size != off.size:
    raise SystemExit("shadow-parity: unexpected capture dimensions")

off_px, on_px, on2_px = off.load(), on.load(), on2.load()


def luma(px, x, y):
    r, g, b = px[x, y]
    return 0.299 * r + 0.587 * g + 0.114 * b


def darkening_row(y, x0, x1):
    """Mean darkening across a run of columns on one scanline."""
    n = x1 - x0
    return sum(luma(off_px, x, y) - luma(on_px, x, y) for x in range(x0, x1)) / n


def darkening_col(x, y0, y1):
    n = y1 - y0
    return sum(luma(off_px, x, y) - luma(on_px, x, y) for y in range(y0, y1)) / n


# Settled check: the two "on" captures must agree.
drift = max(abs(luma(on_px, x, y) - luma(on2_px, x, y))
            for y in range(230, 300) for x in range(280, 320))
drift = max(drift, max(abs(luma(on_px, x, y) - luma(on2_px, x, y))
                       for y in range(470, 540) for x in range(880, 920)))
if drift > 0.6:
    raise SystemExit(f"shadow-parity: shadows had not settled; frame-to-frame drift={drift:.2f}")

# --- geometry, mirroring the fixture -------------------------------------
POCKET_BOTTOM = 240          # field zero, y
POCKET_COLS = (280, 320)     # straight run, >=100px from the top join,
                             # >=120px from either bottom corner arc
CARD_BOTTOM = 480            # field zero, y (box 480.5 minus paintInset 0.5)
CARD_COLS = (880, 920)

POCKET_LEFT = 140            # field zero, x
POCKET_ROWS = (120, 160)
CARD_LEFT = 761              # field zero, x (box 760.5 plus paintInset 0.5)
CARD_ROWS = (360, 400)

DEPTH = 14.0
MAX_ALPHA = 0.3
K = 8.0


def falloff(t):
    t = min(max(t, 0.0), 1.0)
    edge = math.exp(-K)
    return max((math.exp(-K * t * t) - edge) / (1.0 - edge), 0.0)


def expected(d):
    # Pixel centre sits at d + 0.5 out from the field zero, so `outside` is 1.
    return 255.0 * MAX_ALPHA * falloff((d + 0.5) / DEPTH)


bottom_pocket = [darkening_row(POCKET_BOTTOM + d, *POCKET_COLS) for d in range(18)]
bottom_card = [darkening_row(CARD_BOTTOM + d, *CARD_COLS) for d in range(18)]
left_pocket = [darkening_col(POCKET_LEFT - 1 - d, *POCKET_ROWS) for d in range(18)]
left_card = [darkening_col(CARD_LEFT - 1 - d, *CARD_ROWS) for d in range(18)]

print("bottom edge (perpendicular walk, mean of 40 samples per row)")
print(f"{'d_px':>5} {'pocket':>9} {'card':>9} {'diff':>8} {'analytic':>9}")
for d in range(18):
    print(f"{d:>5} {bottom_pocket[d]:>9.3f} {bottom_card[d]:>9.3f} "
          f"{bottom_card[d] - bottom_pocket[d]:>8.3f} {expected(d):>9.3f}")
bottom_max = max(abs(a - b) for a, b in zip(bottom_pocket, bottom_card))
print(f"bottom max |pocket - card| = {bottom_max:.3f} luma levels "
      f"({bottom_max / 255.0:.5f} alpha)")

print()
print("left edge (perpendicular walk, mean of 40 samples per column)")
print(f"{'d_px':>5} {'pocket':>9} {'card':>9} {'diff':>8} {'analytic':>9}")
for d in range(18):
    print(f"{d:>5} {left_pocket[d]:>9.3f} {left_card[d]:>9.3f} "
          f"{left_card[d] - left_pocket[d]:>8.3f} {expected(d):>9.3f}")
left_max = max(abs(a - b) for a, b in zip(left_pocket, left_card))
print(f"left max |pocket - card| = {left_max:.3f} luma levels "
      f"({left_max / 255.0:.5f} alpha)")

print()
# Bottom-left corner, whole 2D window, both aligned on their own field-zero
# corner. The pocket's convex radius there is 20; the card's is
# `radius - paintInset` = 19.5, because SquircleSurface shrinks the arc it
# paints by the same inset. Any residue here is that half pixel, not the model.
corner_diffs = []
for j in range(-24, 19):
    for i in range(-18, 25):
        p = luma(off_px, POCKET_LEFT + i, POCKET_BOTTOM + j) \
            - luma(on_px, POCKET_LEFT + i, POCKET_BOTTOM + j)
        c = luma(off_px, CARD_LEFT + i, CARD_BOTTOM + j) \
            - luma(on_px, CARD_LEFT + i, CARD_BOTTOM + j)
        corner_diffs.append(abs(p - c))
corner_max = max(corner_diffs)
corner_mean = sum(corner_diffs) / len(corner_diffs)
print(f"bottom-left corner window 43x43: max |pocket - card| = {corner_max:.3f}, "
      f"mean = {corner_mean:.3f} luma levels")

pocket_err = max(abs(v - expected(d)) for d, v in enumerate(bottom_pocket))
card_err = max(abs(v - expected(d)) for d, v in enumerate(bottom_card))
print(f"max |measured - analytic|: pocket={pocket_err:.3f} card={card_err:.3f}")

overall = max(bottom_max, left_max)
print(f"shadow-parity: max-profile-difference={overall:.3f}")
if overall > 1.0:
    raise SystemExit("shadow-parity: the two shadows do not match")
PY

if [[ -n "${SHADOW_PARITY_ARTIFACT_DIR:-}" ]]; then
  install -d "$SHADOW_PARITY_ARTIFACT_DIR"
  install -m 0644 "$test_dir/off.png" "$test_dir/on.png" \
    "$SHADOW_PARITY_ARTIFACT_DIR/"
fi

printf 'shadow-parity: ok\n'
