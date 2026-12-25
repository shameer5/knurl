# Changelog

What changed in each version of Knurl. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- **An update check.** Once a day Knurl asks GitHub for the number of its newest version. The menu bar icon's menu has a row that reads Up to Date, or Update Available with the new number, and the icon carries a dot while an update waits. Settings shows a button under the trackpad drawing, and General has an Updates section with a switch that turns the daily check off. With no network a check you ask for gives up after five seconds, and the daily one waits up to two minutes for the network to come back. Updating is still done by hand: Knurl opens the release page and installs nothing.
- **The unlock password is checked before it is kept.** Settings asks this Mac whether the login password is right before keeping it, and keeps none that the Mac refuses. A slip used to show only at the lock screen, as a wrong password typed there twice.
- **A glyph beside the password field** shows the letters in place of the dots, and hides them again. It is drawn like the glyphs beside each row in Settings.
- **The disk image carries a window of its own.** A picture lies behind the two icons: Knurl sits across from a lit corner that holds the link to Applications, and a streak runs from one to the other. It used to open as a plain folder.
- **A tapped corner lights up on the trackpad drawing,** in Settings and in the tour. The first tap of a double tap shows as a faint light in its corner for as long as a second one would count. The tap that fires the corner sets off a bloom that swells and fades. None of the light falls past the trackpad's outline. With Reduce Motion it only fades.
- **The overlay at the lock screen.** An edge slide is not held back there, and mute, play or pause, next and previous track run there too, but the level meter and the labels stayed behind the lock screen. They are drawn in front of it now, and nothing else of Knurl's is. A label there also says why an action could not run. They take no clicks and no keys, and go when the Mac is unlocked or its display goes dark. This needs one more private framework, SkyLight, and where macOS will not have it the overlay stays behind the lock screen as before. On one MacBook Air (13-inch, M4) with macOS 26.5.2 the overlay's window was in front of the lock screen by macOS's own account. Nobody has looked at the meter or a label there yet.

### Changed

