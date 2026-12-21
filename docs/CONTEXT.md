# docs

What the app does and why, for people. Nothing here is an instruction to a tool; the instructions are the `CONTEXT.md` files.

## What is here

| File | Holds |
|---|---|
| `how-it-works.md` | The path of a touch and of a tap, and every rule that keeps a gesture from firing by accident |
| `unlock.md` | Unlocking with a tap: what it costs, how the password is guarded, what is unproven |
| `design.md` | The look, the fifteen styles that were tried, where an icon sits |
| `development.md` | Building, the developer tools, signing, README pictures, releasing |
| `limitations.md` | Known limits, what has never been run for real, what was never measured |
| `glossary.md` | The project's vocabulary and the measurements. Generated |
| `images/` | The pictures the README and these pages show. Generated |

The README at the top of the repository is the landing page. It says each thing once, briefly, and links here for the rest.

## Inputs

| Read | For |
|---|---|
| The source the page describes | A page says only what the code does. Check before you write |
| `glossary.md` | The word for each thing. Use it; do not coin another |

## Process

1. Change the page that owns the fact, and only that page. The README links; it does not repeat.
2. A claim that something works names how it was checked. If it was not, the claim goes under "Never run for real" or "Used by hand, never measured" in `limitations.md`.
3. Do not edit `glossary.md` or anything in `images/` by hand:
   - Glossary: edit `Sources/Knurl/Dev/Glossary.swift`, then `"dist/Knurl Dev.app/Contents/MacOS/Knurl" --glossary > docs/glossary.md`.
   - Pictures: `swift build && python3 Scripts/readme-images.py .build/debug/Knurl`.
4. Follow every relative link and picture you touched.

## Outputs

| A finished change leaves | Where |
|---|---|
| One page changed per fact | `docs/` |
| Links and pictures that resolve | Checked by opening them |
| Generated files written by their tools | `glossary.md`, `images/` |

## Do not

- Write in the README what belongs on a page here.
- Put working notes, comparison sheets or anything quoted from a conversation in this folder. Those stay in `notes/`, outside the repository.
