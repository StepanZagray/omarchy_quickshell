#!/usr/bin/env bash
set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
test_dir=$(mktemp -d /tmp/omarchy-safe-display-test.XXXXXX)
runtime_dir=$test_dir/runtime
stub_dir=$test_dir/bin
log_path=$test_dir/commands.log
state_file=$runtime_dir/omarchy-safe-display/brightness.state
fixture=$root_dir/tests/fixtures/safe-display-command-stub.sh
module_file=$test_dir/nvidia-modeset.ko
version_file=$test_dir/nvidia-modeset.version
loaded_srcversion_file=$test_dir/nvidia-modeset.srcversion

cleanup() {
  rm -r -- "$test_dir"
}
trap cleanup EXIT INT TERM

mkdir -m 700 "$runtime_dir" "$stub_dir"
touch "$log_path"
for command_name in hyprctl omarchy-hw-display brightnessctl omarchy-brightness-display-ddc logger packaged-display; do
  ln -s "$fixture" "$stub_dir/$command_name"
done

export PATH="$stub_dir:/usr/bin:/bin"
export XDG_RUNTIME_DIR="$runtime_dir"
export SAFE_DISPLAY_TEST_LOG="$log_path"
export OMARCHY_PACKAGED_BRIGHTNESS_DISPLAY="$stub_dir/packaged-display"
export OMARCHY_NVIDIA_MODESET_MODULE_FILE="$module_file"
export OMARCHY_NVIDIA_MODESET_VERSION_FILE="$version_file"
export OMARCHY_NVIDIA_MODESET_LOADED_SRCVERSION_FILE="$loaded_srcversion_file"
export OMARCHY_NVIDIA_MODESET_DISK_SRCVERSION=patched-source
export OMARCHY_NATIVE_DPMS_ENABLED=0

printf '%s\n' 610.57.04 >"$version_file"
printf '%s\n' loaded-before-patch >"$loaded_srcversion_file"
printf '%s\n' \
  'Timed out waiting for a free GPFIFO entry.' \
  'Failed to reset the DIFR prefetch channel.' >"$module_file"

safe_display=$root_dir/bin/omarchy-safe-display
brightness_wrapper=$root_dir/bin/omarchy-brightness-display
omarchy_command=$root_dir/bin/omarchy
[[ -x $safe_display && -x $brightness_wrapper && -x $omarchy_command ]]

"$brightness_wrapper" off

expected_off=$'hyprctl:monitors -j\nomarchy-hw-display:\nbrightnessctl:-d intel_backlight get\nddc:HDMI-A-1\nbrightnessctl:-d intel_backlight set 1\nddc:HDMI-A-1 1%'
[[ $(<"$log_path") == "$expected_off" ]]
[[ $(<"$state_file") == $'internal\tintel_backlight\t384\nddc\tHDMI-A-1\t73' ]]

# Repeated blank requests must not replace the original restoration state.
"$brightness_wrapper" off
[[ $(<"$log_path") == "$expected_off" ]]

"$brightness_wrapper" on
expected_restored="$expected_off"$'\npackaged:on\nbrightnessctl:-d intel_backlight set 384\nddc:HDMI-A-1 73%'
[[ $(<"$log_path") == "$expected_restored" ]]
[[ ! -e $state_file ]]

# A redundant wake still delegates to Omarchy's packaged wake path, but the
# brightness fallback has no saved state to restore a second time.
"$brightness_wrapper" on
expected_redundant="$expected_restored"$'\npackaged:on'
[[ $(<"$log_path") == "$expected_redundant" ]]

# The public Omarchy CLI route must use the same safe implementation.
: >"$log_path"
"$omarchy_command" brightness display off
"$omarchy_command" brightness display on
[[ $(<"$log_path") == "$expected_restored" ]]

# Native Omarchy DPMS-off requires an explicit opt-in. Even then, both PR
# markers and the loaded/disk srcversion match are mandatory.
: >"$log_path"
export OMARCHY_NATIVE_DPMS_ENABLED=1
printf '%s\n' patched-source >"$loaded_srcversion_file"
"$brightness_wrapper" off
"$brightness_wrapper" on
expected_native=$'packaged:off\npackaged:on\nhyprctl:dispatch hl.dsp.dpms({ action = "enable" })'
[[ $(<"$log_path") == "$expected_native" ]]
[[ ! -e $state_file ]]

# A stale UKI with a patched root-filesystem module must fail closed.
: >"$log_path"
printf '%s\n' stale-uki >"$loaded_srcversion_file"
"$brightness_wrapper" off
[[ $(<"$log_path") == "$expected_off" ]]
"$brightness_wrapper" on
[[ $(<"$log_path") == "$expected_restored" ]]

# One PR marker is insufficient: both the bounded wait and channel reset are
# required before connector power transitions are allowed.
: >"$log_path"
printf '%s\n' patched-source >"$loaded_srcversion_file"
printf '%s\n' 'Timed out waiting for a free GPFIFO entry.' >"$module_file"
"$brightness_wrapper" off
[[ $(<"$log_path") == "$expected_off" ]]
"$brightness_wrapper" on
[[ $(<"$log_path") == "$expected_restored" ]]

# Native-off followed by an eligibility change must still run native wake.
: >"$log_path"
printf '%s\n' \
  'Timed out waiting for a free GPFIFO entry.' \
  'Failed to reset the DIFR prefetch channel.' >"$module_file"
"$brightness_wrapper" off
printf '%s\n' stale-after-off >"$loaded_srcversion_file"
"$brightness_wrapper" on
[[ $(<"$log_path") == "$expected_native" ]]

# Safe-off followed by a newly eligible module must restore saved brightness
# as well as asking the packaged wake path to run.
: >"$log_path"
printf '%s\n' stale-before-off >"$loaded_srcversion_file"
"$brightness_wrapper" off
printf '%s\n' patched-source >"$loaded_srcversion_file"
"$brightness_wrapper" on
expected_transition="$expected_off"$'\npackaged:on\nbrightnessctl:-d intel_backlight set 384\nddc:HDMI-A-1 73%'
[[ $(<"$log_path") == "$expected_transition" ]]

if rg -n 'action[[:space:]]*=[[:space:]]*"disable"' "$safe_display" "$brightness_wrapper"; then
  printf '%s\n' 'fallback code must never issue DPMS-off directly' >&2
  exit 1
fi

printf '%s\n' 'PASS display blanking fails closed and restores both wake paths'
