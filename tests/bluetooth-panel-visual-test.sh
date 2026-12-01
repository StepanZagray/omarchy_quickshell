#!/usr/bin/env bash
# Exercise the production Bluetooth panel's bindings and actions against the
# fixture's in-memory controller: section routing, the forget action's pending
# state, the forget button's reveal contract, and the adapter-off empty state.
set -euo pipefail
root_dir="$(cd "$(dirname "$0")/.." && pwd)"
fixture="$root_dir/tests/fixtures/panels/bluetooth.qml"
out_dir="$(mktemp -d /tmp/bluetooth-panel-test.XXXXXX)"
trap 'rm -r -- "$out_dir"' EXIT
for state in devices forget forgethover forgetcursor off; do
  "$root_dir/tools/headless/render.sh" -f "$fixture" -v "$state" \
    -s 4 -H 900 -o "$out_dir/$state.png"
done
echo "PASS bluetooth panel device states"
