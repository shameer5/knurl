<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="Knurl app icon">
</p>

<h1 align="center">Knurl</h1>

<p align="center">
  <b>The edges of a MacBook trackpad as sliders, the corners as buttons.</b><br>
  Slide a finger up the right edge for volume. Double-tap a corner to mute.<br>
  Tap the case beside the trackpad for anything else.
</p>

<p align="center">
  <a href="#what-it-does">What it does</a> ·
  <a href="#install">Install</a> ·
  <a href="#permissions-and-privacy">Privacy</a> ·
  <a href="#build-it-yourself">Build</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#status-and-limits">Status</a>
</p>

<p align="center">
  <img alt="macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-C2570A?labelColor=1c1c1e&logo=apple&logoColor=white">
  <img alt="Swift 5.10" src="https://img.shields.io/badge/Swift-5.10-C2570A?labelColor=1c1c1e&logo=swift&logoColor=white">
  <img alt="No dependencies" src="https://img.shields.io/badge/dependencies-none-C2570A?labelColor=1c1c1e">
  <a href="LICENSE"><img alt="MIT licence" src="https://img.shields.io/badge/licence-MIT-C2570A?labelColor=1c1c1e"></a>
  <a href="https://github.com/shameer5/knurl/actions/workflows/tests.yml"><img alt="Tests" src="https://img.shields.io/github/actions/workflow/status/shameer5/knurl/tests.yml?branch=main&label=tests&labelColor=1c1c1e"></a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/hero-dark.webp">
    <img src="docs/images/hero-light.webp" width="720" alt="A finger slides up the right edge of the trackpad. The edge lights up orange and the volume meter beside it rises from 22 to 78.">
  </picture>
</p>

Knurl is a small menu-bar app for macOS. A MacBook's trackpad reports far more than the pointer uses, and its rim mostly goes to waste. Knurl gives the rim a job: the strip along each edge changes a level, each corner runs an action, and the Mac's own motion sensor listens for taps on the case beside the trackpad. Pointing, scrolling and clicking stay as they were.

## What it does

### Edges are sliders

- **Volume, brightness, keyboard backlight.** A one-finger slide that starts in the strip along an edge changes a system level. By default the right edge is volume, the left edge is display brightness and the top edge is the keyboard backlight. Each edge can be given another target or switched off.
- **It feels like a knob.** The trackpad ticks when a slide takes over, at every 10 % and at both ends. A meter appears at the screen edge that matches the edge under your finger, and the pointer holds still until you lift.
- **The display you are looking at.** A brightness slide changes the display the pointer is on.
- **Relative or absolute.** Grab anywhere and the level moves by how far you slide, or make the place you touch the level.
- **Or a playhead.** Give an edge the playback position, and a slide scrubs through what is playing in Music, Spotify, TV, QuickTime Player or VLC: slowly for a few seconds at a time, quickly to get across the track. No edge does this until you set one to it, and each player has to be connected in Settings first. A video in a browser can be scrubbed too, once you switch that on for the browser: by the seek bar of its page, with the same meter, where the page shows one that says where the video is, and by the browser's own arrow keys otherwise. IINA is moved by its arrow keys.

### Corners are buttons

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-dark.png">
    <img src="docs/images/settings-light.png" width="720" alt="Knurl's settings: a live drawing of the trackpad beside a list that gives each edge and each corner a job. The corners are set to Play / Pause, Mute Sound, Mute Microphone and Run Shortcut.">
  </picture>
</p>

- **A double tap or double click in a corner runs an action:** mute the sound, mute the microphone, play or pause, next or previous track, Mission Control, lock the screen, close the window, press a keyboard shortcut you record, open an app, or run one of your shortcuts from the Shortcuts app. That last one makes a corner do anything Shortcuts can.
- **Sensible defaults.** The top-left corner plays or pauses and the top-right corner mutes. The bottom corners start switched off, because that is where clicks happen.
- **Open App** brings an app of your choice to the front, and hides it again if it is already there.

### The case is a button too

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/tour-taps-dark.png">
    <img src="docs/images/tour-taps-light.png" width="720" alt="The tour's page for taps beside the trackpad: a drawing of the palm rests answers a double tap">
  </picture>
</p>

Like Back Tap on an iPhone. Tap twice on the case beside the trackpad and one action runs; tap three times and another does. Nothing there senses touch: the Mac's motion sensor feels the taps, and Knurl counts them.

- **Off until you switch it on.** It needs an Apple-silicon MacBook, which has the sensor, and a hard surface under it.
- **Fitted to your taps.** The tour listens to a few taps made the way you normally would and sets how hard a tap has to be from them, so a soft tap counts.
- **It says why.** Settings shows every tap as it lands, and the reason when one was ignored.

### It fits your hand

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/tour-fit-dark.png">
    <img src="docs/images/tour-fit-light.png" width="720" alt="The tour's hand-fitting page after three slides: edge width changed from 8.0 to 7.0 mm and palm cut-off from 22 to 21 mm">
  </picture>
