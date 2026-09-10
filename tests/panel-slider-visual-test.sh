#!/usr/bin/env bash
set -euo pipefail

root_dir="$(cd "$(dirname "$0")/.." && pwd)"

! rg -Fq 'InteractiveContainer {' "$root_dir/Ui/PanelSlider.qml"
! rg -Fq 'property alias header:' "$root_dir/Ui/PanelSlider.qml"
! rg -Fq 'property alias footer:' "$root_dir/Ui/PanelSlider.qml"
! rg -Fq 'hasCursor:' "$root_dir/Ui/PanelSlider.qml"
rg -Fq 'InteractiveContainer {' "$root_dir/Ui/SliderRow.qml"
rg -Fq 'property Component slider:' "$root_dir/Ui/SliderRow.qml"
rg -Fq 'property Component content:' "$root_dir/Ui/SliderRow.qml"
rg -Fq 'property Component leadingContent:' "$root_dir/Ui/SliderRow.qml"
rg -Fq 'property Component trailingContent:' "$root_dir/Ui/SliderRow.qml"
rg -Fq 'leftPadding: Style.space(8)' "$root_dir/Ui/SliderRow.qml"
rg -Fq 'rightPadding: Style.space(8)' "$root_dir/Ui/SliderRow.qml"
rg -Fq 'Style.space(12) : Style.space(4)' "$root_dir/Ui/SliderRow.qml"
rg -Fq 'bottomPadding: hasVerticalContent && contentPosition === "below"' "$root_dir/Ui/SliderRow.qml"
test "$(rg -c 'PanelSlider[[:space:]]*\{' "$root_dir/plugins/panels/audio/Panel.qml")" -eq 3
test "$(rg -c 'SliderRow[[:space:]]*\{' "$root_dir/plugins/panels/audio/Panel.qml")" -eq 3
test "$(rg -c 'PanelSlider[[:space:]]*\{' "$root_dir/plugins/panels/monitor/Panel.qml")" -eq 2
test "$(rg -c 'SliderRow[[:space:]]*\{' "$root_dir/plugins/panels/monitor/Panel.qml")" -eq 2
test "$(rg -c 'PanelSlider[[:space:]]*\{' "$root_dir/plugins/dev-gallery/GalleryPanel.qml")" -eq 1
test "$(rg -c 'SliderRow[[:space:]]*\{' "$root_dir/plugins/dev-gallery/GalleryPanel.qml")" -eq 1
! rg -Fq 'InteractiveContainer {' "$root_dir/plugins/panels/audio/Panel.qml"
! rg -Fq 'InteractiveContainer {' "$root_dir/plugins/panels/monitor/Panel.qml"
! rg -Fq 'InteractiveContainer {' "$root_dir/plugins/dev-gallery/GalleryPanel.qml"
rg -Fq 'component StreamRow: SliderRow {' "$root_dir/plugins/panels/audio/Panel.qml"
rg -Fq 'component SinkRow: ListItem {' "$root_dir/plugins/panels/audio/Panel.qml"
rg -Fq 'component SourceRow: ListItem {' "$root_dir/plugins/panels/audio/Panel.qml"
rg -Fq 'component MonitorRow: ListItem {' "$root_dir/plugins/panels/monitor/Panel.qml"
! rg -Fq 'property string label:' "$root_dir/desktop/quick/QuickSlider.qml"
! rg -Fq 'property string label:' "$root_dir/desktop/popups/DisplaySlider.qml"
rg -Fq 'SliderRow {' "$root_dir/desktop/quick/QuickAudioBody.qml"
rg -Fq 'SliderRow {' "$root_dir/desktop/quick/QuickDisplayBody.qml"
! rg -Fq 'InteractiveContainer {' "$root_dir/desktop/quick/QuickAudioBody.qml"
! rg -Fq 'InteractiveContainer {' "$root_dir/desktop/quick/QuickDisplayBody.qml"
! rg -Fq 'anchors.leftMargin: 90' "$root_dir/desktop/quick/QuickAudioBody.qml"
! rg -Fq 'bottomPadding: 0' "$root_dir/plugins/panels/audio/Panel.qml"
! rg -Fq 'bottomPadding: 0' "$root_dir/plugins/panels/monitor/Panel.qml"
! rg -Fq 'bottomPadding: 0' "$root_dir/plugins/dev-gallery/GalleryPanel.qml"
! rg -Fq 'bottomPadding: 0' "$root_dir/desktop/quick/QuickAudioBody.qml"
! rg -Fq 'bottomPadding: 0' "$root_dir/desktop/quick/QuickDisplayBody.qml"
! rg -Fq 'topPadding: 0' "$root_dir/plugins/panels/audio/Panel.qml"
! rg -Fq 'bottomPadding: Style.spacing.controlGap' "$root_dir/plugins/panels/audio/Panel.qml"
! rg -Fq 'topPadding: Style.spacing.xl / 2' "$root_dir/plugins/panels/audio/Panel.qml"
! rg -Fq 'bottomPadding: Style.spacing.xl / 2' "$root_dir/plugins/panels/audio/Panel.qml"

