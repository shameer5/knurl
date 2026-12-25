# Development

Knurl is a Swift package with no dependencies. The Xcode Command Line Tools (`xcode-select --install`) with Swift 5.10 or newer are enough: there is no Xcode project, and Xcode itself is not needed.

`Sources/KnurlCore` decides what a touch or a knock means. It is pure Swift on Foundation alone, so it is tested with made-up input and no trackpad. `Sources/Knurl` is everything that touches the Mac: `Input/` reads the trackpad and the motion sensor, `System/` changes levels, moves media players, presses seek keys and runs actions, `UI/` holds the windows and the trackpad drawing, `App/` ties them together, and `Dev/` holds the developer tools. `App/Updater.swift` is the only code that uses the network: it asks GitHub for the newest version's number, and what the answer means is decided in `KnurlCore`. Private frameworks are reached only through `System/Dynamic.swift`, by symbol name, so a missing symbol switches one feature off and nothing else.

## Build and run

```sh
./Scripts/test.sh              # the recognizers' unit tests
./Scripts/build-app.sh         # release build:  dist/Knurl.app
./Scripts/build-app.sh --dev   # debug build with the developer tools:  dist/Knurl Dev.app
SIGN_ID=- ./Scripts/make-dmg.sh   # disk image, ad-hoc signed:  dist/Knurl-<version>.dmg. Builds the app itself, and stops if one is in dist
```

The scripts can be run from any directory. Start the app with `open dist/Knurl.app`. It has no Dock icon: look for the trackpad glyph in the menu bar.

- The version comes from the `VERSION` file. The bundle identifier defaults to `com.shameer.knurl`; set `BUNDLE_ID` to change it. `make-dmg.sh` takes neither on trust: a release carries `com.shameer.knurl` whatever the shell says, and the script stops unless the `VERSION` file holds, on its one line, a version that the update check can read.
- The dev build is a separate app with its own bundle identifier (`<bundle id>.dev`), so its settings and permissions stay apart from the release app.
- `./Scripts/build-app.sh --universal` builds arm64 and x86_64 separately and joins them with `lipo`. The default is the architecture of the Mac you build on. The x86_64 half has not been run on an Intel Mac.
- The release build searches its binary for twelve strings that only the developer tools carry, and fails if it finds one. `Scripts/build-app.sh` lists them.
- The icon is drawn in code. `swift Scripts/make-icon.swift` rewrites `Resources/AppIcon.icns`.
- The picture behind the disk image's window is drawn in code as well. `swift Scripts/make-dmg-background.swift` rewrites `Resources/dmg-background.png` and its `@2x` twin. The window's size and the places of the two icons over the picture are in `Scripts/dmg-window.swift`, which writes them into the image without opening Finder.
- `swift test` on its own cannot find Swift Testing when only the Command Line Tools are installed. `Scripts/test.sh` points it at the copy inside them.
- The same tests, and the release build with its check for developer tools, run on GitHub for every pull request and every push to `main` that touches code: `.github/workflows/tests.yml`, on a macOS 26 runner. Pages alone start no run.

## Developer tools

These exist only in dev builds, compiled behind `#if DEBUG`. Most of their code is in `Sources/Knurl/Dev`. The rest sits beside the code it works on, among it the switches that start the tools: they are read in `main.swift`, and a few where they act, such as `--show` in `App/AppDelegate.swift`. The release build fails if it finds one of the tools' twelve strings in its binary.

