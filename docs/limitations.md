# Limitations

Knurl is early: version 0.1.0, built and used on one Mac, a MacBook Air (13-inch, M4) on macOS 26. This page lists what is known not to work, and then what nobody has proven yet.

## Known limits

- **Private frameworks.** Knurl uses MultitouchSupport for touches and haptics, DisplayServices for brightness, CoreBrightness for the keyboard backlight, SkyLight to show the overlay in front of the lock screen, and private IOKit calls (IOAVService) for monitor control. It therefore cannot go on the Mac App Store, and a macOS update may break it. The motion sensor is read through public IOKit calls, but Apple documents neither the device nor its report, so the same goes for it.
- **Signing.** It is not sandboxed and not notarized. Releases from 0.2.0 on are signed with the project's own certificate, which is self-signed: macOS can tell that two versions come from the same maker, and nobody vouches for who that is. 0.1.0 was ad-hoc signed, and so is a build of your own unless you make a certificate for it.
- **Updates are fetched by hand.** Knurl says when a newer version is out and opens the release page. It downloads and installs nothing. 0.1.0 was ad-hoc signed, so to macOS the version after it is a new app, and Accessibility has to be granted again. Later versions carry one signature so that it stays granted from one to the next and connected players stay connected, which nobody has seen yet. After every update unlocking with a tap is off: the new version cannot read the password that the old one saved, and removes it. Switching it on again asks for the password.
- **The update check asks once a day at most.** A day in which GitHub could not be reached is not made up for until the next one, or until you choose Check for Updates.
- **Taps beside the trackpad** are one sensor feeling the whole case.
  - It counts taps and does not know where they landed, so left and right cannot have actions of their own.
  - Typing, clicking and touching the trackpad jolt the case as hard as a tap does, so a tap made while the other hand does any of those is ignored.
  - While a triple tap is in use a double tap answers about a third of a second late, because Knurl has to wait and see whether a third knock follows.
  - It costs about 5 % of one processor core while it listens.
  - A run that is killed leaves the sensor reporting until Knurl next starts.
  - Other open-source readers of this sensor report that some Macs want administrator rights for it. Knurl does not ask for them, and says in Settings that the sensor did not answer.
- **Open App** hides the app when it is already in front. There is no open-only setting yet. Which app comes forward after hiding is macOS's choice, as after Command-H: it was measured to be the next window down, not always the app you came from.
- **Brightness on a monitor that is not Apple's** needs an Apple-silicon Mac and works with one external display connected. With two or more it stays off, because nothing yet says which connection belongs to which screen. Many televisions, and screens behind some docks and adapters, do not answer DDC/CI at all; then the built-in display, if the Mac has one, is changed instead.
- **Scrubbing** works with Music, Spotify, TV, QuickTime Player and VLC, because those let another app move their playhead.
  - A video in a browser, Podcasts and IINA are out of its reach. The private framework behind macOS's own Now Playing controls has answered nobody but Apple's apps since macOS 15.4, and no public way to move whatever is playing was found.
  - Something with no length, such as a radio station, has nothing to scrub.
  - The player is asked where it is once, as the slide begins. If it plays faster or slower than normal, or something else moves it in the middle of a slide, the overlay shows the place that Knurl worked out and not the player's own.
  - macOS says whether Knurl may control a player only while that player is open. Of a closed one Settings can say no more than that it is not open.
- **Mute Microphone** uses the microphone's own mute switch. A microphone without one cannot be muted, and nothing on screen shows that the microphone is still muted later.
- **Run Shortcut** shows the shortcut's name as soon as it starts. A second label appears only if the shortcut fails.
- **Clicks in an active corner.** A click made by a finger that landed in an active corner is taken as a corner click and never reaches the app under the pointer. With an external mouse, a click made while a finger rests alone in an active corner is taken the same way.
- **Two trackpads.** One slide runs at a time, and haptics always play on the built-in trackpad. The trackpad drawing lights one waiting corner, the one that was tapped last: a corner tapped on the other trackpad goes dark on the drawing while a second tap there would still fire it. When both wait in the same corner, the bloom of the one that fires can give way at once to the faint light of the other.
- **Tap to click.** Whether it is on is read when the trackpads start and when Knurl's settings change, not at the moment you flip it in System Settings.
- **The trackpad drawing.** The level of a slide is read from the brightness of the light alone, which is coarse: 10 %, 50 % and 100 % are clearly apart, 50 % and 60 % are not. The meter on screen gives the number.

## Never run for real

