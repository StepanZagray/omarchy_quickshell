# Architecture

Orientation map for this shell. Design rules (tokens, glow, rows, visual testing) live in
[AGENTS.md](AGENTS.md); the fork's relationship to the packaged shell lives in
[LOCAL_FORK.md](LOCAL_FORK.md). Paths below are repo-relative.

## Module map

`up` = also exists in the packaged shell `/usr/share/omarchy/shell` (diverged here; diff before
merging, see LOCAL_FORK.md). `fork` = exists only in this repo.

| Path | Origin | What it is |
|---|---|---|
| `shell.qml` | up | `ShellRoot` host: config, registries, bar/service/panel Loaders, `shell` IPC |
| `shell.toml` | fork | Project-local style layer (highest priority, hot-reloads) |
| `Commons/` | up | `qs.Commons` singletons: `Style` (geometry, type, motion, control states), `Color` (palette + surface roles), `Border`, `Util`; `BorderGeometry.js` |
| `Ui/` | up | `qs.Ui` widgets; grouped in `Ui/qmldir`. `Ui/visualizer/` = the forms of `SoundVisualizer` (internal) |
| `fx/` | fork | `qs.fx`: glitch/transition timelines, shadows, glow, squircles, JS curves; shaders in `fx/shaders/` |
| `Chrome/` | fork | Desktop frame + panel pockets: `ChromeState`, `ShellVisual`, `FrameBorder`, `WidgetBorder`; shaders in `Chrome/shaders/` |
| `services/` | up | `PluginRegistry`, `BarWidgetRegistry`, `AppLibrary` (instances, injected) |
| `plugins/` | up | Manifest-driven plugins; table in [plugins/README.md](plugins/README.md) |
| `extras/` | fork | Standalone side shells, never loaded by `shell.qml`; [extras/README.md](extras/README.md) |
| `bin/` | fork | PATH overrides prepended by `~/.config/hypr/autostart.lua`; scripts are referenced externally by name |
| `tests/` | fork | Node model tests, grep contracts, headless visual tests; [tests/README.md](tests/README.md) |
| `tools/headless/` | fork | `render.sh` (isolated headless renderer), `contact-sheet.py` |
| `tools/spectrum/` | fork | `spectrum.c`, compiled on first use by `bin/omarchy-spectrum` |

## Boot and data flow

```
Hyprland autostart -> omarchy-launch-shell (bin/, wins via PATH)
  -> quickshell -n -p ~/.config/quickshell     (journal tag omarchy-shell, relaunch supervisor)
  -> shell.qml ShellRoot
       pluginRegistry / barWidgetRegistry / appLibrary      shell.qml:20-22
       chromeState (frame geometry channel)                 shell.qml:56
       config: $OMARCHY_PATH/config/omarchy/shell.json defaults,
               ~/.config/omarchy/shell.json user            shell.qml:69-70, FileViews :156 :169
       bar:      defaultBarLoader / pluginBarLoader          shell.qml:276, :303
       frame:    Variants { ShellVisual } per screen         shell.qml:287
       services: ensureService() -> serviceHost            shell.qml:352
       panels/overlays/menus: Instantiator of Loaders       shell.qml:703 (active when keepLoaded or open)
       bar widgets: loadPluginWidget -> barWidgetRegistry   shell.qml:883
       IPC: "image-selector" :916, "shell" :967 (summon/hide/toggle/call/...)
```

Shared objects are **injected as properties, not imported as singletons**: relative-path imports
do not share singleton state (comment at `shell.qml:16-19`). A loaded item gets each of
`omarchyPath`, `shell`, `manifest`, `barWidgetRegistry`, `pluginRegistry` (and `service` for
panels, `barConfig` for bars) only if it declares that property — see `configureBar`
(`shell.qml:253`), `ensureService` (`:374-378`), panel `onLoaded` (`:722-733`). Bar widgets
instead extend `Ui/BarWidget` and receive `bar`, `moduleName`, `settings` from the bar.

`summon`/`hide`/`toggle` (`shell.qml:509`, `:552`, `:603`) flip `openPanelIds`, which activates
the plugin's Loader; payloads queue in `pendingPayloads` until loaded. Panels that are bar
widgets (`Ui/Panel` base) own their own IPC target via `ipcTarget` (`Ui/Panel.qml:48`).

## Frame pipeline

```
panel window (Ui/KeyboardPanel, Ui/PanelCard, plugins/osd/Osd)
  -> shell.chromeState.publish(owner, screen, x, y, w, h, attach..., live) / clear(owner)
  -> Chrome/ShellVisual    one click-through layer-shell window per screen ("omarchy-shell-visual")
  -> Chrome/FrameBorder    frame rail + one pocket slot per owner, cut into the frame in one fill
                           (syncWidgetReveal reconciles entries; morph via fx/PanelMorph.js)
  -> Chrome/WidgetBorder   per-pocket outline, rail fades, shadow (shaders/pocketShadow.frag)
```