- **Debug console.** A window that opens at launch and from the menu bar item: what the trackpad reports, what the recognizer decided, and every output on a button.
- **Gesture simulator.** Scripted fingers that run through the recognizer and the real router, so everything after the trackpad can be exercised without touching it.
- **Self-test.** `--selftest` plays scripted gestures and checks that volume, brightness and the keyboard backlight actually move, then puts them back. It also checks that the microphone's mute switch can be written (it writes back the value it read) and that the system calls for monitor control are there. It opens Calculator through Open App, hides it, brings it back and quits it, then puts the app that was in front back in front; that part is skipped if Calculator is already open. And it opens the motion sensor, counts its reports, and listens again without switching it on to confirm it was left off. Last come the checks that disturb nothing, which `--selftest --quiet` runs alone: that no icon of the trackpad drawing crowds its band; that the drawing is told when a corner is armed, fires and goes dark again, that nothing is lit while no window shows it, that with Reduce Motion a bloom only fades, and, measured in a picture drawn off screen, that no light of a bloom falls past the drawing's outline; the update check against made-up answers and against a network that gives none, with GitHub never asked, that it asks once in a day however often Knurl is opened, and the dot it puts on the menu bar icon; that the media players are asked and told with the events AppleScript would send, that the scripting dictionary of each one on this Mac still has every property Knurl uses, and that whole slides move a made-up player inside the self-test's own process, with nothing sent to a real one and nothing that could make macOS ask; that what has the keyboard is read as it is from things made up in the self-test's own process, that whole slides press an app's seek keys where they may and nowhere else, on a made-up keyboard, and that Settings lists the apps on this Mac that take them; which copies a newly opened Knurl asks to quit; that the diagnostic report names its recording from the home folder; the overlay in front of a lock screen, with an empty window standing in for the lock screen and nothing drawn that can be seen: where macOS puts it, that it takes no click and no key, that what belongs at the middle of the bottom edge sits 180 points up, that a label which is not for the lock screen stays behind it and that nothing else is drawn there either, that it goes when macOS says that the Mac was unlocked, that another account has the screen or that the display went dark, that it comes back with the light and does not after a sleep, that it goes by its own limit, and that all is as before where macOS refuses it the space; that the Mac reads as unlocked with this user at its screen, and that the lock screen's own process is told from an app in front; that a try which left the Mac locked still counts after Knurl is opened again, and no longer once the Mac has been seen unlocked, and that a try which typed nothing spends nothing; that no sleep of the Mac is counted over a moment awake; which actions may run at the lock screen; the keychain with a made-up word, both as this build's own item and as one that another program saved; that the first is left alone and the second removed, with unlocking switched off; that Settings still says so after Knurl is opened again, and no longer once unlocking is on; that nothing is removed or said with no password saved or with unlocking off; what Settings finds in the way of a password that this build saved, of one that another program saved and of none at all, and that its words for a locked keychain do not ask for the password again; that a password for a user this Mac does not have cannot be checked, and that the Mac has this user's record to check one against; which typed passwords are saved, with made-up answers standing in for the Mac's; and what the sheet that takes one tells VoiceOver, which is written down there and not said. Run it with the Mac unlocked: on a locked Mac two of them fail, as they should.
- **Snapshots.** `--snapshot` renders the app's views to PNG files without showing a window.
- **Touch recording and replay.** The dev build keeps the last minute or so of touches. "Copy diagnostic report" in the console saves them to `~/Library/Logs/Knurl`, and `--replay <file>` plays a saved recording through a fresh recognizer and prints every decision with its reason. This is how a misfire gets reproduced and how a threshold change gets checked against real touches.
- **Listen mode.** `--listen <seconds>` watches the real trackpad and prints what the recognizer would do, without doing any of it: no level changes, no action runs. Leave it running during ordinary work to count false triggers.
- **Motion probe.** `--motion <seconds>` switches the motion sensor on and prints its rate, gaps, noise, processor cost, every knock and every tap. `--csv <file>` also saves the raw samples, `--motion --replay <file>` runs a saved file through the detector, and `--passive` listens without switching the sensor on, which is how to tell whether something else has it on.
- **Tap journal.** Every tap, and every run of two or more knocks that was turned down, gets a line in `~/Library/Logs/Knurl/palm-taps-journal.txt`: the time, the strengths, how sharply each knock turned the case and how alike neighbours were, and the reason. It also says what a tap led to, when the sensor went on and off, and every step of an unlock with the reason it stopped: one try at a lock screen, where no console can be read, is enough to see which step refused. The password is never written. That one typed into Settings was accepted or refused is, with the Mac's number for the refusal. No samples, and no single knocks, which would be a record of every key press. Typing shows all the same: keys pressed hard are heard as knocks, and a run of them gets a line with its time, turned down because keys were being pressed or because they came too fast. It is what the tap rules get tuned on. Delete it whenever you like.
- **Overlay journal.** Each time the level meter or a toast shows, Knurl writes down whether macOS said it could be seen: a line in `~/Library/Logs/Knurl/overlay-journal.txt`, with nothing about what was on the screen. It exists because of a macOS habit that made the overlay vanish over full-screen apps: when a full-screen space closes while the overlay's window is hidden, the window is left on one space and never returns to the spaces that were already there. Knurl checks for that each time it shows the overlay and makes a new window on the spot. `--selftest --overlay` does the whole thing for real: it shows a toast, puts two windows of its own into full screen, closes one, and checks that the toast still shows over the other. It takes about fifteen seconds and switches spaces, so run it when you are not in the middle of something. At a lock screen no console can be read, so there the journal keeps more. Each overlay asked for while the Mac is locked gets lines that begin "lock screen overlay:", when it was asked for, 0.4 and 0.8 s after it came in front, when the display went dark or lit up under it, and when something other than its own end took it away: whether the display was lit, where the overlay went, what the window server's calls returned, and what macOS said of its window (its space and that space's level, its own level, whether it can be seen, and its place from the front beside the lock screen's). While the Mac is locked it also keeps every touch that came down in an edge or a corner, with why it became no slide where the recognizer gives a reason, and where a slide began and ended. No self-test writes in this journal or in the tap journal.
- **Players.** `--players` says of each media player on this Mac whether it is open and whether Knurl may control it, and what one that is connected answers, word for word and as Knurl reads it. It changes nothing. `--nudge [player]` sends the playhead back five seconds and forward again and reads it after each, which can be heard. macOS lets an app control a player, not a program started in a terminal, so open them like an app, as below. What they find is in `~/Library/Logs/Knurl/players.txt` too: how long the track is and where it stood, so it is not a file to post. The diagnostic report does not hold it, and the log says when an edge scrubbed and never which player it was. They leave a running copy of Knurl alone.
- **What has the keyboard.** `--focus [seconds]` watches the app in front for a minute, or for as long as it is told, and writes down every change in what it says has the keyboard, if it is one of the apps with seek keys: the kinds of things and nothing else, the names under which it keeps the display lit, and whether a slide would press a key. It presses none. Asking is what makes a browser describe its pages, so what it finds is what a slide finds. It is in `~/Library/Logs/Knurl/focus.txt` too. Open it like the one before, which gives it the dev build's Accessibility access. No check runs it.
- **Trying a look.** `--glass-pad` puts the trackpad drawing on Liquid Glass. The app draws the trackpad's zones as `glow`; `--pad-style <name>` draws them in one of the fourteen other styles that were tried, and `--snapshot <folder> pad-` renders them side by side.
- **Glossary.** The project's vocabulary, and the measurements behind the rules for taps, are in `Sources/Knurl/Dev/Glossary.swift`. The debug console shows them, and `--glossary` prints them as Markdown.
- **Pretending an update.** `--pretend-update 0.2.0` starts the app with every update check answered by that version, so the menu row, the dot on the icon and the button in Settings can be seen as they will be when it is out. GitHub is not asked, and nothing is saved.
- **One thing at a time.** `--show settings`, `tour`, `fit`, `taps`, `console` or `meter` starts the app with only that on screen, for looking at a design change. `fit` is the tour opened at its hand-fitting page, `taps` at its page for taps beside the trackpad.