- **Unlocking with a tap, beyond one Mac.** It unlocked a MacBook Air (13-inch, M4) on macOS 26.5, by the keys sent straight to the lock screen, from a lit lock screen and from a dark one. The keyboard's way has never let anyone in, and no other Mac or version of macOS has been tried. [Unlocking with a tap](unlock.md#seen-at-a-real-lock-screen) says what was seen, and what is checked instead.
- **The motion sensor going off behind a dark lock screen once the password was typed and the Mac stayed locked.** The rule has its tests, and the code that switches the sensor was run against a made-up sensor and a made-up lock screen. Nobody has watched it happen on a real Mac.
- **Typing the unlock password into Settings with VoiceOver on.** What the sheet gives VoiceOver to say is checked: that the password is being checked, why it was not kept, and what the field is called. The checks write it down instead of passing it on. That the sheet passes it on to macOS was seen in a program of its own, with VoiceOver off. Nobody has listened to it. The keyboard goes back to the field at the moment a wrong password is refused, and that VoiceOver says the refusal to its end all the same is Apple's documentation, not something heard.
- **What Settings says of the unlock password while the keychain is locked.** It has been seen in a picture, and the code behind it was run against a made-up keychain, never against a real one that was locked. The next point says why. Three taps that find the keychain locked, or Accessibility missing, are kept from counting as a failed try in two places that no check reaches, because both sit behind a locked Mac.
- **Removing a password that another copy of Knurl saved, with a real one.** The quiet self-test does it with a made-up word that another program saved. Nobody has yet updated a copy that held a real password and seen it removed. Nor has a locked keychain been tried, because locking the login keychain would disturb whoever is using the Mac. What it answers was read, and the two places differ: Apple's documentation has a number of its own for a keychain that may not ask (`errSecInteractionNotAllowed`), and Apple's published source gives the one that another copy's password gets (`errSecAuthFailed`). Knurl goes by neither alone. It asks the keychain whether it is unlocked, and removes nothing unless it says that it is.
- **The light on a tapped corner.** It has been drawn off screen, and the quiet self-test follows it from the router to what the drawing is told to show, and measures in one such picture that none of it falls past the trackpad's outline. No check sends a trackpad's frames through `MultitouchBridge`, which is where the corner of one trackpad is chosen over that of another. Nobody has watched it with a finger on the trackpad.
- **An edge slide at a lock screen, and the overlay in front of one.** Nobody has slid an edge there and looked. What has been read, on one MacBook Air (13-inch, M4) with macOS 26.5.2:
  - Touches seem to reach Knurl there: on 23 December 2026 an overlay was asked for on a locked Mac in the same second in which macOS noted a touch on the trackpad and lit the display, and no tap on the case was heard at that time. Which gesture asked for it was not kept.
  - On 24 December 2026, at a lock screen that had come up by itself, an empty window placed as the overlay is was listed in front of the lock screen's own windows, and macOS said it could be seen. One placed like the overlay on the desktop, and one at the highest window level, were listed behind them, and macOS said they could not. Half an hour later, at another, Knurl's own panel was listed in front in the same way, and a meter was drawn in it, with the whole panel made clear so that nobody saw it.
  - On 25 December 2026 that Mac was woken from hibernation at its lock screen. Empty windows put in front up to a second and a half after its display lit, and one from before it slept, were all on the screen until it was unlocked seven seconds later, and gone within a tenth of a second of that.
  - Not seen by anybody: a meter or a label in front of a lock screen, how the glass looks there, whether the meter of the top edge covers the clock, whether 180 points clear the password field, and an overlay whose own touch lights a dark display. No other Mac and no other version of macOS has been tried.
- **Scrubbing with a real player.** No slide has moved the playhead of any player yet, and macOS has never been made to ask about one. What was seen: the events are the ones that AppleScript sends for the same words; the dictionaries of Music, Spotify, TV and QuickTime Player on one Mac with macOS 26.5 have every property that Knurl uses, of the type it expects; and a made-up player inside the self-test answers and is moved. What that leaves open:
  - whether each of the five answers and goes where it is sent, and how often it can be told. Four times a second for Music, Spotify and TV, and ten times for QuickTime Player and VLC, are guesses;
  - VLC altogether. It was not on that Mac, and what Knurl knows of it comes from the source of VLC 3.0;
  - whether Spotify gives a track's length in seconds, as its dictionary says, or in milliseconds, as people report. The code is written to read either;
  - whether macOS asks when Connect is pressed, and whether it honours the entitlement of an app that is signed ad-hoc. The answer it gives without asking is the same with the entitlement and without it;
  - what the rows in Settings say after an update, and after Knurl has been switched off for a player in System Settings;
  - whether a player that hangs is given up in time. The waits are macOS's to keep, and it does not keep them towards one's own process, which is where they were tried;
  - a player whose sound comes from a speaker in another room, two that play at once, and one that quits in the middle of a slide;
  - the lock screen;
  - macOS 14 and 15. Apple does not write since which version macOS says which app is making sound. Where it does not, the players are asked in the table's order;
  - the feel. How far a slide goes was worked out from recorded strokes and a made-up hand, and nobody has scrubbed with it.