- **Knurl uses the network now, for that one question.** 0.1.0 had no network code at all. The question holds nothing about you, your Mac or the version you run. [Permissions and privacy](https://github.com/shameer5/knurl#permissions-and-privacy) says what is sent and what is kept.
- **A copy of 0.1.0 cannot hear about this.** It has no update check, so the first version with one has to be fetched by hand.
- **Releases are signed with the project's own certificate.** 0.1.0 was ad-hoc signed, and no two ad-hoc builds are the same app to macOS. From this version on every release carries one signature, so that macOS takes the next version for the same app and keeps its Accessibility permission. A stand-in app signed the same way kept its permission across a rebuild. Nobody has updated from one signed release to the next yet. The certificate is self-signed and not one of Apple's, and the disk image is still not notarized. macOS's own assessment rejects a signed copy as it rejects an ad-hoc one, so expect Gatekeeper to block the first open as before; nobody has downloaded a signed release yet. An update still asks for the unlock password again. [Security](https://github.com/shameer5/knurl/blob/main/SECURITY.md) has the test that tells a copy signed with the certificate from any other.
- **After updating from 0.1.0, macOS takes Knurl for a new app,** because this version's signature is not that one's. Expect Gatekeeper to ask as it did the first time. Accessibility has to be granted again (Settings, General, **Grant access** clears the old entry and asks afresh), and unlocking with a tap is off until it is switched on again, which asks for the password. [Updating](https://github.com/shameer5/knurl#updating) has the steps.
- **An unlock password that this copy of Knurl cannot read is removed.** Without a question the keychain gives the password only to the copy that saved it, so an update left the old one there, unreadable and unused, until unlocking was switched off. Knurl now removes it, switches unlocking off, and says so in Settings under the switch. It looks when it opens with unlocking on, and when three taps at the lock screen find a password it cannot read. A copy of 0.1.0, or an earlier build, that saved a password leaves it behind: the first start of this version removes it, and Settings asks for it again. While the keychain is locked none is removed, because a locked keychain refuses this copy's own password too.
- **Knurl listens for the tap that unlocks after the lock screen has gone dark.** The display goes dark about five seconds after the Mac is locked, and the motion sensor went off with it, so a key had to be touched before tapping. With unlocking on, Knurl now listens for two minutes after the display goes dark at the lock screen, for the tap that unlocks and for nothing else. It wakes the display and types once the display is lit. A Mac that says it is going to sleep is not listened to from that moment. It has unlocked one Mac from a dark lock screen, three times, on 24 December 2026.

### Fixed

- **A display that Knurl lit to unlock is handed back when the try is over.** To light a lock screen Knurl tells macOS that somebody is at the Mac, and it never took that word back, so macOS kept it for as long as the display takes to go to sleep: two minutes on the charger of the Mac it was read on. A lock screen that stayed locked stayed lit that long. What macOS does with that word on a Mac whose display is set never to sleep has not been measured.
- **Building with a certificate of your own.** The build script looked for the certificate among trusted identities only, and one you made yourself is not trusted, so every build was quietly signed ad-hoc. And when the keychain's question went unanswered, the ad-hoc signature that was meant to take over failed its own check. Both work now.
- **A release image signed with whatever the keychain held.** `make-dmg.sh` built the app with whatever `build-app.sh` picks, and that goes by a certificate's name, which is the name everybody who builds is told to give their own. It now signs with the release certificate, which it knows by the hash of its public part. It stops if the keychain does not hold that one or the app comes out signed with anything else. Either way it removes what it refused and leaves no earlier image under the release's file name. The copy inside the finished image is asked once more who signed it, and the last lines say whether the image is signed as a release is. `SIGN_ID=-` packs an ad-hoc image that is no release, and an app that comes out ad-hoc when `SIGN_ID` named a certificate is refused. It packs only an app it has just built, stops if one is already in `dist`, and ends by naming the tag the release has to carry.
- **A release image packed from a shell set up for something else.** `make-dmg.sh` took the bundle identifier from `BUNDLE_ID` in the shell, packed an image with no version when the `VERSION` file was empty, and under a tight umask packed an app no other account on a Mac could open. It now gives the app the release's identifier whatever the shell says, stops unless `VERSION` holds one version that the update check can read, opens the packed app's files to every account whatever the shell or an older build left them at, and reads the finished image back before it calls it packed. An image that was not read back to the end does not stay, however the run ended.
- **The developer build's diagnostic report named the account.** It named the touch recording it saved by its whole path, which starts with the account's name, and the report is made to be pasted into an issue. The path now starts at `~`.
- **A try to unlock does not outlive a sleep of the Mac.** Its waits ran on a clock that stands still while the Mac sleeps, so a try that a sleep cut off could have typed the password when the Mac woke, for whoever woke it. A try now ends once the Mac has slept for more than half a second. Found by reading the code, not seen to happen.
- **Taps on one spot refused as "landed in different places".** The way a knock turned the case was read from an average that the case's own swing back could flip. It is now read from the first swing. On recorded taps, 23 of 23 are accepted where 14 were.
- **Motion samples lost between the two sensors.** About 1.6 % of samples were thrown away while pairing the accelerometer with the gyroscope, sometimes the start of a tap. Played back, the six recordings lose none now.
- **Knocks on the desk taken for taps.** A knock that is hard for how little it snaps the case round came up through the desk, and is ignored.
- **Soft taps called a bump on the desk.** A soft tap's sharpest reading counts as tipping the case when its average is lost in the sensor's noise.
- **The developer build's tap journal listed knocks that were not in the run.** A line for a run that was turned down listed the last few knocks of the two seconds before it. The knocks of a tap that had just been accepted could be among them, and strays that count for nothing. A knock that came as one run ended was listed with that run and missing from its own. The line now lists the knocks of its run and no others. Do not tune a rule on lines from before this.
- **`--motion` counted samples as lost that were not.** The count each motion sensor puts on its reports starts over after 65 535, about every 82 seconds, and the developer build's motion probe took that for a gap, once for each sensor. It compares the counts in sixteen bits now, as the pairing of the two sensors does.

### Security

- **Every build is signed with the hardened runtime.** 0.1.0 was not. A program running as you could start Knurl with code of its own inside it, and that code would have read the saved unlock password as Knurl does, with no question from the keychain. Measured on a MacBook Air (13-inch, M4) with macOS 26.5.2, on a stand-in program and a made-up keychain item: signed as 0.1.0 was, the inserted code read the item, and signed with the hardened runtime it never ran. If unlocking with a tap is on in your copy of 0.1.0, update and open the new version: it removes the password that 0.1.0 saved and switches unlocking off. Until then that password stays in the keychain, where a copy of 0.1.0 started that way would still read it. Settings says that it was removed, and switching unlocking on again asks for the password anew.
- **The password goes only to macOS's own lock screen.** Knurl told the lock screen's process by its name, which any app may give itself: an app on your Mac that did so could have been sent the password at the next triple tap. The process is now told by where macOS keeps it as well, in the system's sealed folder. Found by reading the code; no such app was seen.

## [0.1.0] - 2026-12-21

The first version.

### Added

- **Edge sliders.** A one-finger slide along an edge of the trackpad changes the volume, the display brightness or the keyboard backlight. Relative or absolute, with haptic ticks at every 10 %, a meter at the matching screen edge, and a pointer that holds still while you slide.
- **Corner actions.** A double tap or double click in a corner mutes the sound or the microphone, plays or pauses, skips a track, opens Mission Control, locks the screen, closes the window, presses a recorded keyboard shortcut, opens an app, or runs a shortcut from the Shortcuts app.
- **Taps beside the trackpad.** Two taps or three on the case run an action each, heard by the Mac's motion sensor. Apple silicon only, and off by default.
- **Unlocking with a triple tap.** Optional and off by default, behind a warning. The login password is kept in the keychain and typed only at the lock screen.
- **A tour** that teaches each gesture on the real trackpad, fits the edge width and the palm cut-off to your hand, and fits the tap strength to your taps.
- **Brightness on the display the pointer is on,** including monitors that are not Apple's, over DDC/CI.
- **Settings** with a live drawing of the trackpad, built from the system's own controls, with Liquid Glass on macOS 26.
- **Developer tools** in the dev build only: a debug console, a gesture simulator, a self-test, offscreen snapshots, touch recording and replay, and a motion probe.

### Known gaps

- Unlocking has not been run at a real lock screen, and brightness has not been run against a real external monitor.
- Tried on one Mac only: a MacBook Air (13-inch, M4) on macOS 26.

[Unreleased]: https://github.com/shameer5/knurl/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/shameer5/knurl/releases/tag/v0.1.0
