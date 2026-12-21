# KnurlCore

The recognizers: everything that decides what a touch or a knock means. Pure Swift on Foundation alone, so it is tested with made-up input and no trackpad.

## What is here

| File | Holds |
|---|---|
| `TouchFrame.swift` | `RawTouch` and `TouchFrame`: one report from the trackpad, exactly as it arrives |
| `Models.swift` | `KnurlSettings` and its defaults, and what a setting can hold: `PadEdge`, `PadCorner`, `EdgeTarget`, `SlideMode`, `CornerAction`, `KeyCombo`, `ActionSlot` |
| `GestureEngine.swift` | `PadGeometry`, `EngineConfig` and `GestureEngine`: frames and timestamps in, `EngineEvent`s out |
| `TickGate.swift` | When a slide ticks: every tenth, and at both ends |
| `HandFit.swift` | `StrokeWatcher` and `HandFit`: three edge slides become an edge width and a palm cut-off |
| `PalmTap.swift` | The motion path: `MotionPairer`, `KnockDetector`, `PalmTapRecognizer`; `TapFit`, which fits the bar to a person's taps; `RepeatGuard`, which keeps one gesture to one action |
| `DDCMessage.swift` | The bytes a monitor is sent, and how its answer is checked |

## Inputs

| Read | For |
|---|---|
| `docs/how-it-works.md`, "What keeps it from firing by accident" | The rules as promised to users. Code and page must agree |
| `docs/glossary.md`, "What the motion sensor says" | The measurement behind each number in `PalmTap.swift` |
| `Tests/KnurlCoreTests`, the suite for the type you are changing | What already holds |

## Process

1. Write the test first, in `Tests/KnurlCoreTests`, with `FakePad` or the made-up knocks already there. Run `./Scripts/test.sh` and watch it fail for the reason you expect.
2. Make it pass with the smallest change. Time comes in as a parameter. Nothing here reads a clock, a default or a global.
3. Run the whole suite, not just your test.
4. If a rule or a number that users were told about changed, change `docs/how-it-works.md` and the glossary entry with it.

## Outputs

| A finished change leaves | Where |
|---|---|
| A test that failed before it | `Tests/KnurlCoreTests` |
| A green run of `./Scripts/test.sh` | 147 tests in 25 suites when this was written |
| Rules and numbers in the docs that match the code | `docs/how-it-works.md`, `Sources/Knurl/Dev/Glossary.swift` |

## Do not

- Import AppKit, SwiftUI or IOKit.
- Change a threshold without a measurement. `--listen`, `--replay` and `--motion` in the dev build are how to get one.
- Bring back telling left taps from right ones. It was built, measured and dropped: the sensor reads when a knock came to a millisecond, and which side it came from hardly at all.
