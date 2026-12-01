#!/usr/bin/env bash
set -euo pipefail

root_dir="$(cd "$(dirname "$0")/.." && pwd)"
component="$root_dir/Ui/MarqueeText.qml"
widget="$root_dir/plugins/services/media/BarWidget.qml"

require() {
  local pattern="$1"
  local file="$2"
  rg -Fq "$pattern" "$file" || {
    echo "media marquee contract: missing '$pattern' in $file" >&2
    exit 1
  }
}

require 'clip: true' "$component"
require 'wrapMode: Text.NoWrap' "$component"
require 'elide: Text.ElideNone' "$component"
require 'visible: root.overflowing' "$component"
require 'loops: Animation.Infinite' "$component"
require 'to: -root.loopDistance' "$component"
require '!Style.reducedMotion' "$component"
require 'mediaTitleGap' "$root_dir/Commons/Style.qml"
require 'Style.spacing.mediaTitleGap' "$component"

require 'MarqueeText {' "$widget"
require 'fontLetterSpacing: 0' "$widget"
require 'animate: root.panelOpen' "$widget"

echo "PASS media marquee: clipped, non-eliding loop is wired to both media panels"
