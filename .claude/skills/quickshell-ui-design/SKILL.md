---
name: quickshell-ui-design
description: Design workflow for this Quickshell shell — build variants of one component, show them in the design lab, let the user pick. Use when a substantial visual change here leaves the look to your judgement: "redesign X", "make it look better", "match my style", a mood brief like "soft neon cyberpunk". Skip it when the user already named the exact visual outcome, and for bug fixes or single-token corrections that merely touch QML.
---

# Quickshell UI design

You were handed the look, not just the change. That means you do not get to converge silently: you build the candidates, put them in the design lab, and the user picks. Shipping one variant on your own authority is the failure mode this skill exists to prevent.

## 1. Read the tokens before painting anything

`Commons/Style.qml` and `Commons/Color.qml` are the whole vocabulary — geometry, typography, motion, interaction states, palette roles. Never hardcode a px value or a colour a token already names. `AGENTS.md` "Design tokens" and "Rows and containers" carry the rules; read them rather than re-deriving them.

Reuse the shell's primitives instead of inventing a parallel idiom:

| need | use |
| --- | --- |
| any surface with a corner | `Ui/BorderSurface`, `fx/SquircleRect` — corners are fourth-power squircles, `Rectangle.radius` does not match |
| clipping children to that silhouette | `fx/SquircleClipHost` |
| a list row | `Ui/ListItem` — never hand-roll one |
| a section that only acknowledges hover/cursor | `Ui/InteractiveContainer` |
| selected / hover-cursor halo | `fx/BorderGlow` — and *only* those states, see below |
| an active/selected mark | `Ui/IndicatorLine` |
| a level or percentage readout | `Ui/LevelMeter` |

**Glow is a state signal.** `fx/BorderGlow` means selected or hover-cursor and nothing else. A passive readout — a meter, a percentage, a status dot — never glows, no matter how large it is; a halo on it claims an interaction state it does not have. Reach for the accent ramp, a brighter core along the lit axis, and a recessed groove instead. When glow *is* warranted, keep its density in the family of `Style.borderGlow` and `BorderGlow`'s defaults rather than scaling it up to match the component's size.

## 2. Build candidates as variants of one component

One component with a `variant` (or `form`) property, not N throwaway copies. The variants then share the tokens, the state handling, and the motion, so what the user is comparing is the design and nothing else — and the losing variants cost nothing to keep.

## 3. Put them in the design lab

Add `tools/design-lab/pages/<Name>Page.qml` and register it in the `pages` map in `tools/design-lab/shell.qml`. A page is an `Item` publishing `pageTitle` and its canvas through `implicitWidth`/`implicitHeight`, and taking `capturePreset` in.

A one-off fixture under `tests/` is **not** a substitute. The lab is the standing harness; the page has to outlive the task as the regression surface for the next change.

Show every state that changes what the thing paints — idle/empty, typical, extreme, urgent/error, and disabled or dimmed. A variant that only looks good at the happy value is not a design. Anything live needs a driven signal so a still capture still shows its motion behaviour.

## 4. Hand the live page to the user

Once the page is registered, tell the user exactly what to launch:

```
DESIGN_LAB_PAGE=<page> bin/omarchy-design-lab
```

The user owns that live-session process. Never launch, focus, drive, inspect, capture, reload, or terminate it for them. Keep the page name stable and continue editing the shared checkout; Quickshell reloads the open page as files are saved. Make coherent increments and tell the user when an iteration is ready to inspect.

Put candidates side by side on the same page and give each a persistent, visible name. The live page is the primary presentation artifact: do not make the user repeatedly open PNGs to follow an iteration when they have launched the lab.

## 5. Verify independently, headlessly

```
tools/design-lab/render-headless.sh -p <page> -o /tmp/lab.png [-s settle] [-W w] [-H h]
```

Run agent inspection only in this isolated renderer. The user's live lab is for their eyes and input, not agent validation. AGENTS.md "Visual testing" governs every capture.

Then **look at the PNG**, and crop-zoom it before judging: a 1280px sheet hides sub-pixel drift, washed-out colour, and clipped effects.

```
magick lab.png -crop 380x60+415+95 +repage -resize 300% /tmp/detail.png
```

## 6. Let the user choose in the live lab

Tell them which labeled variants are ready and give an honest read on each, including which one you would not ship and why. Then stop and ask. Adopt only the variant they pick. Give capture paths only when the user asks for them or cannot use the live lab.

## 7. Adopt, then re-render in situ

Wire the chosen variant into the real call sites, then render the affected surfaces again — a meter that looked right in the lab can still collide with the padding of the panel it lands in.

## Traps that cost real time here

- **`MultiEffect { source: siblingItem }` hijacks that item's layer** and collapses it to nothing. For a bloom behind live content, draw a wider low-alpha sibling instead.
- **A count derived from a size that derives from the count is a binding loop.** Derive the count from a target pitch, then the size from the count. Binding loops do not fail the load, they just wreck the layout — the renderer prints them, so read its output.
- **Fractional repeated geometry lands neighbours on different sub-pixel phases** and a uniform row renders as uneven dashes. Pixel-snap with rounded boundaries: `x = round(i * pitch)`, `w = round((i+1) * pitch) - x - gutter`.
- **A glow needs room.** `Style.borderGlow.spill` (or a component's own `glowSpill`) must be free between a lit control and any clipping viewport edge.

## Wide exploration

`tools/design-lab/swarm run "<brief>" [-n N]` fans exploration out to parallel agents in isolated worktrees, renders each, and composites a contact sheet under `tools/design-lab/out/`. Nothing merges automatically. `swarm judge` is a read-only critique of the current design. Since those worktrees cannot update the user's open window, bring the shortlist into the shared lab page before asking them to choose.
