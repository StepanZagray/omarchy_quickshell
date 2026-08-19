#!/usr/bin/env bash

set -euo pipefail

widget="plugins/services/media/BarWidget.qml"
source_block="$(sed -n '/id: glowSource/,/^                    }/p' "$widget")"
glow_block="$(sed -n '/id: artGlow/,/^                    }/p' "$widget")"

if ! grep -q 'sourceItem: artFrame' <<<"$source_block"; then
  echo "FAIL media glow source does not capture the finished artwork frame" >&2
  exit 1
fi

if ! grep -q 'anchors.margins: Style.space(16)' <<<"$source_block"; then
  echo "FAIL media glow source does not inset its dense core beneath the artwork" >&2
  exit 1
fi

if ! grep -q 'source: glowSource' <<<"$glow_block"; then
  echo "FAIL media glow is not generated from the inset artwork capture" >&2
  exit 1
fi

if grep -q 'scale:' <<<"$glow_block"; then
  echo "FAIL media glow independently scales the artwork silhouette" >&2
  exit 1
fi

echo "PASS media glow uses an inset capture for a smooth falloff"
