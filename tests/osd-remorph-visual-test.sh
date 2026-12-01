#!/usr/bin/env bash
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
test_dir="$(mktemp -d /tmp/quickshell-osd-remorph-visual.XXXXXX)"
runtime_dir="$test_dir/runtime"
config_dir="$test_dir/config-root"
mkdir -m 700 "$runtime_dir" "$test_dir/config" "$test_dir/cache" \
  "$test_dir/data" "$test_dir/state"
mkdir "$config_dir"
ln -s "$root_dir/tests/osd-remorph-visual/shell.qml" "$config_dir/shell.qml"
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
  printf 'osd-remorph-visual: isolated compositor did not start\n' >&2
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
      printf 'osd-remorph-visual: compositor opened physical device %s\n' "$target" >&2
      exit 1
      ;;
  esac
done

start_shell() {
  local open_osd="$1"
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
    OSD_REMORPH_VISUAL_OPEN="$open_osd" \
    OSD_NOTICE_VISUAL_OPEN="${3:-0}" \
    quickshell -p "$config_dir" >"$log_path" 2>&1 &
  qs_wrapper_pid=$!

  for _ in {1..150}; do
    rg -q 'Configuration Loaded' "$log_path" 2>/dev/null && break
    [[ -e "/proc/$qs_wrapper_pid" ]] || break
    sleep 0.02
  done
  rg -q 'Configuration Loaded' "$log_path" || {
    printf 'osd-remorph-visual: Quickshell fixture did not load\n' >&2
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

start_shell 0 "$test_dir/quickshell-baseline.log"
sleep 0.35
capture "$test_dir/baseline.png"
stop_shell

start_shell 1 "$test_dir/quickshell-osd.log"
for frame in {00..09}; do
  capture "$test_dir/frame-$frame.png"
  sleep 0.03
done
sleep 0.12
capture "$test_dir/settled.png"

# Both channels at once: the system chip stays in the corner while the notice
# card sits at bottom centre.
start_shell 1 "$test_dir/quickshell-both.log" 1
sleep 1.2
capture "$test_dir/both.png"
stop_shell

if rg -i 'failed to create.*context|failed to initialize|referenceerror|typeerror' \
    "$test_dir/quickshell-baseline.log" "$test_dir/quickshell-osd.log" \
    "$test_dir/quickshell-both.log"; then
  printf 'osd-remorph-visual: fixture reported a rendering error\n' >&2
  exit 1
fi

python3 - "$test_dir" <<'PY'
import glob
import os
import sys
from PIL import Image, ImageChops

directory = sys.argv[1]
baseline = Image.open(os.path.join(directory, "baseline.png")).convert("RGB")
frames = [Image.open(path).convert("RGB") for path in sorted(glob.glob(os.path.join(directory, "frame-*.png")))]
settled = Image.open(os.path.join(directory, "settled.png")).convert("RGB")
if len(frames) != 10:
    raise SystemExit(f"osd-remorph-visual: expected 10 animation frames, found {len(frames)}")
if baseline.size != (1280, 720) or settled.size != baseline.size or any(frame.size != baseline.size for frame in frames):
    raise SystemExit("osd-remorph-visual: unexpected capture dimensions")

def changed_pixels(left, right, box, threshold=6):
    diff = ImageChops.difference(left.crop(box), right.crop(box))
    return sum(max(pixel) >= threshold for pixel in diff.get_flattened_data())

centre = (8, 48, 1000, 560)
bottom_right = (900, 590, 1280, 720)
centre_counts = [changed_pixels(baseline, frame, centre) for frame in frames]
if max(centre_counts, default=0) > 150:
    raise SystemExit(f"osd-remorph-visual: OSD morph escaped bottom-right; centre changes={centre_counts}")

settled_pixels = changed_pixels(baseline, settled, bottom_right)
if settled_pixels < 500:
    raise SystemExit(f"osd-remorph-visual: settled OSD is missing; changed pixels={settled_pixels}")

both = Image.open(os.path.join(directory, "both.png")).convert("RGB")
if both.size != baseline.size:
    raise SystemExit("osd-remorph-visual: unexpected capture dimensions")

# The notice card is centred horizontally and sits above the bottom frame
# rail; the system chip keeps the bottom-right corner.
notice_box = (440, 600, 840, 720)
left_gutter = (0, 600, 380, 720)
notice_pixels = changed_pixels(baseline, both, notice_box)
corner_pixels = changed_pixels(baseline, both, bottom_right)
gutter_pixels = changed_pixels(baseline, both, left_gutter)
# Card pixels alone would pass on an empty card, so require the ink too: the
# notice must have finished its open timeline and painted its icon and label.
notice_ink = sum(
    1 for pixel in both.crop(notice_box).get_flattened_data() if max(pixel) >= 100
)
if notice_pixels < 500:
    raise SystemExit(f"osd-remorph-visual: bottom-centre notice is missing; changed pixels={notice_pixels}")
if notice_ink < 150:
    raise SystemExit(f"osd-remorph-visual: bottom-centre notice painted no content; ink pixels={notice_ink}")
if corner_pixels < 500:
    raise SystemExit(f"osd-remorph-visual: a notice cancelled the corner chip; changed pixels={corner_pixels}")
if gutter_pixels > 150:
    raise SystemExit(f"osd-remorph-visual: notice is not centred; left-gutter changes={gutter_pixels}")

print(f"osd-remorph-visual: max-centre-changes={max(centre_counts, default=0)} settled-bottom-right={settled_pixels}")
print(f"osd-remorph-visual: notice={notice_pixels} notice-ink={notice_ink} corner-with-notice={corner_pixels} left-gutter={gutter_pixels}")
PY

if [[ -n "${OSD_REMORPH_TEST_ARTIFACT_DIR:-}" ]]; then
  install -d "$OSD_REMORPH_TEST_ARTIFACT_DIR"
  install -m 0644 "$test_dir/frame-00.png" "$test_dir/frame-05.png" \
    "$test_dir/settled.png" "$test_dir/both.png" "$OSD_REMORPH_TEST_ARTIFACT_DIR/"
fi

printf 'osd-remorph-visual: ok\n'
