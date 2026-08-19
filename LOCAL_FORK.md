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

The intentional visual seams are `Chrome/`, `fx/`, `Ui/BorderSurface.qml`,
`Ui/PopupCard.qml`, `Ui/KeyboardPanel.qml`, `Ui/WidgetButton.qml`,
`plugins/bar/Bar.qml`, `plugins/bar/widgets/Workspaces.qml`,
`plugins/menu/`, `plugins/panels/clock/Panel.qml`,
`plugins/panels/power/Panel.qml`, `plugins/services/media/BarWidget.qml`, and
`plugins/osd/Osd.qml`.
