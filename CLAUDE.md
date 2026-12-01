# Quickshell — agent instructions

**Read `AGENTS.md` in this directory before doing anything here.** It is the full instruction set
(design tokens, panel/glow rules, rows and containers, visual testing). This file exists only so the
non-negotiable rules load even when `AGENTS.md` is not pulled into context automatically.

## Hard rule: never render into the user's session

The user is working inside the live Hyprland session on `wayland-1`. Nothing an agent starts may
appear there — not a window, not a nested compositor, not a shell reload, not a screenshot tool, not
a "quick" one-off repro.

This covers **every GUI process an agent launches in service of work in this repo**, not just
Quickshell: browsers, media players, image viewers, test fixtures, and throwaway reproductions all
count. A repro that happens to be about some other application is still agent-run UI work and still
belongs in an isolated compositor. See the full requirements under `AGENTS.md` › Visual testing.

### Before launching any client, prove the compositor is isolated

Setting an environment variable is not proof — it is a request the compositor may ignore. Do all of:

1. Start the compositor with live session state scrubbed from its environment (`WAYLAND_DISPLAY`,
   `WAYLAND_SOCKET`, `DISPLAY`, `HYPRLAND_INSTANCE_SIGNATURE`, `SWAYSOCK`, seat/VT/GPU variables).
   If the compositor cannot see the live socket, it cannot nest into it.
2. Record the new instance's own signature/socket and PID at launch. **Never address an instance by
   list index** (`hyprctl -i 0|1 …`) — the ordering is not stable and reading the wrong instance
   produces both false alarms and, worse, false all-clears. Address it by its captured
   `HYPRLAND_INSTANCE_SIGNATURE` / `WAYLAND_DISPLAY`.
3. Enumerate outputs on the *test* instance and confirm they are headless (`HEADLESS-*`,
   `FALLBACK`). A `WAYLAND-*` output means it nested into the user's session — kill it immediately.
4. Only then launch the client, pointed explicitly at the test socket and runtime directory.

### Teardown

Kill exactly the PIDs recorded at launch, then confirm the user's compositor PID is the only one
left and that no extra `wayland-*` socket remains in `$XDG_RUNTIME_DIR`. Never `pkill` by a bare
process name — it matches the user's real session too.

## Quickshell IPC

Config-path and config-name IPC (`qs -p <path> ipc …`, `quickshell -c <name> ipc …`) resolves by
config identity, not by Wayland display, so it reaches the **user's live shell** regardless of which
compositor you meant. Never use it to drive a test instance. Read-only status queries against the
live shell for diagnosis are fine; anything that opens, mutates, or reloads is not.
