---
name: quickshell-ui-design
description: Design workflow for this Quickshell shell — build variants of one component, render them headlessly, show them to the user in T3 Code, let the user pick. Use when a substantial visual change here leaves the look to your judgement: "redesign X", "make it look better", "match my style", a mood brief like "soft neon cyberpunk". Skip it when the user already named the exact visual outcome, and for bug fixes or single-token corrections that merely touch QML.
---

# Quickshell UI design

You were handed the look, not just the change. That means you do not get to converge silently: you build the candidates, show them to the user in the conversation, and the user picks. Shipping one variant on your own authority is the failure mode this skill exists to prevent.

## 1. Read the tokens before painting anything

`Commons/Style.qml` and `Commons/Color.qml` are the whole vocabulary — geometry, typography, motion, interaction states, palette roles. Never hardcode a px value or a colour a token already names. `AGENTS.md` "Design tokens" and "Rows and containers" carry the rules; read them rather than re-deriving them.

Reuse the shell's primitives instead of inventing a parallel idiom:

| need | use |
| --- | --- |
| any surface with a corner | `Ui/BorderSurface`, `fx/SquircleSurface` — corners are fourth-power squircles, `Rectangle.radius` does not match |
| clipping children to that silhouette | `fx/SquircleClipHost` |
| a list row | `Ui/ListItem` — never hand-roll one |
| a section that only acknowledges hover/cursor | `Ui/InteractiveContainer` |
| selected / hover-cursor halo | `fx/BorderGlow` — and *only* those states, see below |
| an active/selected mark | `Ui/IndicatorLine` |
| a level or percentage readout | `Ui/LevelMeter` |

**Glow is a state signal.** `fx/BorderGlow` means selected or hover-cursor and nothing else. A passive readout — a meter, a percentage, a status dot — never glows, no matter how large it is; a halo on it claims an interaction state it does not have. Reach for the accent ramp, a brighter core along the lit axis, and a recessed groove instead. When glow *is* warranted, keep its density in the family of `Style.borderGlow` and `BorderGlow`'s defaults rather than scaling it up to match the component's size.

## 2. Build candidates as variants of one component

One component with a `variant` (or `form`) property, not N throwaway copies. The variants then share the tokens, the state handling, and the motion, so what the user is comparing is the design and nothing else — and the losing variants cost nothing to keep.

## 3. Render them in a throwaway fixture

Write a fixture under `/tmp` (not in the repo): a `ShellRoot` hosting a `FloatingWindow` with `color: Color.background`, laying the variants side by side, each with a persistent visible name, in real production components (`Ui/ListItem` rows, the real panel) rather than mock-ups. It must `console.info("HEADLESS_TEST PASS")` once it has settled. Render it with the isolated renderer:

```
tools/headless/render.sh -f /tmp/<name>/fixture.qml -o /tmp/<name>/sheet.png [-v variant] [-s settle] [-W w] [-H h]
```

The fixture is linked in as the config root's `shell.qml`, so imports resolve from the repo root (`import qs.Ui`, `import "plugins/panels/network" as Network`), and `-v` arrives as `Quickshell.env("FIXTURE_VARIANT")`. AGENTS.md "Visual testing" governs every capture; never render anything into the live session.

Show every state that changes what the thing paints — idle/empty, typical, extreme, urgent/error, hover, keyboard cursor, and disabled or dimmed. A variant that only looks good at the happy value is not a design. Anything live needs a driven signal so a still capture still shows its motion behaviour (`-R <frames>` records a burst; `tools/headless/contact-sheet.py` tiles it).

## 4. Look before you show

**Look at the PNG**, and crop-zoom it before judging: a 1280px sheet hides sub-pixel drift, washed-out colour, and clipped effects.

```
magick sheet.png -crop 380x60+415+95 +repage -resize 300% /tmp/detail.png
```

## 5. Show them in T3 Code

Crop the sheet into one image per variant, sized to the 728px reply width (two ~300px columns side by side works for panel-width components), and show them inline with `html_preview` then `html_render`: an HTML page whose `<img>` tags carry absolute `/tmp/...` paths (they are inlined), one short caption per variant. Do not ask the user to open PNGs or launch anything; the rendered page in the thread is the presentation.

## 6. Let the user choose

Give an honest read on each labelled variant, including which one you would not ship and why. Then stop and ask. Adopt only the variant they pick. Once adopted, delete the `/tmp` fixture and crops; losing variants live on only as the component's `variant`/`form` values if you kept them.

## 7. Adopt, then re-render in situ

Wire the chosen variant into the real call sites, then render the affected surfaces again — a meter that looked right on the comparison sheet can still collide with the padding of the panel it lands in.

## Traps that cost real time here

- **`MultiEffect { source: siblingItem }` hijacks that item's layer** and collapses it to nothing. For a bloom behind live content, draw a wider low-alpha sibling instead.
- **A count derived from a size that derives from the count is a binding loop.** Derive the count from a target pitch, then the size from the count. Binding loops do not fail the load, they just wreck the layout — the renderer prints them, so read its output.
- **Fractional repeated geometry lands neighbours on different sub-pixel phases** and a uniform row renders as uneven dashes. Pixel-snap with rounded boundaries: `x = round(i * pitch)`, `w = round((i+1) * pitch) - x - gutter`.
- **A glow needs room.** `Style.borderGlow.spill` (or a component's own `glowSpill`) must be free between a lit control and any clipping viewport edge.
