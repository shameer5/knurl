# Design

## The look

The interface is built from the system's own controls, so it follows the Mac it runs on: light or dark and, on macOS 26, Liquid Glass. The accent is the system's own Orange, which Knurl asks for when it starts and for itself only. The Mac's accent in System Settings is not touched.

- **Glass is kept for what floats or is pressed,** as Apple's guidelines ask: the level meter, the corner label, the Settings toolbar, sheets and buttons. Text and settings sit in the system's own grouped forms and group boxes, in the system's text styles.
- **The trackpad drawing is content,** so it sits on a raised system fill. On glass it read as an empty outline over a dark window; `--glass-pad` shows that version in the dev build.
- **Drawn by hand,** because the system has no part for them: the trackpad drawing and the small diagrams beside each row, the dots under the tour, and the tour's large titles.
- **Settings** is a grouped form of pop-up menus, sliders and switches beside a live drawing of the trackpad. Clicking an edge or a corner on the drawing opens a menu of what it can do.
- **On macOS 14 and 15** a blur and the bordered buttons stand in for the glass. The pictures in this repository are drawn off screen, where there is no glass either, so they show that plain form. The app itself has not been run on those systems.

## Drawing the zones

The drawing has to show eight zones, four edges and four corners, at whatever sizes the settings give them, without looking like a diagram. Fifteen ways of drawing them were tried. All fifteen are still in `Sources/Knurl/UI/PadStyle.swift`, and the dev build draws any of them with `--pad-style <name>`. Eight are pictured: `classic`, `ring`, `buttons` and `fan` in the top row, `bezel`, `tabs`, `knurl` and `glow` below.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="images/styles-dark.png">
    <img src="images/styles-light.png" width="820" alt="Eight of the styles, each with a finger on the right edge at 60 %: classic, ring, buttons and fan in solid orange, then bezel, tabs, knurl and glow in grey with one lit zone">
  </picture>
</p>

### First round: pieces

Seven styles in which every zone is a solid piece in the accent colour, set inside the pad.

| Style | What it draws |
|---|---|
| `classic` | Square patches and straight strips. What shipped first. |
| `ring` | One band around the rim, cut by even gaps into corner elbows and edge strips. |
| `buttons` | Round corner buttons. The strips' ends curve around them. |
| `mitred` | Corner pads with slanted shoulders, and strips cut on the same slant. |
| `organic` | Corner pads with S-curved shoulders, which the strips' ends follow. |
| `capsule` | Control Centre's parts: capsule sliders with the glyph at the low end, round toggles in the corners. |
| `fan` | Quarter-round corner pieces. The strips' ends are arcs about the same centre. |

They read well at the default sizes and grew heavy as soon as an edge or a corner was made large: a 20 mm edge is a slab of orange.

### Second round: muted

Eight styles in which a zone is part of the trackpad's own outline. Its solid part keeps one thickness at every size, so nothing grows heavy. At rest everything is grey, and the accent appears only on the zone a finger is on or the one that is marked.

| Style | What it draws |
|---|---|
| `rim` | The pad's own rim line swells along each zone and thins out between zones. |
| `bezel` | One thin band around the pad, cut by small gaps into corner elbows and edge strips. |
| `tabs` | The pad's outline grows a low ear outward where each zone is. Inside the pad there are only the symbols. |
| `tray` | Each zone is a shallow tray pressed into the pad, drawn at its true size with a hairline wall. |
| `knurl` | Fine ridges across the rim along each edge, which fill with the accent like a gauge. Corners are solid arcs. |
| `glow` | No shapes, only a faint light from the rim. While a strip is slid, the light is the gauge. |
| `bezel-knurl` | The bezel's band cut into even teeth, around the corners too. Teeth fill with the accent to the level. |
| `glow-knurl` | Fine ridges all the way round, with glow's light behind them. |

### What the app draws

`glow`. A zone is light from the rim, as far in as the zone reaches. While a strip is slid, its brightness and its reach are the level: dim and close to the rim at nothing, bright and wide at everything. In Settings a zone that is switched off shows as a dashed outline.

It adds no shapes to the pad: the rim itself lights up. The price is that the level is read from brightness alone, which is coarse, so the meter on screen carries the number.

### Where an icon sits

Every icon hangs from one line inside the rim, the keyline, by the edge of its own drawn part; in a corner by two edges. The drawn part is measured once per symbol, because SF Symbols are not square: play/pause is 1.5 times as wide as its size, a lock 0.7 times. Centred as squares, each kept a different gap to the band.

The keyline is `solid + clear + max(0, rim − solid − clear) × (1 − 1/√2)` from the rim, where `solid` is how far the style's solid part reaches in, `rim` the rim's radius and `clear` a quarter of the icon's size. That leaves an icon a quarter of its size from the band where the band's curve passes it in a corner, and half its size along the straight runs. A check in `--selftest --quiet` holds `bezel`, `bezel-knurl` and `glow-knurl` to the rule, for every symbol at three sizes.

### Known wrong or unfinished

- In `glow`, moving the sliders for edge width and corner size changes almost nothing in the drawing: a corner's light reaches as far as the corner is large, and a strip starts where the corner ends.
- `glow` is faint at rest in the dark appearance.
- Changes of outline are not animated.
- The fourteen styles that were not kept had one or two tuning rounds each and are unfinished in small ways. They stay in the source as a record and for comparison.

## The overlay

While a slide runs, a meter appears at the screen edge that matches the trackpad edge under the finger: right edge of the trackpad, right edge of the screen. A corner action shows a short label in the matching screen corner. Both are always dark with white text, because they float over whatever is on the screen. The number in the meter is drawn twice, white above the fill and dark inside it, so it stays readable as the level passes through it.

## The icon

The icon is the trackpad with its right edge lit, drawn in code by `Scripts/make-icon.swift`. The ridges on the lit edge are a knurl, the grip cut around a knob, which is where the name comes from.
