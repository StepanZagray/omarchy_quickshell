# Fullscreen and unlock recovery

Run from the checkout:

```sh
bash tests/fullscreen-shell-visibility-test.sh
bash tests/fullscreen-shell-visibility-visual-test.sh
```

The visual runner starts isolated Sway/pixman compositors behind the design
lab's device sandbox. It exercises real Quickshell bars and frames on two
vertically adjacent outputs. Only the fullscreen policy is supplied by the
fixture; it does not claim to test Hyprland's compositor itself.

`shell.qml` checks startup in fullscreen, independent fullscreen on each output,
screensaver destruction/recreation, repeated fullscreen exit, explicit bar
hide/show, and moving an output while its bar is hidden. Screenshots verify that
the bar actually returns and never paints on its neighbor.

`lock.qml` enters fullscreen, secures a real private `WlSessionLock`, exits
fullscreen while locked, and unlocks. `wayland-frame-stall.py` withholds frame
callbacks after an `omarchy-bar` surface commits a negative top margin. It also
withholds the corresponding `delete_id`, preserving the outstanding callback's
identity. Capture bypasses the proxy and reads the actual compositor pixels.

The previous code passes the final QML state assertions but leaves the native
bar offscreen: the frame returns and the bar label has zero bright pixels.
Unmapping while retaining the negative-margin binding also fails because a new
surface can inherit the old margin before dependent bindings settle. The fix
unmaps the bar and leaves its margins at zero throughout; no surface enters the
callback-starvation condition. The restored label has 292 bright pixels with
the current theme. The test requires only that it be visible, not that exact
count.

Evidence is written to the directory passed as the visual test's first argument
(default: a fresh `/tmp/fullscreen-visibility.*`):

- `unlocked-before.png` and `unlocked-before-proxy.log`: old behavior with an
  actual dropped frame callback, QML state restored, and no visible bar.
- `unlocked.png`, `restored.png`, `fullscreen.png`, and their `-second.png`
  captures: corrected behavior, visually inspected as well as pixel checked.
- `ipc-replay/`: an independent private Hyprland IPC replay, its sources, and
  before/after logs. It uses the installed `Quickshell.Hyprland` objects against
  simulated IPC and two real private Wayland outputs, with no native UI.

The IPC replay found that `monitorFor()` consumers could retain an old monitor
after removal/recreation while the Wayland output remained alive. Looking up
the monitor through observable `Hyprland.monitors.values` reduced consumer
disagreements from two to zero across 17 checkpoints. Monitor replacement during
the reported live unlock was not established; this is a separately reproduced
subscription bug.

One deliberately delayed workspace response still exposes an upstream
Quickshell 0.3.1 refresh race: a stale response overwrites a newer fullscreen
event, and a refresh requested while another is pending is discarded. All
corrected consumers agree on that stale source, so both frame and bar are
affected. A later refresh repairs it. The replay therefore still exits nonzero
for that checkpoint; this change does not fix the upstream IPC race.

Source references: [layer-shell polish/commit](https://github.com/quickshell-mirror/quickshell/blob/v0.3.1/src/wayland/wlr_layershell/wlr_layershell.cpp),
[native window visibility lifecycle](https://github.com/quickshell-mirror/quickshell/blob/v0.3.1/src/window/proxywindow.cpp),
and [Hyprland IPC refresh behavior](https://github.com/quickshell-mirror/quickshell/blob/v0.3.1/src/wayland/hyprland/ipc/connection.cpp).

Related fullscreen, screensaver, bar geometry, hover geometry, no-panel-fade,
center drop-target, and right-separator checks pass. The existing
`bar-icon-centering-test.sh` still fails its media-widget `y: -Style.space(1)`
assertion; neither that widget nor that test was changed for this fix.
