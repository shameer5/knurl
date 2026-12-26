# Knurl

A macOS menu-bar app. The edges of a MacBook trackpad are sliders, its corners are buttons, and taps on the case beside the trackpad run actions. A Swift package with no dependencies, built with the Xcode Command Line Tools alone. There is no Xcode project.

[docs/development.md](docs/development.md) has the developer tools and the release steps. [docs/how-it-works.md](docs/how-it-works.md) has every rule the recognizers follow. Read what the task needs and no more.

## Layout

| Folder | What it is |
|---|---|
| `Sources/KnurlCore` | The recognizers. Pure Swift, Foundation only, unit tested |
| `Sources/Knurl` | The app: input, system controls, UI, and the developer tools |
| `Tests/KnurlCoreTests` | Swift Testing suites for `KnurlCore` |
| `Scripts` | Test, build, package, icon, README pictures |
| `docs` | What the app does and why. Reference, not instructions |
| `Resources` | The app icon, the picture behind the disk image's window, and the one entitlement every build is signed with |

`dist/`, `.build/` and `notes/` are working folders and are not in the repository.

## Commands

```sh
swift build                    # debug build, developer tools included
./Scripts/test.sh              # unit tests. Plain `swift test` cannot find Swift Testing without Xcode
./Scripts/build-app.sh         # dist/Knurl.app. Fails if the binary holds one of thirteen strings only the developer tools carry
./Scripts/build-app.sh --dev   # dist/Knurl Dev.app
"dist/Knurl Dev.app/Contents/MacOS/Knurl" --selftest --quiet   # the checks that disturb nothing
```

## Rules that hold everywhere

- Developer tools live in `Sources/Knurl/Dev` behind `#if DEBUG` and never reach the release build.
- `KnurlCore` stays pure: no AppKit, no clocks of its own, no globals. A change in behaviour there comes with a test, written first.
- No dependencies.
- The network is used for one thing: the update check in `Sources/Knurl/App/Updater.swift`, one fixed question to GitHub that carries nothing about the Mac or its user. Nothing is downloaded, nothing is installed, and nothing else uses the network.
- A check never locks the screen, sends media keys, runs a real shortcut, toggles the real microphone, keeps motion sensor samples, sends an event to a media player, presses a seek key in an app, steps the seek bar of a real page, or asks GitHub. The update check takes its answer from whatever it is handed, and a test or a check hands it a made-up one.
- Opening Knurl asks every other copy to quit. Beside a copy somebody is using, run only `--snapshot`, `--glossary` and `--selftest --quiet`.
- Use the project's own words for things. They are in `Sources/Knurl/Dev/Glossary.swift`, and the dev build prints them as a page with `--glossary`.
- Thresholds were measured. Change one only with a measurement, and say which Mac it came from.
