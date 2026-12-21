# Where to go

One row per kind of task. Open the folder's `CONTEXT.md` first; it lists what to read, the steps and what a finished change leaves behind.

| Task | Go to | Then read |
|---|---|---|
| A gesture fires when it should not, or is missed | `Sources/KnurlCore` | `docs/how-it-works.md`, "What keeps it from firing by accident" |
| A new rule, threshold or recognizer | `Sources/KnurlCore` | The tests for the type you are changing |
| Taps beside the trackpad | `Sources/KnurlCore` (`PalmTap.swift`), then `Sources/Knurl` (`Input/PalmTaps.swift`) | `docs/glossary.md`, "What the motion sensor says" |
| A new action for a corner or a tap | `Sources/KnurlCore` (`Models.swift`), then `Sources/Knurl` (`System/Actions.swift`, `App/Catalog.swift`) | `Sources/Knurl/CONTEXT.md` |
| Volume, brightness, keyboard backlight, monitors | `Sources/Knurl` (`System/SystemLevels.swift`) | `docs/limitations.md` |
| Unlocking with a tap | `Sources/Knurl` (`System/Unlock.swift`) | `docs/unlock.md`, all of it, before changing a line |
| Settings, the tour, the overlay, the trackpad drawing | `Sources/Knurl` (`UI/`) | `docs/design.md` |
| A developer tool, a self-test check, a snapshot | `Sources/Knurl` (`Dev/`) | `docs/development.md`, "Developer tools" |
| Building, signing, packaging, releasing | `Scripts` | `docs/development.md` |
| The README, its pictures, any page under `docs` | `docs` | `docs/CONTEXT.md` |

## Layers

The layout follows the Interpretable Context Methodology, cut down to what a Swift package needs: context in layers, so a task loads only what it uses.

| Layer | File | Answers | Loaded |
|---|---|---|---|
| 0 | `CLAUDE.md` | Where am I? | Always |
| 1 | `CONTEXT.md` (this file) | Where do I go? | At the start of a task |
| 2 | `<folder>/CONTEXT.md` | What do I do here? | On entering the folder |
| 3 | `docs/` | Why is it this way? | When a row above points there |
| 4 | `dist/`, `.build/`, `notes/` | What did the last run leave? | Never by default. Not in the repository |

The folders keep the names SwiftPM requires. The work here branches, so there are no numbered stages.
