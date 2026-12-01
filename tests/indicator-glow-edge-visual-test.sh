#!/usr/bin/env bash
# Proves that edge-attached bar windows reserve transparent room for an
# IndicatorLine halo beyond the visual bar edge. This catches native-surface
# clipping, which an unclipped QML Item alone cannot prevent.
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
test_dir="$(mktemp -d /tmp/quickshell-indicator-glow-edge.XXXXXX)"
runtime_dir="$test_dir/runtime"
config_dir="$test_dir/config-root"
mkdir -m 700 "$runtime_dir" "$test_dir/config" "$test_dir/cache" \
  "$test_dir/data" "$test_dir/state"
mkdir "$config_dir"
ln -s "$root_dir/tests/indicator-glow-edge-visual/shell.qml" "$config_dir/shell.qml"
ln -s "$root_dir/Commons" "$config_dir/Commons"
ln -s "$root_dir/shell.toml" "$config_dir/shell.toml"
ln -s "$root_dir/Ui" "$config_dir/Ui"
ln -s "$root_dir/fx" "$config_dir/fx"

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
  printf 'indicator-glow-edge: isolated compositor did not start\n' >&2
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
      printf 'indicator-glow-edge: compositor opened physical device %s\n' "$target" >&2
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
  printf 'indicator-glow-edge: fixture did not load\n' >&2
  sed -n '1,220p' "$test_dir/quickshell.log" >&2
  exit 1
}

qs_pid="$(descendant_named "$qs_wrapper_pid" quickshell || descendant_named "$qs_wrapper_pid" qs || true)"
qs_pid="${qs_pid:-$qs_wrapper_pid}"

sleep 0.8
env -i PATH=/usr/bin:/bin XDG_RUNTIME_DIR="$runtime_dir" \
  WAYLAND_DISPLAY="$wayland_display" grim -o HEADLESS-1 "$test_dir/edge.png"

if rg -i 'failed to create.*context|failed to initialize|shader|referenceerror|typeerror|cannot assign|is not a type' \
    "$test_dir/quickshell.log"; then
  printf 'indicator-glow-edge: fixture reported a rendering error\n' >&2
  exit 1
fi

if [[ -n "${INDICATOR_GLOW_EDGE_ARTIFACT_DIR:-}" ]]; then
  install -d "$INDICATOR_GLOW_EDGE_ARTIFACT_DIR"
  install -m 0644 "$test_dir/edge.png" "$INDICATOR_GLOW_EDGE_ARTIFACT_DIR/"
fi

python3 - "$test_dir/edge.png" <<'PY'
import sys
from PIL import Image

image = Image.open(sys.argv[1]).convert("RGB")
if image.size != (1280, 720):
    raise SystemExit("indicator-glow-edge: unexpected capture dimensions")

def red_dominance(x, y):
    r, g, b = image.getpixel((x, y))
    return r - max(g, b)

# Top bar is 26px high and left bar is 28px wide. Sample the first three
# pixels strictly beyond each visual edge; without a native gutter every one
# is bare backdrop, while the deliberately subtle halo is strongest nearest
# the stroke and quantises toward the backdrop farther out.
top_edge_halo = max(red_dominance(550, y) for y in range(26, 29))
left_edge_halo = max(red_dominance(x, 470) for x in range(28, 31))
bottom_edge_halo = max(red_dominance(750, y) for y in range(691, 694))
right_edge_halo = max(red_dominance(x, 610) for x in range(1249, 1252))
parked_edge_leak = max(red_dominance(950, y) for y in range(0, 12))
failures = []
if top_edge_halo < 8:
    failures.append(f"top-edge dominance={top_edge_halo}")
if left_edge_halo < 8:
    failures.append(f"left-edge dominance={left_edge_halo}")
if bottom_edge_halo < 8:
    failures.append(f"bottom-edge dominance={bottom_edge_halo}")
if right_edge_halo < 8:
    failures.append(f"right-edge dominance={right_edge_halo}")
if parked_edge_leak > 2:
    failures.append(f"parked-edge leak={parked_edge_leak}")
if failures:
    raise SystemExit(
        "indicator-glow-edge: indicator glow clipped; " + ", ".join(failures))

print("indicator-glow-edge: "
      f"top-edge-glow={top_edge_halo} left-edge-glow={left_edge_halo} "
      f"bottom-edge-glow={bottom_edge_halo} right-edge-glow={right_edge_halo} "
      f"parked-edge-leak={parked_edge_leak}")
PY