Each owner holds its own entry (`ChromeState.frameWidgetEntries`), so two pockets can be live at
once. Free-standing cards (overlays, toasts, confirm) skip the frame and cast `fx/CardShadow`.
The panel window paints only content; the pocket background comes from FrameBorder.

## Tokens and shell.toml layering

Read `Commons/Style.qml` and `Commons/Color.qml` before painting. Palette from the theme's
`colors.toml`; surface roles and style tokens from `shell.toml`, merged in this order, later wins
(`Commons/Color.qml:194`, FileViews `:259-295`):

1. `~/.local/state/omarchy/current/theme/shell.toml` (theme; startup + `shell applyTheme` IPC)
2. `~/.config/omarchy/shell.toml` (machine; watched)
3. `shell.toml` in this repo (`Quickshell.shellDir`; watched, authoritative)

Motion: one duration token, `Style.animationDuration` (250 ms; 0 under `reduced-motion`).
Derive every duration from it, never a literal. A panel never fades itself out; glow means
selected or hover-cursor only (AGENTS.md). Resize = eased size + `fx/ResizeGlitch` + border and
shadow dropped until settled.

## Which component do I use

| Need | Use | Notes |
|---|---|---|
| Bar widget | `Ui/BarWidget` base + `Ui/BarIconButton` / `Ui/WidgetButton` | Indicator glyphs: `Ui/BarIndicator` (`plugins/bar/indicators/`) |
| Bar-anchored panel | `Ui/Panel` (lifecycle/IPC) + `Ui/KeyboardPanel` (window) | `Ui/PanelCard` is used only by the Tray |
| Modal overlay | `Ui/OverlayCard` | launcher, clipboard, emojis, reminders, polkit, wifiqr, `Ui/SpeedTestOverlay`. A frame panel's beat: body constructs, content sweeps in half a beat later; `contentGlitch: false` for live-filtered lists |
| Confirm destructive action | `Ui/ConfirmDialog` | Cancel preselected |
| List row | `Ui/ListItem` (`size: "compact"` / `"large"`) | Only thing with selection paint |
| A list that changes | `Commons/KeyedModel.sync` + `Ui/RowMotion` (`move`/`displaced`) + `Ui/RowFadeIn` (ListItem runs it itself) | Never `clear()` and refill; never a view `add:` Transition |
| Hover-only section | `Ui/InteractiveContainer` | |
| Section heading / divider | `Ui/PanelSectionHeader`, `Ui/PanelSeparator` | |
| Panel top block | `Ui/PanelHero` | trailing control slot |
| Slider | `Ui/PanelSlider` inside `Ui/SliderRow` | meter beside it via SliderRow `content` |
| Button | `Ui/Button`; row trailing action `Ui/PanelActionButton` | `PanelActionButton` is the ghost form: no chrome at rest (dimmed ink), accent wash + accent ink on hover/cursor |
| Switch / text input | `Ui/ToggleSwitch`, `Ui/TextField` | |
| Readout (no glow) | `Ui/LevelMeter`, `Ui/SoundVisualizer` (+ `SpectrumBands`, fallback `PeakBands`) | |
| Rotating status phrase | `Ui/PhraseSwap` | |
| Long single-line title | `Ui/MarqueeText` | |
| Centred icon glyph | `Ui/OpticalGlyph` | centres painted ink, device-pixel snapped |
| Tooltip | `Ui/PanelToolTip` (chrome: `Ui/TooltipBubble`) | |
| Surface / border | `Ui/BorderSurface` (`shadow:` opt-in), `fx/SquircleSurface` | clip children: `fx/SquircleClipHost` |
| Open/close motion | `fx/PanelContentTransition`, `fx/PanelGlitchTransition`, `fx/ContentGlitch`, `fx/BootGlitch` | normally inherited from KeyboardPanel/OverlayCard |
| Resize motion | `fx/ResizeGlitch` | already in KeyboardPanel, PanelCard, ConfirmDialog, OverlayCard, OsdCard, NotificationCard. One rule everywhere: the edge eases (OutCubic, one beat); new area appears on the edge's share of the way, and its blocks step 32 → 1 px on the beat's clock, like open/close (the shaders invert OutCubic to recover the clock, so a resize easing other than OutCubic needs them changed too). A pocket handoff between panels (`Chrome/FrameBorder` `morphGeometry`) follows it too, on `morphProgress` |
| Glow / shadow | `fx/BorderGlow`, `fx/CardShadow` | |
| Keyboard nav | `Ui/PanelKeyCatcher` | |
| Hover jitter under moving rows | `Ui/PointerMoveGate` | |
| Layer surface on a moved monitor | `Ui/ScreenMoveRemap` | |

## Plugin anatomy

`plugins/<name>/manifest.json` (bar-only widgets: `plugins/bar/widgets/<Name>.manifest.json`).
Keys in use: `schemaVersion`, `id`, `name`, `version`, `author`, `description`, `kinds[]`,
`entryPoints`, optional `keepLoaded`, `barWidget{displayName, category, allowMultiple,
defaultSection, defaults, schema, settingsForm, aliases}`, `activation`, `license`,
`omarchy.clonePaths`. Validation: `services/PluginRegistry.qml` (`validateManifest`).

