# extras

Standalone Quickshell shells. Each directory has its own `shell.qml` and runs
as a separate process. The main shell (`../shell.qml`) never loads them, and
nothing in Hyprland, Omarchy hooks or systemd starts them; they are opt-in
experiments.

- `backgrounds/`: ten fluid-shader wallpapers on the Background layer, one shader every ~90 s, tinted from the live Omarchy palette. IPC target `bg`.
- `clipboard-ripple/`: an accent-tinted halo blooms from the cursor each time the Wayland selection changes. Needs `wl-paste`. IPC target `ripple`.
- `expose/`: Mission-Control-style workspace overview with per-workspace thumbnails. Needs `grim`. IPC target `expose`.
- `gamehud/`: click-through CPU/RAM/GPU HUD that appears when a game window, matched by regex, is focused. IPC target `hud`.
- `quickapps/`: radial "zen" quick-app launcher (serif type, kanji counter). Runs once and exits after a launch or Esc.
- `quickapps2/`: hexagonal HUD quick-app launcher. A different design from `quickapps/`. Reads `~/.config/omarchy-quickapps2/apps.json`, then quickapps' `~/.config/omarchy-quickapps/apps.json`, then its own `quickapps.example.json`.
- `screensaver/`: abstract shader screensaver that cycles shaders and closes on any input. IPC target `saver`. This is not the screensaver the idle service uses, which is `omarchy-launch-screensaver`.
- `theme-wash/`: full-screen animation that plays on every `omarchy theme set`. IPC target `wash`.
- `wallpaper-fx/`: experiment that runs a filter shader over the current Omarchy wallpaper. IPC target `fx`.
- `winamp-background/`: Winamp-style LED spectrum wallpaper driven by `cliamp visstream`. Shows bars only while cliamp is playing.

## Launching

`quickshell -c <name>` cannot find these. Quickshell treats
`~/.config/quickshell/shell.qml` as the `default` config, and once that file
exists it ignores subdirectories (`quickshell --help`, "Config Selection").
Select a shell by path instead:

```sh
qs -n -d -p ~/.config/quickshell/extras/<name>              # start (-n: one instance, -d: detach)
qs -p ~/.config/quickshell/extras/<name> ipc call <target> <fn>
pkill -f 'quickshell/extras/<name>'                          # stop
```

The launchers (`quickapps`, `quickapps2`) are one-shot overlays, so leave out
`-d`: `qs -n -p ~/.config/quickshell/extras/quickapps`.
