#!/usr/bin/env bash
# Renders one design-lab page in an isolated headless compositor and writes a
# PNG. This is the only way agents may look at the lab — it never touches the
# live session (bwrap sandbox, wlroots headless backend, pixman software
# renderer, private runtime dir; see AGENTS.md "Visual testing").
#
#   render-headless.sh [-p page] [-o out.png] [-v variant] [-r repo-root]
#                      [-s settle] [-W width] [-H height] [-f fixture.qml] [-m]
#                      [-P wayland-proxy.py]
#
#   -p  page to render (default: list-item). Pages live in
#       tools/design-lab/pages/ and are registered in the `pages` map in
#       tools/design-lab/shell.qml.
#   -o  output PNG (default: tools/design-lab/out/<page>.png under the root)
#   -v  preset DESIGN_LAB_VARIANT so a page can pose itself for the capture
#   -r  repo root to render (default: this script's checkout; pass a worktree
#       to render a candidate design)
#   -s  seconds to wait before capture (default 2.0 — past the glitch beats)
#   -W  output width in px (default 1280)
#   -H  output height in px (default 720; raise it for a taller page)
#   -f  render a regression fixture with the shell modules and a private HOME;
#       require HEADLESS_TEST PASS and reject binding loops; retain its log
#   -m  add a second headless output above the first and capture both outputs
#   -P  interpose a test Wayland proxy for the fixture client only; screenshots
#       still come directly from the verified compositor (requires -f)
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
root_dir="$(cd "$script_dir/../.." && pwd)"
out=""
page="list-item"
variant=""
settle="2.0"
width="1280"
height="720"
fixture=""
output_count=1
proxy=""
while getopts "p:o:v:r:s:W:H:f:mP:" opt; do
  case "$opt" in
    p) page="$OPTARG" ;;
    o) out="$OPTARG" ;;
    v) variant="$OPTARG" ;;
    r) root_dir="$(cd "$OPTARG" && pwd)" ;;
    s) settle="$OPTARG" ;;
    W) width="$OPTARG" ;;
    H) height="$OPTARG" ;;
    f) fixture="$(realpath "$OPTARG")" ;;
    m) output_count=2 ;;
    P) proxy="$(realpath "$OPTARG")" ;;
    *) exit 2 ;;
  esac
done

lab_dir="$root_dir/tools/design-lab"
[[ -n "$fixture" || -f "$lab_dir/pages/$(printf '%s' "$page" | sed -E 's/(^|-)([a-z])/\U\2/g')Page.qml" ]] || {
  echo "design-lab: no such page: $page" >&2
  echo "available:" >&2
  ls "$lab_dir/pages" >&2
  exit 2
}
[[ -z "$fixture" || -f "$fixture" ]] || { echo "design-lab: missing fixture: $fixture" >&2; exit 2; }
[[ -z "$proxy" || ( -f "$proxy" && -n "$fixture" ) ]] || { echo "design-lab: -P needs a proxy script and -f fixture" >&2; exit 2; }
out="${out:-$lab_dir/out/$page.png}"
mkdir -p "$(dirname "$out")"
[[ "$width" =~ ^[0-9]+$ && "$height" =~ ^[0-9]+$ ]] || {
  echo "design-lab: -W/-H must be integers" >&2
  exit 2
}

test_dir="$(mktemp -d /tmp/quickshell-design-lab.XXXXXX)"
runtime_dir="$test_dir/runtime"
mkdir -m 700 "$runtime_dir" "$test_dir/config" "$test_dir/cache" \
  "$test_dir/data" "$test_dir/state"
config_path="$lab_dir"
test_home="$HOME"
if [[ -n "$fixture" ]]; then
  config_path="$test_dir/config-root"
  test_home="$test_dir/home"
  mkdir -m 700 "$config_path" "$test_home"
  ln -s "$fixture" "$config_path/shell.qml"
  for module in Commons Ui fx Chrome plugins services; do
    ln -s "$root_dir/$module" "$config_path/$module"
  done
fi

# Never edit the shared fixture conf: derive a sized copy in the temp dir.
sway_conf="$test_dir/sway.conf"
sed -E "s#^output HEADLESS-1 mode [0-9]+x[0-9]+@60Hz#output HEADLESS-1 mode ${width}x${height}@60Hz#" \
  "$root_dir/tests/fixtures/ui-headless-sway.conf" >"$sway_conf"
grep -q "^output HEADLESS-1 mode ${width}x${height}@60Hz" "$sway_conf" || {
  echo "design-lab: could not size the headless output" >&2
  exit 1
}
if ((output_count == 2)); then
  printf 'output HEADLESS-2 mode %sx%s@60Hz position 0 -%s scale 1\n' "$width" "$height" "$height" >>"$sway_conf"
fi