```sh
DEV="dist/Knurl Dev.app/Contents/MacOS/Knurl"
"$DEV" --selftest                         # moves volume, brightness and backlight a little, then restores them; switches spaces
"$DEV" --selftest --quiet                 # only the checks that disturb nothing
"$DEV" --selftest --overlay               # only the overlay: three toasts, and a test window in full screen
"$DEV" --selftest --tour                  # only the tour's page for taps: opens it for a few seconds, runs nothing
"$DEV" --snapshot /tmp/knurl-shots hud    # optional name prefixes; --light or --both for appearance
"$DEV" --listen 60                        # dry run on real touches; saves them for --replay
"$DEV" --replay ~/Library/Logs/Knurl/touches-<date>.txt
"$DEV" --glossary > /tmp/knurl-glossary.md # the vocabulary and the measurements, as Markdown
"$DEV" --motion 10                        # ten seconds of the motion sensor: rate, noise, knocks, taps
open -W -n "dist/Knurl Dev.app" --args --players; cat ~/Library/Logs/Knurl/players.txt          # what the players answer
open -W -n "dist/Knurl Dev.app" --args --nudge spotify; cat ~/Library/Logs/Knurl/players.txt    # back five seconds and forward again
open -W -n "dist/Knurl Dev.app" --args --focus 60; cat ~/Library/Logs/Knurl/focus.txt           # what has the keyboard in a browser, while you click about in it
open "dist/Knurl Dev.app" --args --show meter   # the level meter, left up until the next slide ends
open "dist/Knurl Dev.app" --args --pretend-update 0.2.0   # as if 0.2.0 were out; GitHub is not asked
```

A copy of Knurl that is opened asks every other copy to quit, because two would handle every gesture twice. `--snapshot`, `--glossary` and `--selftest --quiet` are safe beside a running copy. The full `--selftest` stops the motion sensor, which a running copy shares.

## Keeping permissions across rebuilds

macOS ties the Accessibility permission to the app's code signature. A build of your own is ad-hoc signed unless your keychain holds a certificate for it, and an ad-hoc signature changes with every build. After a rebuild System Settings can still show Knurl switched on while the new build has no access, and then there is nothing left to switch on. **Grant access** in Knurl's settings clears that old entry and asks again, so nothing has to be removed by hand. The permission to control a media player goes by the signature too, so after an ad-hoc rebuild players are expected to need connecting again, which has not been tried. That is done in Settings, Gestures, with an edge set to the playback position.

A certificate of your own ends that for Accessibility, because every build then counts as the same app:

