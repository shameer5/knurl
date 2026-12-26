# Design

## The look

The interface is built from the system's own controls, so it follows the Mac it runs on: light or dark and, on macOS 26, Liquid Glass. The accent is the system's own Orange, which Knurl asks for when it starts and for itself only. The Mac's accent in System Settings is not touched.

- **Glass is kept for what floats or is pressed,** as Apple's guidelines ask: the level meter, the corner label, the Settings toolbar, sheets and buttons. Text and settings sit in the system's own grouped forms and group boxes, in the system's text styles.
- **The trackpad drawing is content,** so it sits on a raised system fill. On glass it read as an empty outline over a dark window; `--glass-pad` shows that version in the dev build.
- **Drawn by hand,** because the system has no part for them: the trackpad drawing and the small diagrams beside each row, the dots under the tour, and the tour's large titles.
- **Settings** is a grouped form of pop-up menus, sliders and switches beside a live drawing of the trackpad. Clicking an edge or a corner on the drawing opens a menu of what it can do.
- **On macOS 14 and 15** a blur and the bordered buttons stand in for the glass. The pictures in this repository are drawn off screen, where there is no glass either, so they show that plain form. The app itself has not been run on those systems.

## The trackpad drawing

The drawing has to show eight zones, four edges and four corners, at whatever sizes the settings give them, without looking like a diagram. So it adds no shapes to the pad: the rim itself lights up. A zone is light from the rim, as far in as the zone reaches. While a strip is slid, its brightness and its reach are the level: dim and close to the rim at nothing, bright and wide at everything. In Settings a zone that is switched off shows as a dashed outline.

A corner that is tapped lights up as it does on Knurl's website, with the website's numbers. The light is the accent, full in the pad's corner and out at 1.7 times the corner's side. The first tap of a double tap shows it at 60 % until a second would no longer count. The tap that fires the corner sets off a bloom: it swells by a tenth, settles, and is gone after a second and a half, while the icon turns white and goes back to grey by way of the accent. None of it falls past the rim, and that is the one thing done differently from the website, where part of a bloom does. With Reduce Motion it keeps its size and only fades.

The price is that the level is read from brightness alone, which is coarse, so the meter on screen carries the number.

In the source this style is `glow`. `Sources/Knurl/UI/PadStyle.swift` also holds fourteen others that were tried, and the dev build draws any of them with `--pad-style <name>`.

### Where an icon sits

Every icon hangs from one line inside the rim, the keyline, by the edge of its own drawn part; in a corner by two edges. The drawn part is measured once per symbol, because SF Symbols are not square: play/pause is 1.5 times as wide as its size, a lock 0.7 times. Centred as squares, each kept a different gap to the band.

The keyline is `solid + clear + max(0, rim − solid − clear) × (1 − 1/√2)` from the rim, where `solid` is how far the style's solid part reaches in, `rim` the rim's radius and `clear` a quarter of the icon's size. That leaves an icon a quarter of its size from the band where the band's curve passes it in a corner, and half its size along the straight runs. A check in `--selftest --quiet` holds `bezel`, `bezel-knurl` and `glow-knurl` to the rule, for every symbol at three sizes.

### Known wrong or unfinished

- In `glow`, moving the sliders for edge width and corner size changes almost nothing in the drawing: a corner's light reaches as far as the corner is large, and a strip starts where the corner ends.
- `glow` is faint at rest in the dark appearance.
- Changes of outline are not animated.
- The fourteen styles that were not kept had one or two tuning rounds each and are unfinished in small ways. They stay in the source as a record and for comparison. The seven that draw a corner as a solid key do not light it when it is tapped.

## The overlay

While a slide runs, a meter appears at the screen edge that matches the trackpad edge under the finger: right edge of the trackpad, right edge of the screen. A corner action shows a short label in the matching screen corner. Both are always dark with white text, because they float over whatever is on the screen. The number in the meter is drawn twice, white above the fill and dark inside it, so it stays readable as the level passes through it.

At the lock screen both are drawn the same way, but for a player's mark, which a meter never carries there. What belongs at the middle of the bottom edge sits higher there, to clear the account's picture and the password field.

On an edge set to the playback position the fill is the place in the track, and two times stand where the number was: how far it has got, and smaller under it how long the track is. An upright meter is wider for a track of an hour or more, because its times are.

While a player is moved, its mark stands where the edge's symbol would, and says which player it is. A browser's mark stands there in the same way while the seek bar of a page in it is stepped. Since macOS 26 every icon stands on a tile, and the mark of such an icon is round: where the icon is a round sign alone on a plain tile, as Spotify's is, the sign is shown by itself, and any other keeps its tile, cut round. An icon on no tile, as an icon could be before macOS 26, is shown as it is. The mark is twenty points wide and sits in the middle of the meter's round end, with the same room around it on three sides. Knurl carries no app's picture: the mark is cut from the icon that macOS has for the app on that Mac, and a player whose app is not found there gets the edge's symbol. So does every player at the lock screen, where whoever stands at the Mac is not told which one it is. VoiceOver is told the player's name where the mark shows.

When there is nothing to scrub, a label at that edge says why, in the form of a corner's. A video that is moved by its app's own keys has no place that Knurl could show, so there the label counts what was pressed, and stays for as long as the finger is down.

## The icon

The icon is the trackpad with its right edge lit, drawn in code by `Scripts/make-icon.swift`. The ridges on the lit edge are a knurl, the grip cut around a knob, which is where the name comes from.
