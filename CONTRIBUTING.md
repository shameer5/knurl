# Contributing

Bug reports, measurements from other Macs and small fixes are all welcome. Knurl has run on one Mac so far, so a report from yours is worth a lot even when nothing is wrong.

## Reporting a problem

Open an issue with the bug form. The things that make a report useful:

- The Mac model, the macOS version and the Knurl version (Settings, General).
- What you did, what you expected and what happened instead.
- For a gesture that misfired or was missed: a diagnostic report from the dev build. In its debug console, Status, "Copy diagnostic report" copies a text report and saves the last minute or so of touches to a file in `~/Library/Logs/Knurl`. Read both before you post them. They hold no password and no key you pressed. The report does list your Knurl settings, which name the apps and shortcuts your corners use, the player you picked for scrubbing and the apps you switched on for seek keys, and the last 200 lines of the log. Of scrubbing the log says when an edge did it, how many steps it made on a page's seek bar and which seek keys it pressed, and not in which app, what was on or where it stood. With taps beside the trackpad on, the log has a line for every knock the case took, and hard typing knocks it: the lines say when, not which keys.

Anything that touches the password or the lock screen goes through [SECURITY.md](SECURITY.md), not a public issue.

## Building

```sh
./Scripts/test.sh              # unit tests
./Scripts/build-app.sh --dev   # dist/Knurl Dev.app, with the debug console
```

[Development](docs/development.md) has the rest: the developer tools, signing, and how the pictures in the README are made.

## Changing things

- **Recognizers live in `KnurlCore`** and stay pure: frames and timestamps in, events out, Foundation only. A change in behaviour there comes with a test in `Tests/KnurlCoreTests`, written first and seen to fail.
- **Developer tools stay out of the product.** Anything for developers goes in `Sources/Knurl/Dev` behind `#if DEBUG`. The release build searches its binary for thirteen strings that only those tools carry, and fails if it finds one. That search is a second look and no proof: it looks for nothing else, and an optimized build keeps a short string inside its code, where the search does not see it. `--glass-pad`, one of the thirteen, got through with its `#if DEBUG` removed. What keeps a tool out is the `#if DEBUG`.
- **A check never disturbs the Mac it runs on.** No locking the screen, no media keys, no real shortcuts, no toggling the real microphone, nothing from the motion sensor kept on disk, no event to a media player, no seek key, no step on a seek bar and no question about the keyboard or a page to another app, and no question to GitHub.
- **No dependencies, and one use of the network.** The update check asks GitHub one fixed question, and nothing else may use the network. The code that fetches the answer is handed in, so a test or a check hands in a made-up answer.
- **Thresholds come from measurements.** If you change one, say what you measured and on which Mac. `--listen`, `--replay` and `--motion` in the dev build are there for that.
- **Comments say why,** not what. Match the code around your change.
- **A shortcut taken on purpose is marked.** A comment that starts `ponytail:` names a deliberate simplification: where the simple way stops being enough, and what to do then.

## Pull requests

Keep one pull request to one change. Say what you tried by hand and on which Mac, since the automated checks cannot feel a trackpad. Run `./Scripts/test.sh` and `--selftest --quiet` before you open it. GitHub then runs the unit tests and builds the release app on a macOS 26 runner; it does not run the self-test.