sway_wrapper_pid=""
sway_pid=""
qs_wrapper_pid=""
qs_pid=""
proxy_wrapper_pid=""
proxy_pid=""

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
  stop_process "$proxy_pid" || true
  stop_process "$proxy_wrapper_pid" || true
  stop_process "$sway_pid" || true
  stop_process "$sway_wrapper_pid" || true
  wait "$qs_wrapper_pid" 2>/dev/null || true
  wait "$proxy_wrapper_pid" 2>/dev/null || true
  wait "$sway_wrapper_pid" 2>/dev/null || true
  for pid in "$qs_pid" "$qs_wrapper_pid" "$sway_pid" "$sway_wrapper_pid" "$proxy_pid" "$proxy_wrapper_pid"; do
    [[ -z "$pid" || ! -e "/proc/$pid" ]] || {
      echo "design-lab: test process survived cleanup: $pid" >&2
      return 1
    }
  done
  rm -r -- "$test_dir"
  [[ ! -e "$test_dir" ]]
}
trap cleanup EXIT INT TERM

# The packaged binary carries cap_sys_nice, which prevents /proc inspection.
# A normal copy has no capability xattrs; headless pixman needs none.
install -m 700 /usr/bin/sway "$test_dir/sway"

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
  HOME="$test_home" \
  XDG_RUNTIME_DIR="$runtime_dir" \
  XDG_CONFIG_HOME="$test_dir/config" \
  LC_ALL=C \
  WLR_BACKENDS=headless \
  WLR_RENDERER=pixman \
  WLR_HEADLESS_OUTPUTS="$output_count" \
  WLR_LIBINPUT_NO_DEVICES=1 \
  WLR_NO_HARDWARE_CURSORS=1 \
  "$test_dir/sway" -d -c "$sway_conf" \
  >"$test_dir/sway.log" 2>&1 &
sway_wrapper_pid=$!

for _ in {1..200}; do
  wayland_socket="$(find "$runtime_dir" -maxdepth 1 -type s -name 'wayland-*' -print -quit)"
  [[ -n "$wayland_socket" ]] && break
  sleep 0.02
done
[[ -n "${wayland_socket:-}" ]] || {
  echo "design-lab: isolated compositor did not start" >&2
  sed -n '1,80p' "$test_dir/sway.log" >&2
  exit 1
}
wayland_display="${wayland_socket##*/}"
sway_pid="$(pgrep -P "$sway_wrapper_pid" -x sway || true)"

rg -q 'Loading user-specified backends due to WLR_BACKENDS: headless' "$test_dir/sway.log"
rg -q 'Creating pixman renderer' "$test_dir/sway.log"
sway_socket="$(find "$runtime_dir" -maxdepth 1 -type s -name 'sway-ipc.*' -print -quit)"
[[ -n "$sway_pid" && -n "$sway_socket" ]]
env -i PATH=/usr/bin:/bin XDG_RUNTIME_DIR="$runtime_dir" SWAYSOCK="$sway_socket" \
  swaymsg -r -t get_outputs | python3 -c \
  'import json,sys; outputs=json.load(sys.stdin); assert sorted(o["name"] for o in outputs if o["active"]) == [f"HEADLESS-{i+1}" for i in range(int(sys.argv[1]))]' "$output_count"
[[ -r "/proc/$sway_pid/environ" && -r "/proc/$sway_pid/fd" ]]
tr '\0' '\n' <"/proc/$sway_pid/environ" >"$test_dir/sway.environ"
if rg -q '^(DISPLAY|WAYLAND_DISPLAY|WAYLAND_SOCKET|HYPRLAND_INSTANCE_SIGNATURE|SWAYSOCK|DBUS_SESSION_BUS_ADDRESS|XDG_SESSION_ID|XDG_VTNR|XDG_SEAT)=' "$test_dir/sway.environ"; then
  echo "design-lab: compositor inherited a display or session" >&2
  exit 1