- **A copy signed with the hardened runtime, in use.** Every build is signed with it from 0.2.0 on. Signed that way, a developer build passes its quiet checks, and a stand-in program could still ask another app to quit, which is how a newly opened copy of Knurl ends the old one. Nobody has opened the app signed that way and used a gesture.
- **Brightness on an external monitor of any kind.** Only the built-in display was connected during development. The code follows the DDC/CI standard and sends the same bytes as the open-source MonitorControl.
- **macOS 14 and 15.** There a blur and the bordered buttons stand in for Liquid Glass. That path compiles, and the pictures in the README are drawn with it, but the app has not been run on those systems.
- **The disk image's window.** Its look is written by a script with no help from Finder, and no image stays that was not read back: the look in it is the one the script writes, and the system finds the picture from it. The window Finder draws from that has not been looked at yet, on any macOS.
- **Intel Macs, other MacBook models, external trackpads.** The universal build's x86_64 half has never been started.
- **Knurl itself keeping its Accessibility permission across a rebuild or an update.** Signing with a certificate of your own was run by hand once, on macOS 26.5.2. The script signed three builds in a row and macOS's own check passed each. The three had three code hashes and one designated requirement, which is what macOS goes by to tell whether two builds are the same app. A stand-in app signed the same way was then allowed under Accessibility once: rebuilt, it was still allowed, and the same rebuild signed ad-hoc was not. Knurl itself has not been granted access and then rebuilt, and nobody has updated from one signed release to the next: 0.2.0 is the first that is signed. Nor has a signed release been downloaded and opened, so what Gatekeeper says of one has not been seen. `spctl --assess` rejects a signed copy as it rejects an ad-hoc one, which is why the same block is expected.
- **The update check from inside the app.** No test and no check asks GitHub. By hand, once, on macOS 26.5.2: the question was sent to a listener on the same Mac and read there (seven lines, none about the Mac), and the same code then asked GitHub and read `v0.1.0` out of the answer. The app itself has not been watched doing it, and it has never seen a release newer than the one it is.

## Used by hand, never measured

- **How often it fires by accident.** The gestures are used by hand and an edge slide was watched end to end, but nobody has counted false triggers or missed gestures over a working day.
- **Taps beside the trackpad.** How often a tap is missed or a mistake taken for one over days of ordinary use, and anything at all on a lap, a bed or another Mac. What exists: made-up knocks shaped like measured ones; three minutes of ordinary use listened to with nobody tapping, which heard 69 knocks as hard as a tap, and that is why a tap is not judged by its strength; and one recording of one person on one desk, two minutes of taps and of mistakes made on purpose. On that recording 23 of 23 taps are accepted and 1 of the mistakes is taken for a tap: two knocks on the case itself, which is a double tap to anything the sensor reports. Knocks on the desk softer than 0.028 g were not recorded.
- **How large a resting palm reads.** Palm rejection ignores contacts longer than the palm cut-off, 22 mm by default. A fingertip was measured at 8 to 11 mm; a palm has not been measured.
- **Hand fitting's rules.** Edge width is the deepest landing plus 2 mm, and palm cut-off is twice the widest fingertip. Both are reasoning, not the result of measuring many hands.
- **The timing guesses.** The 70 ms settle time, the 40 ms gap that tells a double tap from one flickering contact, and the window in which the click that follows a tap is swallowed.
- **The feel** of the haptic ticks, and how the pointer hold behaves under real movement.

## Left out of the automated checks on purpose

A check must not disturb the Mac it runs on, so none of these is ever sent by one:

- Media keys, Mission Control, the lock screen and recorded keyboard shortcuts.
- A real shortcut from the Shortcuts app. The check runs stand-in programs.
- The microphone's mute switch. The self-test writes it back as it found it and never toggles it.
- Open App from a real gesture. The self-test opens, hides and reopens Calculator through the action itself.
- A question to GitHub. The update check is handed made-up answers.
- An event to a media player, since somebody may be listening, and anything that would make macOS ask whether Knurl may control one. The checks talk to a made-up player inside their own process.
- The word to macOS that somebody is at the Mac, which Knurl gives to light a dark lock screen. It would light the display of a Mac that nobody is at.