</p>

Slide a finger along any edge three times and Knurl measures where your finger rides and how wide it reads, then sets the edge width and the palm cut-off to match. Nothing moves while it measures, Undo puts both values back, and Settings can run it again.

### Unlocking with three taps

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/unlock-warning-dark.png">
    <img src="docs/images/unlock-warning-light.png" width="440" alt="The warning shown before unlocking is switched on: three taps are not a secret">
  </picture>
</p>

Optional, and off. At the lock screen three taps make Knurl type your login password, which it keeps in your keychain. Three taps are not a secret: with this on, anyone who can touch the Mac while it is awake can unlock it. [Unlocking with a tap](docs/unlock.md) says what it does, what it refuses to do, and what has not been proven yet.

## It stays out of the way

An edge is where a resting palm, a scroll and an ordinary pointer movement all end up, so a slide has to earn its start. All of these must hold:

- The finger landed inside the edge strip. One that wandered in from the middle is ordinary pointing.
- It was the only finger on the pad from the moment it landed, and stayed alone for 70 ms.
- It moved briskly along the edge, at least twice as far along it as across it.
- Its contact patch is finger-sized, not palm-sized.
- No key was pressed in the last 0.35 s and no mouse button is held, so typing and dragging are left alone.

Corners and taps on the case have rules of their own, and one gesture never runs two actions. [How it works](docs/how-it-works.md#what-keeps-it-from-firing-by-accident) has all of them.

## Install

1. Download `Knurl-0.2.0.dmg` from the [latest release](https://github.com/shameer5/knurl/releases/latest). It is built for Apple silicon.
2. Drag Knurl to Applications and open it. It has no Dock icon: look for the trackpad glyph in the menu bar. A short tour starts the first time.
3. The disk image is not notarized, because notarization needs a paid Apple Developer ID, so Gatekeeper blocks the first launch. To allow it:
   - macOS 14: right-click the app and choose Open.
   - macOS 15 and later: try to open it once, then go to System Settings, Privacy & Security, and click Open Anyway.

An app you [build yourself](#build-it-yourself) opens without that step.

### Updating

When a newer version is out, the menu bar icon gets a dot and its menu reads Update Available. A click opens the release page. Download the new disk image and replace the app in Applications: Knurl installs nothing by itself.

From 0.2.0 on every release is signed with one certificate, the project's own, so that macOS takes a new version for the same app, Accessibility stays granted and the players you connected stay connected. On one Mac, a newer test copy signed that way kept Accessibility when it took the place of an older one. Nobody has updated from one signed release to the next yet, and that connected players stay connected has not been confirmed. 0.1.0 was ad-hoc signed: coming from it, Accessibility has to be granted once more (Settings, General, **Grant access** clears the old entry and asks afresh). After every update expect Gatekeeper to ask as it did the first time, because no release is notarized, and unlocking with a tap has to be switched on again, which asks for the password: the new version cannot read the one that the old version saved, so it removes it and switches unlocking off.

## Permissions and privacy

- **The network, for one question.** Once a day Knurl asks GitHub for the number of its newest version, so it can tell you when an update is out. Every copy asks in the same words: the question holds nothing about you, your Mac or the version you run. GitHub does see the address it comes from, as any site you open does. Nothing is downloaded and nothing is installed. A switch in Settings, General turns the daily question off, and then Knurl asks only when you tell it to. Nothing else in Knurl uses the network: there is no analytics and no account, and nothing is uploaded.
- **Accessibility** (System Settings, Privacy & Security, Accessibility) is asked for four things: to keep a click in a corner from also clicking whatever is under the pointer; to send media keys and keyboard shortcuts; to type the password when unlocking with a tap is on; and, in the apps you switch on under Video in other apps, to step the seek bar of the page in front or press the arrow keys that move a video. For the seek bar Knurl asks the page what kinds of controls can be seen on it, and each slider among them where it stands and for its own words for that, in which it reads the digits. Before each key it asks the app what kind of thing has the keyboard, and presses none if it names a text field or does not answer. It never asks what a page or a control is called, for an address, or for anything written on a page, and it writes down nothing of what it hears. Until it quits it remembers how long the video of a seek bar is that was no use or whose page was too slow, with the process that showed it, and how many seek bars of a browser never answered.
- **Control of a player** (Privacy & Security, Automation) is what lets an edge scrub. macOS asks for it once for each player, and only when you press that player's Connect button in Settings. As a slide begins, Knurl asks the player three things: where it is in the track, how long the track is, and whether it is playing. During the slide it asks for the last two again, up to ten times a second, to notice that the next track has come on or that somebody has paused this one, and tells the player where to go. It never asks for a title, an artist or a picture, and it keeps nothing of what it hears. The player's round mark in the overlay is cut from the app's icon on your Mac.
- **Nothing else.** The sliders for volume, brightness and the keyboard backlight, both mute actions, Open App and Run Shortcut need no permission. What a shortcut itself may do is decided in the Shortcuts app, not by Knurl.
- **The motion sensor** is switched on only while taps beside the trackpad are on, and off while the screen sleeps. With unlocking on, it stays on for two minutes after the screen goes dark at the lock screen, unless Knurl has already typed the password there and the Mac is still locked. What it reads goes through the detector and is gone: nothing is stored. Vibration beside a keyboard can give away what is typed, which is why. The developer build can write samples to a file when asked, and keeps a journal of the taps it heard; that code is left out of the app you download.
- **What is kept.** Your settings, in macOS's own preferences, with four flags beside them: that Knurl switched the motion sensor on, so it can switch it off again after a crash; that the password was typed and the Mac has not been seen unlocked since, so it is not typed again; that the last unlock failed, so Settings can say so; and that Knurl removed a password it could not read, so Settings can say that too. What the update check last heard: the newest version's number, when GitHub gave it and when Knurl last asked. Your login password, in your keychain, only while unlocking with a tap is on.

## Requirements

- macOS 14 or later. The Liquid Glass look needs macOS 26.
- A MacBook trackpad.
- Apple silicon for the download. On an Intel Mac, build it yourself; that half has never been run.
- For taps beside the trackpad: an Apple-silicon MacBook. On a Mac without the motion sensor the setting does not appear.

## Build it yourself

```sh
git clone https://github.com/shameer5/knurl.git
cd knurl
./Scripts/test.sh          # the recognizers' unit tests
./Scripts/build-app.sh     # dist/Knurl.app
open dist/Knurl.app
```

It needs the Xcode Command Line Tools (`xcode-select --install`) with Swift 5.10 or newer. Xcode itself is not needed, and there are no dependencies to fetch. [Development](docs/development.md) covers the dev build, its debug console and self-test, and how to keep the Accessibility permission across rebuilds.

## How it works

```
trackpad
   |  contact frames (private MultitouchSupport framework)
   v
MultitouchBridge --> GestureEngine        KnurlCore: pure Swift, no AppKit, unit tested
                          |  slide began / changed / ended, corner triggered
                          v
                     GestureRouter
                          |--> SystemLevels   volume, display brightness, keyboard backlight
                          |--> Players        a media player's playhead
                          |--> SeekBar        the seek bar of the page in front, for a video in a browser
                          |--> SeekKeys       the arrow keys, for a video in an app in front
                          |--> Actions        what a corner does
                          |--> HUD            the on-screen meter and corner label
                          '--> Haptics        the trackpad's actuator
```

The recognizer is pure: touch frames and timestamps go in, events come out, so the tests replay synthetic fingers without a trackpad. Taps on the case take a second path, from the motion sensor through a knock detector to a counter. [How it works](docs/how-it-works.md) follows both.

## Design

The interface is built from the system's own controls, so it follows the Mac it runs on: light or dark and, on macOS 26, Liquid Glass. The trackpad drawing is the one part made by hand. [Design](docs/design.md) has the rules behind the look.

The pictures on this page are drawn by the app itself, off screen, where Liquid Glass does not exist. They show the meter, the labels and the buttons in their plain form.

## Status and limits

Version 0.2.0, and early. Knurl has been built and used on one Mac so far: a MacBook Air (13-inch, M4) on macOS 26.

- **Private frameworks.** Touches, haptics, display brightness, the keyboard backlight and the overlay in front of the lock screen come from frameworks Apple does not document. Knurl therefore cannot go on the Mac App Store, and a macOS update may break it.
- **Not notarized, not sandboxed.** Releases from 0.2.0 on are signed with the project's own certificate, not one of Apple's. 0.1.0 is ad-hoc signed.
- **Tried by hand on that Mac and nowhere else:** scrubbing Spotify, Music and QuickTime Player, and a video in Safari, Chrome, Arc and Dia.
- **Not proven yet:** scrubbing TV or VLC, a video in Edge, Brave, Firefox or IINA, brightness on a monitor that is not Apple's, the look on macOS 14 and 15, and Intel Macs.
- **Not new.** BetterTouchTool offers edge-slide gestures among much else. Knurl is a small, focused take on the idea.

[Limitations](docs/limitations.md) has the full list, and what still needs a real hand or a real device.

## Documentation

- [How it works](docs/how-it-works.md): the path of a touch and of a tap, and every rule that keeps a gesture from firing by accident
- [Unlocking with a tap](docs/unlock.md): what it costs and how the password is guarded
- [Design](docs/design.md): the look, and the rules behind it
- [Development](docs/development.md): building, the developer tools, signing, releasing
- [Limitations](docs/limitations.md): what is known not to work, and what is unproven
- [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)

## Licence

[MIT](LICENSE).

<p align="center"><sub>A knurl is the ridged grip around a knob.</sub></p>