fi
for fd in /proc/"$sway_pid"/fd/*; do
  device_path="$(readlink "$fd" 2>/dev/null || true)"
  case "$device_path" in
    /dev/dri/*|/dev/input/*|/dev/uinput|/dev/tty*)
      echo "design-lab: physical device opened: $device_path" >&2
      exit 1 ;;
  esac
done

client_wayland_display="$wayland_display"
if [[ -n "$proxy" ]]; then
  client_wayland_display=wayland-test-proxy
  "${bwrap_common[@]}" env -i PATH=/usr/bin:/bin \
    python3 "$proxy" "$runtime_dir" "$wayland_display" "$client_wayland_display" \
    >"$test_dir/proxy.log" 2>&1 &
  proxy_wrapper_pid=$!
  for _ in {1..200}; do
    [[ -S "$runtime_dir/$client_wayland_display" ]] && break
    sleep 0.02
  done
  proxy_pid="$(pgrep -P "$proxy_wrapper_pid" -x python3 || true)"
  [[ -n "$proxy_pid" && -S "$runtime_dir/$client_wayland_display" ]] || {
    cat "$test_dir/proxy.log" >&2
    exit 1
  }
fi

"${bwrap_common[@]}" env -i \
  PATH=/usr/bin:/bin \
  HOME="$test_home" \
  XDG_RUNTIME_DIR="$runtime_dir" \
  XDG_CONFIG_HOME="$test_dir/config" \
  XDG_CACHE_HOME="$test_dir/cache" \
  XDG_DATA_HOME="$test_dir/data" \
  XDG_STATE_HOME="$test_dir/state" \
  WAYLAND_DISPLAY="$client_wayland_display" \
  SWAYSOCK="$sway_socket" \
  QT_QPA_PLATFORM=wayland \
  QSG_RHI_BACKEND=opengl \
  LIBGL_ALWAYS_SOFTWARE=1 \
  MESA_LOADER_DRIVER_OVERRIDE=llvmpipe \
  DESIGN_LAB_PAGE="$page" \
  DESIGN_LAB_VARIANT="$variant" \
  quickshell -p "$config_path" >"$test_dir/quickshell.log" 2>&1 &
qs_wrapper_pid=$!

for _ in {1..500}; do
  rg -q 'Configuration Loaded' "$test_dir/quickshell.log" 2>/dev/null && break
  [[ -e "/proc/$qs_wrapper_pid" ]] || break
  sleep 0.02
done
rg -q 'Configuration Loaded' "$test_dir/quickshell.log" || {
  echo "design-lab: page did not load: $page" >&2
  tail -n 80 "$test_dir/quickshell.log" >&2
  exit 1
}
qs_pid="$(pgrep -P "$qs_wrapper_pid" -x quickshell || pgrep -P "$qs_wrapper_pid" -x qs || true)"

sleep "$settle"
env -i PATH=/usr/bin:/bin XDG_RUNTIME_DIR="$runtime_dir" \
  WAYLAND_DISPLAY="$wayland_display" grim -o HEADLESS-1 "$out"
if ((output_count == 2)); then
  env -i PATH=/usr/bin:/bin XDG_RUNTIME_DIR="$runtime_dir" \
    WAYLAND_DISPLAY="$wayland_display" grim -o HEADLESS-2 "${out%.png}-second.png"
fi
if [[ -n "$fixture" ]]; then
  cp "$test_dir/quickshell.log" "${out%.png}.log"
  [[ -z "$proxy" ]] || cp "$test_dir/proxy.log" "${out%.png}-proxy.log"
  if rg -qi 'binding loop|HEADLESS_TEST FAIL' "$test_dir/quickshell.log"; then
    rg -i 'binding loop|HEADLESS_TEST FAIL' "$test_dir/quickshell.log" >&2
    exit 1
  fi
  rg 'HEADLESS_TEST PASS' "$test_dir/quickshell.log" || {
    echo "design-lab: fixture did not finish: $fixture" >&2
    tail -n 30 "$test_dir/quickshell.log" >&2
    exit 1
  }
fi

# Binding loops don't fail the load, they just wreck the layout — surface them
# loudly, but don't block a render on one that already lives in a production
# component the page merely instantiates.
if rg -iq 'binding loop' "$test_dir/quickshell.log"; then
  echo "design-lab: binding loops during render (layout may be wrong):" >&2
  rg -i 'binding loop' "$test_dir/quickshell.log" | sort -u | head -10 >&2
fi

if rg -iq 'referenceerror|typeerror|cannot assign|is not a type|unable to assign' "$test_dir/quickshell.log"; then
  echo "design-lab: QML errors during render:" >&2
  rg -i 'referenceerror|typeerror|cannot assign|is not a type|unable to assign' \
    "$test_dir/quickshell.log" | head -10 >&2
  exit 1
fi
echo "$out"
if rg -q '(NETWORK|BLUETOOTH|OSD)_LAB FAIL:' "$test_dir/quickshell.log"; then
  rg '(NETWORK|BLUETOOTH|OSD)_LAB FAIL:' "$test_dir/quickshell.log" >&2
  exit 1
fi
rg '(NETWORK|BLUETOOTH|OSD)_LAB PASS:' "$test_dir/quickshell.log" || true
if [[ "$page" == network && -n "$variant" ]]; then
  rg -Fq "NETWORK_LAB PASS: $variant" "$test_dir/quickshell.log" || {
    echo "design-lab: network scenario did not complete: $variant" >&2
    exit 1
  }
elif [[ "$page" == bluetooth && -n "$variant" ]]; then
  rg -Fq "BLUETOOTH_LAB PASS: $variant" "$test_dir/quickshell.log" || {
    echo "design-lab: bluetooth scenario did not complete: $variant" >&2
    exit 1
  }
elif [[ "$page" == osd && "$variant" == routing ]]; then
  rg -q 'OSD_LAB PASS:' "$test_dir/quickshell.log" || {
    echo "design-lab: OSD routing scenario did not complete" >&2
    exit 1
  }
fi