1. Open Keychain Access. In the menu bar choose Keychain Access, Certificate Assistant, Create a Certificate.
2. Name it `Knurl Signing`, exactly. Set Identity Type to Self Signed Root and Certificate Type to Code Signing. Click Create.
3. Build as usual. The script finds the certificate by its name. The first time, macOS asks whether `codesign` may use the new key: choose Always Allow. If nobody answers within 45 seconds the build is signed ad-hoc as before.
4. Grant accessibility once more. From then on it survives rebuilds.

The password behind unlocking with a tap does not survive a rebuild even so. On 24 December 2026, on a MacBook Air (13-inch, M4) with macOS 26.5, a rebuild signed with the same certificate was refused the item an earlier build had saved, without a question. A build that opens with unlocking on removes a password it is refused, and switches unlocking off: after a rebuild, switch it on again and type the password in. Going back to the earlier build does not bring the password back. Whether a connected player stays connected has not been tried.

Keychain Access marks such a certificate as not trusted. Leave it so: signing does not need it trusted.

Releases from 0.2.0 on are signed with a certificate of that same name, which only the maintainer holds. One that you make gives your builds one identity on your Mac. It does not make them the released app: macOS goes by the certificate and not by its name, so as far as permissions go a build of yours and a release are two apps, even under one bundle identifier.

`SIGN_ID` names any other identity. With it the script also asks for a secure timestamp, which needs a network connection.

Every build is signed with the hardened runtime, whatever the identity, and the script stops if the signature comes out without it. Without it another program could start Knurl with code of its own inside, and that code would read the saved unlock password as Knurl does, with no question from the keychain. Under it Knurl needs one entitlement, `com.apple.security.automation.apple-events` in `Resources/Knurl.entitlements`: Apple gives it as what lets an app ask whether it may control another. The script stops as well if the signature comes out with any other entitlement or with none. Nothing else in Knurl needs one, since the frameworks it loads are Apple's own.

The app and the dev build are two apps to macOS, with their own settings and permissions.

## The pictures in the README

Every picture in `docs/images` is drawn by the app's own views, so none of them can drift from what the app shows.

```sh
swift build
python3 Scripts/readme-images.py .build/debug/Knurl
```

The script needs Pillow (`pip install pillow`). It renders the views off screen with `--snapshot`, rounds their corners and puts the frames of the slide at the top of the README together. Off screen there is no Liquid Glass, so the pictures show the meter, the labels and the buttons in their plain form, the one macOS 14 and 15 get. The frames are in `Sources/Knurl/Dev/ReadmeShots.swift`.

## Releasing

1. Set the new version in `VERSION` and add its section to [CHANGELOG.md](../CHANGELOG.md).
2. Change the file name in the README's Install section to match.
3. Run `./Scripts/test.sh`, and `--selftest --quiet` from a dev build.
4. From a clean clone, run `./Scripts/make-dmg.sh`. It builds the release app and signs it with the release certificate, which it knows by the hash of its public part and not by its name. If the keychain does not hold that certificate it stops before it builds. If the app comes out signed with anything else it removes the app and stops. Either way no image is left under the release's file name: one from an earlier run is removed first, and the script says so. `SIGN_ID=- ./Scripts/make-dmg.sh` packs an ad-hoc image, for a fork or for trying the script, and its last lines say that it is no release. It packs only the app it has just built: if one is already in `dist`, it stops and packs nothing. It then mounts the finished image where Finder does not show it and reads it back: what is on it, that the app and the picture are file for file the ones it made, that the window's look is the one it wrote, and that the system finds the picture from that look. However the run ends, by a check, a step that fails or an interrupt, an image that was not read back to the end is removed. While another volume named Knurl is mounted, an earlier image for one, the system is led to the picture on that one; the script says so and packs. The script ends by naming the app's identifier, how it is signed, and the tag to use. Only an image whose run ended with `the release certificate` in that line is a release: an ad-hoc one has the same file name.
5. Tag the commit `v<version>` and attach `dist/Knurl-<version>.dmg` to a GitHub release with that section of the changelog as its notes. Links in the changelog are written out in full for that: in a release's notes GitHub resolves none that are relative.

Every installed copy reads that tag to learn whether it is behind, so the tag has to be the version: `v0.2.0` or `0.2.0`. Publish a beta as a pre-release. GitHub then leaves it out of the latest release, and Knurl would not offer a version with a hyphen in its name anyway.

The disk image is for the architecture of the Mac that built it, or for both with `./Scripts/make-dmg.sh --universal`, and it is not notarized.

The release certificate's key is in the maintainer's keychain and in no repository. Whoever holds that key can sign an app that macOS takes for Knurl, with the permissions Knurl was given. Keep one copy of it somewhere else, under a password of its own: in Keychain Access, My Certificates, select the certificate and choose Export. If the key is lost, or somebody else may have it, a new certificate has to be made and its hash written into `Scripts/make-dmg.sh` and `SECURITY.md`, and to macOS the next release is a new app once more.
