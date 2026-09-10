#!/usr/bin/env bash
# Exercise production network bindings and actions against the lab's fake
# radio, including completion while the network is outside ListView's rows.
set -euo pipefail
root_dir="$(cd "$(dirname "$0")/.." && pwd)"
out_dir="$root_dir/tools/design-lab/out/network-regression"
for state in connecting connected portal signin limited cursor owe password failure disconnect forget forgetopen forgetconnected forgetcursor; do
  "$root_dir/tools/design-lab/render-headless.sh" -p network -v "$state" \
    -s 4 -H 900 -o "$out_dir/$state.png"
done
echo "PASS network panel connection states"
