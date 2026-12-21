# Knurl (the app)

Everything that touches the Mac: reading the trackpad and the motion sensor, changing levels, running actions, and the windows. Decisions about what a touch means are not made here; they come from `KnurlCore` as events.

## What is here

| Folder | Holds |
|---|---|
| `main.swift` | The launch flags. Everything but a plain launch is a developer tool |
| `App/` | `AppDelegate`, `GestureRouter` (events become effects), `SettingsStore`, `Catalog` (names and symbols of targets and actions), the menu bar item, the windows |
| `Input/` | `MultitouchBridge` (private MultitouchSupport), `ClickTap` (the event tap), `MotionSensor` and `PalmTaps` (taps on the case), `TouchFeed` (what the UI observes) |
| `System/` | `SystemLevels`, `Actions`, `Apps`, `Shortcuts`, `Haptics`, `Unlock`, and `Dynamic` (looking up private symbols by name) |
| `UI/` | `Theme`, `TrackpadView` and `PadStyle` (the trackpad drawing), `HUD` (meter and label), `Settings/`, `Onboarding/` (the tour) |
| `Dev/` | Developer tools, all behind `#if DEBUG`: the debug console, simulator, self-test, snapshots, touch recorder, motion probe, glossary, style sheets, README frames |

## Inputs

| Read | For |
|---|---|
| `docs/how-it-works.md` | The two paths, from input to effect |
| `docs/design.md` | Before changing anything that is drawn |
| `docs/unlock.md` | Before changing `System/Unlock.swift` |
| `docs/limitations.md` | What is already known not to work |

## Process

1. Find where the change belongs with the table above. A rule about touches belongs in `KnurlCore`, not here.
2. Private frameworks are reached only through `System/Dynamic.swift`, by symbol name, so a missing symbol switches one feature off and nothing else.
3. For anything drawn, render it before and after: `--snapshot <folder> <name prefix> --both`. Liquid Glass does not exist off screen; to see it, run the dev build with `--show settings`, `tour` or `meter`.
4. Run `./Scripts/test.sh`, then `--selftest --quiet` from a dev build.
5. Build the release app with `./Scripts/build-app.sh`. It fails if a developer tool reached the binary.

## Outputs

| A finished change leaves | Where |
|---|---|
| A snapshot spec for a new screen or state | `static var snapshots` beside the view |
| A self-test check for a new system control, one that puts back what it changed | `Dev/SelfTest.swift` |
| A glossary entry for a new thing a user can see or do | `Dev/Glossary.swift`, then `--glossary > docs/glossary.md` |
| A release build that still passes its own check | `./Scripts/build-app.sh` |

## Do not

- Put a developer tool, a journal or a probe anywhere but `Dev/`, or outside `#if DEBUG`.
- Store or log what the motion sensor reads, or which key was pressed.
- Type the password anywhere but the lock screen, or let the keychain ask a question there.
- Start a second copy of the app beside one that is in use. A new copy asks the others to quit.
- Add to the look that was picked. The app draws `glow`; the other fourteen styles are kept for comparison only.
