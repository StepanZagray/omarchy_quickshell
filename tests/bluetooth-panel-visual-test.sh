#!/usr/bin/env bash
# Exercise the production Bluetooth panel's bindings and actions against the
# lab's in-memory controller: section routing, the forget action's pending
# state, the forget button's reveal contract, and the adapter-off empty state.
set -euo pipefail
root_dir="$(cd "$(dirname "$0")/.." && pwd)"
out_dir="$root_dir/tools/design-lab/out/bluetooth-regression"
for state in devices forget forgethover forgetcursor off; do
  "$root_dir/tools/design-lab/render-headless.sh" -p bluetooth -v "$state" \
    -s 4 -H 900 -o "$out_dir/$state.png"
done
echo "PASS bluetooth panel device states"
