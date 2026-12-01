# Looks

A look is the pairing of a compositor effect with the shell surface values tuned
for it. Two are saved; switch with `~/.config/hypr/scripts/look glass|blur`
(`look` alone prints the active one).

| look | compositor half | shell half |
| --- | --- | --- |
| `glass` | `~/.config/hypr/looks/glass.lua` (hyprglass Liquid Glass) | `looks/glass.toml` |
| `blur` | `~/.config/hypr/looks/blur.lua` (Hyprland native blur) | `looks/blur.toml` (empty: `shell.toml` is this look) |

`~/.config/hypr/looknfeel.lua` loads the half named in `~/.config/hypr/looks/current`.
The script copies the shell half to `look.toml`, which `Commons/Color.qml` merges
last, over `shell.toml`. Edit `looks/<look>.toml` and re-run the script; do not
edit `look.toml`.

Glass cuts every layer into glass / not-glass by alpha, so the surface alphas in
`glass.toml` and the `mask_threshold` values in `glass.lua` are one set of
numbers. The comments in both files give the constraints.
