#!/usr/bin/env bash
# Free-standing placement guard for the two panel hosts that now cast their own
# shadow. Ui/PanelCard.qml grew its xdg-popup surface by Style.shadow.spill on
# every side and inset the card into the middle of it; Ui/KeyboardPanel.qml
# switched its layer-shell card's shadow on. Source review cannot tell whether
# the card still lands where the anchor asked, so this renders each host in an
# isolated headless compositor and reads the card rectangle, the shadow around
# it, and the QML log off the real capture.
#
# Cases: keyboardpanel, panelcard, and panelcard-edge — the last with the anchor
# pushed against the right screen edge, where the grown surface must be clamped
# by `spill` or the compositor slides the whole thing and the card misses.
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
test_dir="$(mktemp -d /tmp/quickshell-panel-shadow-placement.XXXXXX)"
runtime_dir="$test_dir/runtime"
config_dir="$test_dir/config-root"
mkdir -m 700 "$runtime_dir" "$test_dir/config" "$test_dir/cache" \
  "$test_dir/data" "$test_dir/state"
mkdir "$config_dir"
ln -s "$root_dir/tests/panel-shadow-placement/shell.qml" "$config_dir/shell.qml"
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
  printf 'panel-shadow-placement: isolated compositor did not start\n' >&2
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
      printf 'panel-shadow-placement: compositor opened physical device %s\n' "$target" >&2
      exit 1
      ;;
  esac
done