test_dir="$(mktemp -d /tmp/quickshell-panel-slider-visual.XXXXXX)"
runtime_dir="$test_dir/runtime"
config_dir="$test_dir/config-root"
smoke_config_dir="$test_dir/smoke-config-root"
mkdir -m 700 "$runtime_dir" "$test_dir/config" "$test_dir/cache" \
  "$test_dir/data" "$test_dir/state"
mkdir "$config_dir"
mkdir "$smoke_config_dir"
ln -s "$root_dir/tests/panel-slider-visual/shell.qml" "$config_dir/shell.qml"
ln -s "$root_dir/Commons" "$config_dir/Commons"
ln -s "$root_dir/Ui" "$config_dir/Ui"
ln -s "$root_dir/fx" "$config_dir/fx"
ln -s "$root_dir/desktop" "$config_dir/desktop"
ln -s "$root_dir/tests/panel-slider-callsite-smoke/shell.qml" "$smoke_config_dir/shell.qml"
ln -s "$root_dir/Commons" "$smoke_config_dir/Commons"
ln -s "$root_dir/Ui" "$smoke_config_dir/Ui"
ln -s "$root_dir/fx" "$smoke_config_dir/fx"
ln -s "$root_dir/desktop" "$smoke_config_dir/desktop"
ln -s "$root_dir/plugins" "$smoke_config_dir/plugins"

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
  printf 'panel-slider-visual: isolated compositor did not start\n' >&2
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
  | python3 -c 'import json,sys; outputs=json.load(sys.stdin); assert [o["name"] for o in outputs if o["active"]] == ["HEADLESS-1"]'

