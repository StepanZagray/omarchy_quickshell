#!/usr/bin/env bash
set -euo pipefail

command_name=${0##*/}
log_path=${SAFE_DISPLAY_TEST_LOG:?}

case "$command_name" in
hyprctl)
  printf 'hyprctl:%s\n' "$*" >>"$log_path"
  if [[ $* == "monitors -j" ]]; then
    printf '%s\n' '[{"name":"eDP-2","disabled":false,"dpmsStatus":true},{"name":"HDMI-A-1","disabled":false,"dpmsStatus":true}]'
  elif [[ $* == 'dispatch hl.dsp.dpms({ action = "enable" })' ]]; then
    :
  else
    printf 'unexpected hyprctl mutation: %s\n' "$*" >&2
    exit 97
  fi
  ;;
packaged-display)
  printf 'packaged:%s\n' "$*" >>"$log_path"
  ;;
omarchy-hw-display)
  printf 'omarchy-hw-display:%s\n' "$*" >>"$log_path"
  printf '%s\n' intel_backlight
  ;;
brightnessctl)
  printf 'brightnessctl:%s\n' "$*" >>"$log_path"
  if [[ ${*: -1} == get ]]; then
    printf '%s\n' 384
  fi
  ;;
omarchy-brightness-display-ddc)
  printf 'ddc:%s\n' "$*" >>"$log_path"
  if (( $# == 1 )); then
    printf '%s\n' 73
  fi
  ;;
logger)
  ;;
*)
  printf 'unexpected stub command: %s\n' "$command_name" >&2
  exit 98
  ;;
esac