start_shell() {
  local host="$1"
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
    PANEL_SHADOW_HOST="$host" \
    quickshell -p "$config_dir" >"$log_path" 2>&1 &
  qs_wrapper_pid=$!

  for _ in {1..200}; do
    rg -q 'Configuration Loaded' "$log_path" 2>/dev/null && break
    [[ -e "/proc/$qs_wrapper_pid" ]] || break
    sleep 0.02
  done
  rg -q 'Configuration Loaded' "$log_path" || {
    printf 'panel-shadow-placement: Quickshell fixture did not load (%s)\n' "$host" >&2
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

run_case() {
  local host="$1"
  start_shell "$host" "$test_dir/quickshell-$host.log"
  # The fixture opens at 60ms and reports at 900ms; wait past both so the
  # capture is a settled frame and the report line is on disk.
  for _ in {1..150}; do
    rg -q 'PANELSHADOW host=' "$test_dir/quickshell-$host.log" 2>/dev/null && break
    sleep 0.02
  done
  capture "$test_dir/$host.png"
  stop_shell
  rg -q 'PANELSHADOW host=' "$test_dir/quickshell-$host.log" || {
    printf 'panel-shadow-placement: fixture never reported its geometry (%s)\n' "$host" >&2
    sed -n '1,220p' "$test_dir/quickshell-$host.log" >&2
    exit 1
  }
}

run_case none
run_case keyboardpanel
run_case panelcard
run_case panelcard-edge

# A binding error in either host is the failure this test exists to catch, so
# it is fatal and reported verbatim rather than folded into the pixel checks.
if rg -n 'ReferenceError|TypeError|Unable to assign|Cannot assign|is not a function|Failed to compile|shader.*(fail|error)|failed to create.*context|failed to initialize' \
    "$test_dir"/quickshell-*.log; then
  printf 'panel-shadow-placement: fixture reported a QML/shader error (above, verbatim)\n' >&2
  exit 1
fi

rg -N -o 'PANELSHADOW host=.*' "$test_dir"/quickshell-*.log | sed 's/^/panel-shadow-placement: /'

python3 - "$test_dir" <<'PY'
import os
import sys

from PIL import Image

directory = sys.argv[1]
SPILL = 16
SCREEN = (1280, 720)
# Mirrors tests/panel-shadow-placement/shell.qml.
BAR_H = 40
CARD_W = 400
CARD_H = 240
GAP = 12
MARGIN = 12
ANCHOR_SIZE = 32
ANCHOR_TOP = 4

# Independently derived expectations — deliberately recomputed here from the
# hosts' documented placement rules rather than read out of the QML log, so the
# log and the capture are two separate witnesses.
#
# KeyboardPanel, free-standing top bar:
#   x = anchor.x + anchorW/2 - cardW/2, y = barH + gap, clamped to `margin`.
# PanelCard, free-standing top bar:
#   point = anchor.x + anchorW/2 - cardW/2, anchor.y + anchorH + margin,
#   clamped to edge = max(margin, spill) = spill, then the surface is placed at
#   point - spill and the card inset back by spill, so the card lands on `point`.
def clamp(value, low, high):
    return max(low, min(value, high))

def keyboard_expect(anchor_x):
    x = clamp(anchor_x + ANCHOR_SIZE / 2 - CARD_W / 2, MARGIN, SCREEN[0] - CARD_W - MARGIN)
    y = clamp(BAR_H + GAP, MARGIN, SCREEN[1] - CARD_H - MARGIN)
    return (round(x), round(y))

def panel_expect(anchor_x):
    edge = max(MARGIN, SPILL)
    x = clamp(anchor_x + ANCHOR_SIZE / 2 - CARD_W / 2, edge, SCREEN[0] - CARD_W - edge)
    y = ANCHOR_TOP + ANCHOR_SIZE + MARGIN
    return (round(x), round(y))

CASES = {
    "keyboardpanel": keyboard_expect(600),
    "panelcard": panel_expect(600),
    "panelcard-edge": panel_expect(1230),
}

loaded = {}

def capture(name):
    if name not in loaded:
        image = Image.open(os.path.join(directory, name + ".png")).convert("RGB")
        if image.size != SCREEN:
            raise SystemExit(f"panel-shadow-placement: unexpected capture size {image.size} for {name}")
        grey = image.convert("L")
        # Both accessors are kept alive by the tuple stored here.
        loaded[name] = (image, grey, image.load(), grey.load())
    return loaded[name][2], loaded[name][3]

baseline_rgb, baseline_luma = capture("none")

BACKDROP = (224, 160, 64)  # tests/panel-shadow-placement/shell.qml
for probe in ((40, 400), (1240, 400), (640, 700), (640, 20)):
    if baseline_rgb[probe] != BACKDROP:
        raise SystemExit(f"panel-shadow-placement: baseline pixel {probe} is {baseline_rgb[probe]}, expected the flat backdrop {BACKDROP}")

# fx/shaders/cardShadow.frag emits premultiplied black, so a shadowed backdrop
# pixel is exactly the baseline pixel scaled toward zero: its channel ratios stay
# equal, and none of them drops below 1 - Style.shadow.alpha. Anything that
# breaks that model is the card. Classifying by ratio rather than by brightness
# matters because the themed card fill is a near-neutral dark that a brightness
# threshold cannot separate from a partially covered edge pixel.
SHADOW_FLOOR = 0.66  # 1 - Style.shadow.alpha, minus quantisation slack
def is_card(pixels, x, y):
    base = baseline_rgb[x, y]
    if min(base) < 32:
        return True
    ratios = [value / reference for value, reference in zip(pixels[x, y], base)]
    return not (min(ratios) >= SHADOW_FLOOR and max(ratios) <= 1.04
                and max(ratios) - min(ratios) <= 0.05)

def longest_run(flags):
    best = best_start = run_start = None
    length = 0
    for index, flag in enumerate(flags + [False]):
        if flag:
            if length == 0:
                run_start = index
            length += 1
        elif length:
            if best is None or length > best:
                best, best_start = length, run_start
            length = 0
    return None if best is None else (best_start, best_start + best - 1)

def report_line(host):
    with open(os.path.join(directory, f"quickshell-{host}.log"), encoding="utf-8", errors="replace") as handle:
        for line in handle:
            index = line.find("PANELSHADOW host=")
            if index >= 0:
                body = line[index + len("PANELSHADOW "):].strip()
                return dict(part.split("=", 1) for part in body.split(" ") if "=" in part)
    raise SystemExit(f"panel-shadow-placement: no report line for {host}")

failures = []
summary = []

for host, (expect_x, expect_y) in CASES.items():
    fields = report_line(host)
    if fields.get("frameAttached") != "false":
        failures.append(f"{host}: fixture is frame-attached ({fields.get('frameAttached')}); the free-standing case was not exercised")
        continue
    if fields.get("visible") != "true":
        failures.append(f"{host}: host never became visible ({fields.get('visible')})")
        continue

    # (0) The host's own arithmetic, before pixels are involved.
    qml_x = round(float(fields["cardX"]))
    qml_y = round(float(fields["cardY"]))
    if (qml_x, qml_y) != (expect_x, expect_y):
        failures.append(f"{host}: QML placed the card at ({qml_x},{qml_y}), expected ({expect_x},{expect_y})")

    pixels, lumas = capture(host)

    # (a) Where the card actually landed. The longest contiguous run of
    # card-classified pixels across the card's mid row and mid column, so
    # neither content inside the card nor anything elsewhere on the scanline can
    # move the measured edge.
    scan_y = expect_y + CARD_H // 2
    scan_x = expect_x + CARD_W // 2
    if not is_card(pixels, scan_x, scan_y):
        failures.append(f"{host}: nothing rendered at the card centre ({scan_x},{scan_y})")
        continue

    left, right = longest_run([is_card(pixels, x, scan_y) for x in range(SCREEN[0])])
    top, bottom = longest_run([is_card(pixels, scan_x, y) for y in range(SCREEN[1])])
    measured = {"left": left, "top": top, "right": right, "bottom": bottom}
    wanted = {
        "left": expect_x,
        "top": expect_y,
        "right": expect_x + CARD_W - 1,
        "bottom": expect_y + CARD_H - 1,
    }
    # fx/SquircleSurface.qml keeps its whole painted silhouette `paintInset`
    # inside the item rect, so the painted edge sits ~1px in from the logical one
    # on every side. 2px of slack covers that and antialiasing; the failure this
    # guards against — a card off by Style.shadow.spill, or slid by the
    # compositor — is 16px or more.
    drift = {side: measured[side] - wanted[side] for side in wanted}
    if max(abs(value) for value in drift.values()) > 2:
        strip = " ".join(f"{x}:{pixels[x, scan_y]}" for x in range(expect_x - 5, expect_x + 6))
        failures.append(f"{host}: card edges {measured}, expected {wanted} (drift={drift}, spill={SPILL}); row {scan_y} around the expected left edge: {strip}")
        continue

    # (b) A shadow outside every side, and a tail that ends.
    probes = {
        "left": (left - 3, scan_y),
        "right": (right + 3, scan_y),
        "top": (scan_x, top - 3),
        "bottom": (scan_x, bottom + 3),
    }
    darkening = {}
    for side, (px, py) in probes.items():
        if not (0 <= px < SCREEN[0] and 0 <= py < SCREEN[1]):
            failures.append(f"{host}: {side} shadow probe {px},{py} fell off screen")
            continue
        darkening[side] = baseline_luma[px, py] - lumas[px, py]
    weak = {side: round(value, 1) for side, value in darkening.items() if value < 6}
    if weak:
        failures.append(f"{host}: no shadow outside {sorted(weak)} (darkening={weak})")

    # The tail has to stop: `spill` px out it must be back on the backdrop.
    tail_x = right + SPILL + 4
    if tail_x < SCREEN[0]:
        tail = baseline_luma[tail_x, scan_y] - lumas[tail_x, scan_y]
        if tail > 2:
            failures.append(f"{host}: shadow still {tail:.1f} dark {SPILL + 4}px past the card edge")
    else:
        tail = float("nan")

    summary.append(f"{host} card=({left},{top})-({right},{bottom}) drift={drift} shadow=" + ",".join(f"{side}:{value:.1f}" for side, value in sorted(darkening.items())) + f" tail={tail:.1f}")

# The edge case must not have been slid by the compositor: the grown surface is
# clamped so its right edge lands exactly on the screen edge.
edge_fields = report_line("panelcard-edge")
surface_right = round(float(edge_fields["rectX"])) + round(float(edge_fields["surfaceW"]))
if surface_right != SCREEN[0]:
    failures.append(f"panelcard-edge: grown surface right edge at {surface_right}, expected {SCREEN[0]} (clamped by spill)")

if failures:
    for failure in failures:
        print("panel-shadow-placement: " + failure, file=sys.stderr)
    raise SystemExit(1)

for line in summary:
    print("panel-shadow-placement: " + line)
PY

if [[ -n "${PANEL_SHADOW_TEST_ARTIFACT_DIR:-}" ]]; then
  install -d "$PANEL_SHADOW_TEST_ARTIFACT_DIR"
  install -m 0644 "$test_dir"/none.png "$test_dir"/keyboardpanel.png \
    "$test_dir"/panelcard.png "$test_dir"/panelcard-edge.png \
    "$test_dir"/quickshell-*.log "$PANEL_SHADOW_TEST_ARTIFACT_DIR/"
fi

printf 'panel-shadow-placement: ok\n'