for fd in /proc/"$sway_pid"/fd/*; do
  target="$(readlink "$fd" 2>/dev/null || true)"
  case "$target" in
    /dev/dri/*|/dev/input/*|/dev/uinput|/dev/tty*)
      printf 'panel-slider-visual: compositor opened physical device %s\n' "$target" >&2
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
  printf 'panel-slider-visual: Quickshell fixture did not load\n' >&2
  sed -n '1,220p' "$test_dir/quickshell.log" >&2
  exit 1
}

qs_pid="$(pgrep -P "$qs_wrapper_pid" -x quickshell || pgrep -P "$qs_wrapper_pid" -x qs || true)"
qs_pid="${qs_pid:-$qs_wrapper_pid}"

for _ in {1..100}; do
  rg -q 'PANELSLIDER_GEOMETRY' "$test_dir/quickshell.log" 2>/dev/null && break
  sleep 0.02
done
if ! rg -q 'PANELSLIDER_GEOMETRY plainSlider=22 plainRow=30 plainX=8 plainY=4 plainBottom=4 inputSlider=22 inputRow=48 inputX=8 inputY=4 footerBottom=12 streamSlider=22 streamRow=54 headerX=8 headerY=12 streamBottom=4 footerX=8 footerRight=8 iconX=8 percentRight=8' "$test_dir/quickshell.log"; then
  printf 'panel-slider-visual: incorrect InteractiveContainer slider padding\n' >&2
  rg 'PANELSLIDER_GEOMETRY' "$test_dir/quickshell.log" >&2 || true
  exit 1
fi

for _ in {1..100}; do
  if rg -q 'PANELSLIDER_MOVED value=0.750' "$test_dir/quickshell.log" 2>/dev/null \
      && rg -q 'PANELSLIDER_MUTE muted=true' "$test_dir/quickshell.log" 2>/dev/null; then
    break
  fi
  sleep 0.02
done
rg -q 'PANELSLIDER_MOVED value=0.750' "$test_dir/quickshell.log"
rg -q 'PANELSLIDER_MUTE muted=true' "$test_dir/quickshell.log"

capture_path="$test_dir/panel-slider-visual.png"
env -i PATH=/usr/bin:/bin XDG_RUNTIME_DIR="$runtime_dir" \
  WAYLAND_DISPLAY="$wayland_display" grim -o HEADLESS-1 "$capture_path"

if rg -i 'failed to create.*context|failed to initialize|shader|referenceerror|typeerror|cannot assign|is not a type|binding loop' \
    "$test_dir/quickshell.log"; then
  printf 'panel-slider-visual: fixture reported a rendering error\n' >&2
  exit 1
fi

python3 - "$capture_path" <<'PY'
import sys
from PIL import Image

image = Image.open(sys.argv[1]).convert("RGB")
if image.size != (1280, 720):
    raise SystemExit("panel-slider-visual: unexpected capture dimensions")

# Each track must paint away from the backdrop, including the footer and
# stream variants. These samples sit on the unfilled right half of each track.
backdrop = image.getpixel((100, 100))
for label, point in {
    "plain": (880, 125),
    "input": (880, 245),
    "stream": (880, 389),
}.items():
    if image.getpixel(point) == backdrop:
        raise SystemExit(f"panel-slider-visual: {label} track did not render")
PY

stop_process "$qs_pid"
qs_pid=""
stop_process "$qs_wrapper_pid"
qs_wrapper_pid=""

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
  quickshell -p "$smoke_config_dir" >"$test_dir/callsite-smoke.log" 2>&1 &
qs_wrapper_pid=$!

for _ in {1..150}; do
  rg -q 'PANELSLIDER_CALLSITES_LOADED' "$test_dir/callsite-smoke.log" 2>/dev/null && break
  [[ -e "/proc/$qs_wrapper_pid" ]] || break
  sleep 0.02
done
if ! rg -q 'PANELSLIDER_CALLSITES_LOADED' "$test_dir/callsite-smoke.log"; then
  printf 'panel-slider-visual: production call-site smoke config did not load\n' >&2
  sed -n '1,240p' "$test_dir/callsite-smoke.log" >&2
  exit 1
fi

qs_pid="$(pgrep -P "$qs_wrapper_pid" -x quickshell || pgrep -P "$qs_wrapper_pid" -x qs || true)"
qs_pid="${qs_pid:-$qs_wrapper_pid}"

if rg -i 'referenceerror|typeerror|cannot assign|is not a type|binding loop' "$test_dir/callsite-smoke.log"; then
  printf 'panel-slider-visual: production call-site smoke config reported an error\n' >&2
  exit 1
fi

if [[ -n "${PANEL_SLIDER_TEST_ARTIFACT_DIR:-}" ]]; then
  mkdir -p "$PANEL_SLIDER_TEST_ARTIFACT_DIR"
  cp "$capture_path" "$PANEL_SLIDER_TEST_ARTIFACT_DIR/panel-slider-visual.png"
  cp "$test_dir/quickshell.log" "$PANEL_SLIDER_TEST_ARTIFACT_DIR/quickshell.log"
  cp "$test_dir/callsite-smoke.log" "$PANEL_SLIDER_TEST_ARTIFACT_DIR/callsite-smoke.log"
fi

printf 'PASS slider callers use 8px horizontal padding and edge-aware 4px slider / 12px content padding\n'
