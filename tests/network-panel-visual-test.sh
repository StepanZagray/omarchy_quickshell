#!/usr/bin/env bash
# Exercise production network bindings and actions against the fixture's fake
# radio, including completion while the network is outside ListView's rows.
set -euo pipefail
root_dir="$(cd "$(dirname "$0")/.." && pwd)"
fixture="$root_dir/tests/fixtures/panels/network.qml"
out_dir="$(mktemp -d /tmp/network-panel-test.XXXXXX)"
trap 'rm -r -- "$out_dir"' EXIT
for state in scanjump connecting slowconnect slowpassword reprompt external dropped rescan steady blip keepsaved oddnames stuckdiscard outofscan connected portal signin limited cursor owe password failure disconnect forget forgetopen forgetconnected forgetconfirm forgetcursor; do
  # scanjump drives a full open / scan / close / reopen / scan sequence, and
  # stuckdiscard waits out the panel's discard timeout.
  if [[ "$state" == scanjump || "$state" == stuckdiscard ]]; then settle=8; else settle=4; fi
  "$root_dir/tools/headless/render.sh" -f "$fixture" -v "$state" \
    -s "$settle" -H 900 -o "$out_dir/$state.png"
done
echo "PASS network panel connection states"
