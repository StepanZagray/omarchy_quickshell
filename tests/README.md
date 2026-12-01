# Tests

Run from the repo root. Nothing here may render into the live session: every visual test runs
in an isolated headless compositor (rules: [AGENTS.md](../AGENTS.md) › Visual testing).

## Run everything

```bash
for t in tests/*.sh; do timeout 300 bash "$t" >/tmp/"$(basename "$t")".log 2>&1 \
  && echo "PASS $t" || echo "FAIL $t"; done
for t in tests/*.js; do node "$t" && echo "PASS $t" || echo "FAIL $t"; done
```

A test passes on exit status 0. Visual tests take seconds to minutes each; `panelmorph-test.sh`
also runs `tst_panelmorph.qml` under `qmltestrunner`.

## Three kinds

| Kind | Files | What it checks |
|---|---|---|
| Model tests | `tests/*.js` (plain `node`) | Pure logic in plugin `Model.js` / `*Model.js` files, `require`d by path |
| Contracts | `tests/*.sh` using `rg`/`grep` `require`/`forbid` | Source patterns: tokens used, qmldir entries, forbidden fades. **They pin file paths** — moving or renaming code means updating the contracts that name it (`grep -l '<old path>' tests/*.sh`) |
| Visual | `tests/*-visual-test.sh`, fixtures | Render real components headlessly; assert from fixture logs or pixels |

Some `.sh` tests mix kinds (a contract block plus a render). `ported-panel-contract.sh` also
compares files against a fixed upstream commit via `git show`.

## Visual tests and render.sh

`tools/headless/render.sh` runs one fixture in a bwrap sandbox (own user/PID/IPC/net namespaces,
no `/dev/dri`, `/dev/input`, seatd) under headless Sway with the pixman renderer, captures with
`grim`, and tears down exactly the PIDs it started.

```
render.sh -f fixture.qml -o out.png [-v variant] [-s settle] [-W w] [-H h]
          [-S scale] [-m] [-R frames] [-T] [-P proxy.py] [-r repo-root]
```

| Flag | Meaning |
|---|---|
| `-f` | Fixture: a `ShellRoot` document (required) |
| `-o` | Output PNG; the fixture log is kept beside it (required) |
| `-v` | Exported to the fixture as `FIXTURE_VARIANT` |
| `-s` | Seconds before capture (default 2.0, past the glitch beats) |
| `-W` / `-H` | Output size in physical px (default 1280x720) |
| `-S` | Output scale (default 1). Use the real fractional scale (e.g. `1.6`) to check device-pixel snapping |
| `-m` | Add a second output above the first; capture both |
| `-R` | After settling, record N frames to `<out>-frames/NNNN.png`; tile with `tools/headless/contact-sheet.py` |
| `-T` | Leave out the project `shell.toml` (stock palette) |
| `-P` | Interpose a test Wayland proxy for the fixture client |
| `-r` | Render another checkout |

The run fails unless the fixture logs `HEADLESS_TEST PASS`; `HEADLESS_TEST FAIL` or a QML
binding loop fails it.

## Writing a fixture

Put it in `tests/fixtures/` (shared panels: `tests/fixtures/panels/`) or the test's own
directory. render.sh symlinks `Commons Ui fx Chrome plugins services tests bin` and
`shell.toml` beside it and gives it a private `HOME`, so it imports like the shell does:

```qml
import QtQuick
import Quickshell
import qs.Commons
import qs.Ui
import "plugins/panels/network" as Network

ShellRoot {
    // Read Quickshell.env("FIXTURE_VARIANT") to pick a scenario.
    // Replace the component's ways out to the system (processes, D-Bus) with fakes.
    // After the assertions: console.info("HEADLESS_TEST PASS")
    //   or console.error("HEADLESS_TEST FAIL: <why>").
}
```

Examples: `tests/fixtures/panels/network.qml`, `bluetooth.qml`, `media.qml`. Then wrap it in a
`tests/<name>-visual-test.sh` that calls render.sh once per variant into a `mktemp -d` dir
(see `tests/network-panel-visual-test.sh`).

## Safety

- Use render.sh for new visual tests. Its own PID namespace keeps fixture commands (e.g. the
  clipboard's `pkill -f wl-paste`) from seeing or signalling the user's processes. The older
  hand-rolled compositor tests (`cursor-row`, `card-shadow`, `shadow-parity`, `tooltip`,
  `panel-slider`, `panel-shadow-placement`, `indicator-glow-edge`, `osd-remorph`, `panelmorph`)
  do not unshare the PID namespace.
- Never point a test at `wayland-1`, the live Hyprland instance, or config-path IPC
  (`qs -p … ipc`), which reaches the live shell.
- Generated output (`tests/**/out/`) is git-ignored.
