#!/usr/bin/env bash
set -euo pipefail

root_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d)"
runtime_dir="$test_dir/runtime"
mkdir -m 700 "$runtime_dir" "$test_dir/config" "$test_dir/cache" "$test_dir/data" "$test_dir/state"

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
  rm -rf -- "$test_dir"
}
trap cleanup EXIT INT TERM

qml_value() {
  local name="$1"
  awk -v property_name="$name:" \
    '$1 == "property" && $2 == "real" && $3 == property_name { gsub(/;/, "", $4); print $4; exit }' \
    "$root_dir/Ui/FluidSurface.qml"
}

equalize="$(qml_value uEqualize)"
scale="$(qml_value uScale)"
warp_scale="$(qml_value uWarpScale)"
warp_fold="$(qml_value uWarpFold)"
warp_amount="$(qml_value uWarpAmount)"
bands="$(qml_value uBands)"
equalize="${equalize:-0}"

for value in "$scale" "$warp_scale" "$warp_fold" "$warp_amount" "$bands"; do
  [[ "$value" =~ ^[0-9]+([.][0-9]+)?$ ]] || {
    printf 'fluid-distribution: could not read production shader defaults\n' >&2
    exit 1
  }
done

bwrap_common=(
  bwrap
  --unshare-user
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
  WLR_HEADLESS_OUTPUTS=2 \
  WLR_LIBINPUT_NO_DEVICES=1 \
  WLR_NO_HARDWARE_CURSORS=1 \
  sway -d -c "$root_dir/tests/fixtures/fluid-headless-sway.conf" \
  >"$test_dir/sway.log" 2>&1 &
sway_wrapper_pid=$!

for _ in {1..100}; do
  sway_socket="$(find "$runtime_dir" -maxdepth 1 -type s -name 'sway-ipc.*.sock' -print -quit)"
  wayland_socket="$(find "$runtime_dir" -maxdepth 1 -type s -name 'wayland-*' -print -quit)"
  [[ -n "$sway_socket" && -n "$wayland_socket" ]] && break
  sleep 0.02
done
[[ -n "${sway_socket:-}" && -n "${wayland_socket:-}" ]] || {
  printf 'fluid-distribution: isolated compositor did not start\n' >&2
  sed -n '1,160p' "$test_dir/sway.log" >&2
  exit 1
}

sway_pid="$(pgrep -P "$sway_wrapper_pid" -x sway || true)"
sway_pid="${sway_pid:-$sway_wrapper_pid}"
wayland_display="${wayland_socket##*/}"

rg -q 'Loading user-specified backends due to WLR_BACKENDS: headless' "$test_dir/sway.log"
rg -q 'Creating pixman renderer' "$test_dir/sway.log"
rg -q 'Created shm allocator' "$test_dir/sway.log"
SWAYSOCK="$sway_socket" swaymsg -r -t get_outputs \
  | python3 -c 'import json,sys; outputs=json.load(sys.stdin); assert {o["name"] for o in outputs if o["active"]} == {"HEADLESS-1", "HEADLESS-2"}'

run_capture() {
  local stage="$1" phase="$2" output="$3" tag="$4"
  local qs_log="$test_dir/qs-$tag.log"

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
    FLUID_TEST_STAGE="$stage" \
    FLUID_TEST_PHASE="$phase" \
    FLUID_TEST_EQUALIZE="$equalize" \
    FLUID_TEST_SCALE="$scale" \
    FLUID_TEST_WARP_SCALE="$warp_scale" \
    FLUID_TEST_WARP_FOLD="$warp_fold" \
    FLUID_TEST_WARP_AMOUNT="$warp_amount" \
    FLUID_TEST_BANDS="$bands" \
    FLUID_TEST_SHADER_URL="file://$root_dir/Ui/shaders/fluidDebug.frag.qsb" \
    quickshell -p "$root_dir/tests/fluid-distribution" \
    >"$qs_log" 2>&1 &
  qs_wrapper_pid=$!

  for _ in {1..150}; do
    rg -q 'Configuration Loaded' "$qs_log" 2>/dev/null && break
    [[ -e "/proc/$qs_wrapper_pid" ]] || break
    sleep 0.02
  done
  rg -q 'Configuration Loaded' "$qs_log" || {
    printf 'fluid-distribution: Quickshell render harness did not load\n' >&2
    sed -n '1,200p' "$qs_log" >&2
    exit 1
  }

  qs_pid="$(pgrep -P "$qs_wrapper_pid" -x quickshell || pgrep -P "$qs_wrapper_pid" -x qs || true)"
  qs_pid="${qs_pid:-$qs_wrapper_pid}"
  sleep 0.15
  env -i PATH=/usr/bin:/bin XDG_RUNTIME_DIR="$runtime_dir" WAYLAND_DISPLAY="$wayland_display" \
    grim -o HEADLESS-1 "$output"

  stop_process "$qs_pid"
  [[ "$qs_wrapper_pid" == "$qs_pid" ]] || stop_process "$qs_wrapper_pid"
  qs_pid=""
  qs_wrapper_pid=""

  if rg -i 'failed to create.*(shader|context)|shader.*error|failed to initialize' "$qs_log"; then
    printf 'fluid-distribution: shader harness reported a rendering error\n' >&2
    exit 1
  fi
}

capture_preview() {
  local config_path="$1" output="$2" tag="$3"
  local sway_output="${4:-HEADLESS-1}"
  local solid_mode="${5:-0}"
  local qs_log="$test_dir/$tag.log"

  "${bwrap_common[@]}" env -i \
    PATH=/usr/bin:/bin \
    HOME=/home/stepan \
    XDG_RUNTIME_DIR="$runtime_dir" \
    XDG_CONFIG_HOME="$test_dir/config" \
    XDG_CACHE_HOME="$test_dir/cache" \
    XDG_DATA_HOME="$test_dir/data" \
    XDG_STATE_HOME=/home/stepan/.local/state \
    WAYLAND_DISPLAY="$wayland_display" \
    QT_QPA_PLATFORM=wayland \
    QSG_RHI_BACKEND=opengl \
    LIBGL_ALWAYS_SOFTWARE=1 \
    MESA_LOADER_DRIVER_OVERRIDE=llvmpipe \
    FLUID_TEST_SOLID="$solid_mode" \
    quickshell -p "$config_path" \
    >"$qs_log" 2>&1 &
  qs_wrapper_pid=$!

  for _ in {1..150}; do
    rg -q 'Configuration Loaded' "$qs_log" 2>/dev/null && break
    [[ -e "/proc/$qs_wrapper_pid" ]] || break
    sleep 0.02
  done
  rg -q 'Configuration Loaded' "$qs_log" || {
    printf 'fluid-distribution: %s preview did not load\n' "$tag" >&2
    sed -n '1,200p' "$qs_log" >&2
    exit 1
  }

  qs_pid="$(pgrep -P "$qs_wrapper_pid" -x quickshell || pgrep -P "$qs_wrapper_pid" -x qs || true)"
  qs_pid="${qs_pid:-$qs_wrapper_pid}"
  sleep 0.6
  env -i PATH=/usr/bin:/bin XDG_RUNTIME_DIR="$runtime_dir" WAYLAND_DISPLAY="$wayland_display" \
    grim -o "$sway_output" "$output"

  stop_process "$qs_pid"
  [[ "$qs_wrapper_pid" == "$qs_pid" ]] || stop_process "$qs_wrapper_pid"
  qs_pid=""
  qs_wrapper_pid=""

  if rg -i 'failed to create.*(shader|context)|shader.*error|failed to initialize' "$qs_log"; then
    printf 'fluid-distribution: %s preview reported a rendering error\n' "$tag" >&2
    exit 1
  fi
}

if [[ "${FLUID_TEST_LAYERING_ONLY:-0}" != 1 ]]; then
  run_capture 5 0.00 "$test_dir/stage5.png" stage5
  run_capture 7 0.00 "$test_dir/stage7-0.png" stage7-0
  run_capture 7 0.25 "$test_dir/stage7-1.png" stage7-1
  run_capture 7 0.50 "$test_dir/stage7-2.png" stage7-2

  python3 "$root_dir/tests/fluid-distribution-analyze.py" \
    "$test_dir/stage5.png" \
    "$test_dir/stage7-0.png" \
    "$test_dir/stage7-1.png" \
    "$test_dir/stage7-2.png"
fi

layering_config_dir="$test_dir/fluid-layering"
mkdir "$layering_config_dir"
ln -s "$root_dir/tests/fluid-layering/shell.qml" "$layering_config_dir/shell.qml"
ln -s "$root_dir/Commons" "$layering_config_dir/Commons"
ln -s "$root_dir/Ui" "$layering_config_dir/Ui"
ln -s "$root_dir/fx" "$layering_config_dir/fx"
capture_preview "$layering_config_dir" "$test_dir/fluid-layering.png" fluid-layering
capture_preview "$layering_config_dir" "$test_dir/fluid-layering-hover.png" \
  fluid-layering-hover HEADLESS-2
capture_preview "$layering_config_dir" "$test_dir/fluid-layering-solid.png" \
  fluid-layering-solid HEADLESS-1 1
capture_preview "$layering_config_dir" "$test_dir/fluid-layering-solid-hover.png" \
  fluid-layering-solid-hover HEADLESS-2 1
python3 "$root_dir/tests/fluid-layering-analyze.py" \
  "$test_dir/fluid-layering.png" "$test_dir/fluid-layering-hover.png" \
  "$test_dir/fluid-layering-solid.png" \
  "$test_dir/fluid-layering-solid-hover.png"

if [[ -n "${FLUID_TEST_ARTIFACT_DIR:-}" ]]; then
  install -d "$FLUID_TEST_ARTIFACT_DIR"
  install -m 0644 "$test_dir/fluid-layering.png" \
    "$FLUID_TEST_ARTIFACT_DIR/fluid-layering.png"
  install -m 0644 "$test_dir/fluid-layering-hover.png" \
    "$FLUID_TEST_ARTIFACT_DIR/fluid-layering-hover.png"
  install -m 0644 "$test_dir/fluid-layering-solid.png" \
    "$FLUID_TEST_ARTIFACT_DIR/fluid-layering-solid.png"
  install -m 0644 "$test_dir/fluid-layering-solid-hover.png" \
    "$FLUID_TEST_ARTIFACT_DIR/fluid-layering-solid-hover.png"
  capture_preview "$root_dir/fluid-preview" \
    "$FLUID_TEST_ARTIFACT_DIR/fluid-preview.png" fluid
fi

printf 'fluid-distribution: ok\n'