`entryPoints` keys match kinds: `bar`, `barWidget`, `panel`, `overlay`, `menu`, `service`.
Entry file names as they are:

| Convention | Where |
|---|---|
| `Panel.qml` as `barWidget` (button + panel in one) | `panels/{audio,bluetooth,dropbox,monitor,network,power,tailscale}`, `agents` |
| `Panel.qml` as `panel` | `panels/{speedtest,disk-speedtest,wifiqr}` |
| `BarWidget.qml` | `panels/clock`, `panels/weather`, `menu`, `services/media` |
| `Service.qml` | `lock`, `notifications`, `services/{battery,idle,media,nightlight}` |
| Named after the plugin | `Bar`, `Background`, `Clipboard`, `Emojis`, `ImagePicker`, `Menu`, `Osd`, `PolkitAgent`, `ReminderFlow`, `SystemMenu`, `GalleryPanel` |

Pure logic goes in a JS file loadable by node: `Model.js` (panels, `system-menu`) or
`<Name>Model.js` (`bar/BarModel.js`, `osd/OsdModel.js`, `services/media/MediaModel.js`, …), tested
by `tests/*.js`. Large panels split into sibling files: `panels/network/` (Backend, Hero, List,
Row, KeyCatcher, PasswordPrompt, BandSelector, DnsSelector, ConnectionDetails),
`panels/bluetooth/` (Backend, Hero, ConnectedDeviceList, DeviceListDelegate, DeviceRow),
`notifications/` (Service, NotificationStore, NotificationSettings, NotificationIpc,
NotificationStack, NotificationToasts, components/NotificationCard).

**Packaged-path gotcha.** These read helper scripts or data from `$OMARCHY_PATH/shell/...`, not
from this repo, so editing the fork's copy changes nothing at runtime:

| File | Reads |
|---|---|
| `plugins/clipboard/Clipboard.qml:21` | `shell/plugins/clipboard/capture.sh` |
| `plugins/emojis/Emojis.qml:158` | `shell/plugins/emojis/emojis.json` |
| `plugins/image-picker/ImagePicker.qml:94` | `shell/plugins/image-picker/<script>` (`list.sh`) |
| `plugins/panels/dropbox/Service.qml:36` | `shell/plugins/panels/dropbox/status.py` |
| `services/AppLibrary.qml:152` | `shell/services/hidden-entries.sh` |

Others call packaged `$OMARCHY_PATH/bin/omarchy-*` commands or read `default/omarchy/*`
(menu, reminders, notifications, AppLibrary) — expected.

## Tests

See [tests/README.md](tests/README.md). Three kinds: node model tests (`tests/*.js`), grep
contracts (`tests/*.sh` using `require`/`forbid` on source files — they pin file paths, so moving
code means updating them), and headless visual tests (`tools/headless/render.sh` + fixtures that
log `HEADLESS_TEST PASS`). Output under `tests/**/out/` is git-ignored.

## Where to look for X

| X | Start at |
|---|---|
| Panel open/close timing | `fx/PanelContentTransition.qml`, curves `fx/PanelTiming.js`, `fx/PanelResolution.js` |
| Glitch look | `fx/ContentGlitch.qml`, `fx/BootGlitch.qml`, `fx/shaders/*.frag` |
| Resize beat | `fx/ResizeGlitch.qml` |
| Pocket shape / morph | `Chrome/FrameBorder.qml` (`syncWidgetReveal`), `fx/PanelMorph.js` |
| Pocket outline / shadow | `Chrome/WidgetBorder.qml`, `Chrome/shaders/pocketShadow.frag` |
| Free-standing shadow | `fx/CardShadow.qml`, `fx/ChromeTransition.qml` |
| Panel focus / dismiss / placement | `Ui/KeyboardPanel.qml` |
| Panel IPC lifecycle | `Ui/Panel.qml`, `Ui/PanelController.qml` |
| Summon / hide / plugin loading | `shell.qml` (`summon`, `ensureService`, `Instantiator`) |
| Manifest validation / discovery | `services/PluginRegistry.qml` |
| Bar layout / sections | `plugins/bar/Bar.qml`, `plugins/bar/BarModel.js`, [plugins/bar/README.md](plugins/bar/README.md) |
| Theme switch | `shell.qml` `applyTheme` IPC, `Commons/Color.qml` |
| A token value | `grep -n '<token>' Commons/Style.qml shell.toml` |
| Fullscreen hiding | `shell.qml` `screenHasFullscreen`, `Chrome/ShellVisual.qml` |
| Screensaver / idle / lock | `plugins/services/idle/`, `plugins/lock/` |
| Who uses component C | `grep -rlE '\bC\s*\{' --include=*.qml plugins Ui fx Chrome` |
