# User-owned Omarchy shell fork

This shell was copied from `/usr/share/omarchy/shell` on 2026-08-17 and now
lives directly in `~/.config/quickshell` so
the desktop frame and previous visual system can coexist with Omarchy 4's
current services, plugin registry, menu providers, and shell configuration.

The package directory remains untouched. Startup and path-sensitive commands
are routed here by `bin/`; Omarchy data and command helpers still come from
`OMARCHY_PATH` (normally `/usr/share/omarchy`).

After an Omarchy update, review upstream changes before merging them:

```bash
for path in shell.qml Commons Ui services plugins; do
  diff -qr "/usr/share/omarchy/shell/$path" "$HOME/.config/quickshell/$path"
done
```

Module map and data flow: [ARCHITECTURE.md](ARCHITECTURE.md).

## Seams

Fork-only directories (no upstream counterpart): `Chrome/`, `fx/`, `bin/`,
`extras/`, `tests/`, `tools/`, plus `shell.toml`.

Fork-only files inside upstream directories:

- `Ui/`: `EdgeSpillWindow`, `IndicatorLine`, `InteractiveContainer`,
  `LevelMeter`, `ListItem`, `MarqueeText`, `OverlayCard`, `PanelCard`,
  `PeakBands`, `PhraseSwap`, `SliderRow`, `SoundVisualizer`, `SpectrumBands`,
  `TooltipBubble`, and `Ui/visualizer/`.
- `plugins/system-menu/` (whole plugin).
- Split-out plugin files: `panels/network/` (Backend, Hero, List, Row,
  KeyCatcher, PasswordPrompt, BandSelector, DnsSelector, ConnectionDetails),
  `panels/bluetooth/` (Backend, Hero, ConnectedDeviceList,
  DeviceListDelegate, DeviceRow), `notifications/` (NotificationIpc,
  NotificationSettings, NotificationStack, NotificationStore,
  NotificationToasts), `panels/clock/Calendar*`, `osd/OsdCard` + `OsdChannel`,
  `lock/LockField`, `bar/widgets/KeyboardLayoutPanel` +
  `KeyboardLanguageContent`.

Upstream files deliberately removed here (expect them in every diff):
`Ui/ButtonGroup`, `Ui/CursorSurface`, `Ui/Dropdown`, `Ui/MultiSelect`,
`Ui/NumberField`, `Ui/PluginBarApi`, `Ui/PopupCard`, `Ui/SearchableDropdown`,
`Ui/Toggle`, `services/Plugin*Api.qml`, `services/AuthServiceStore.js`.

Heavily modified upstream files: `Ui/BorderSurface.qml`, `Ui/KeyboardPanel.qml`,
`Ui/WidgetButton.qml`, `plugins/bar/Bar.qml`,
`plugins/bar/widgets/Workspaces.qml`, `plugins/menu/`,
`plugins/panels/clock/Panel.qml`, `plugins/panels/power/Panel.qml`,
`plugins/services/media/BarWidget.qml`, and `plugins/osd/Osd.qml`.

Helper scripts and data still load from the package, not this repo:
clipboard `capture.sh`, `emojis.json`, image-picker `list.sh`, dropbox
`status.py`, and `services/hidden-entries.sh` resolve under
`$OMARCHY_PATH/shell/`. Editing the fork's copies has no runtime effect.
