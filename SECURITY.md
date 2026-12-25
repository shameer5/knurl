# Security

Knurl watches the trackpad, can send keys, can move the playhead of the media players you connect, can press the arrow keys in the apps you switch that on for, and, if you switch unlocking on, keeps your login password in the keychain and types it at the lock screen. Problems in any of that matter more than an ordinary bug.

## Reporting

Please report privately, not in a public issue: on this repository's Security tab, choose "Report a vulnerability". Say what you did, what happened, and on which Mac and macOS version. You will get an answer there.

Only the latest release is supported.

## What counts

- The password being typed anywhere but the lock screen of your own session, or being readable by another app or another copy of Knurl without the keychain asking.
- A way to make Knurl type the password over and over, or to make it act while the Mac is locked beyond this: with unlocking on, three taps type the password, waking the display first if it is dark; an edge slide changes the level its edge is set to (volume, brightness or the keyboard backlight) or moves the playhead of a player you connected; and a corner or a tap mutes, plays or pauses, and skips to the next or previous track.
- Knurl showing anything in front of the lock screen but the level meter of an edge slide and the labels of those four actions, among them the two that say why one could not run, or a window of its taking a click or a key there.
- Anything from the motion sensor or the trackpad leaving the Mac, or being stored by the app you download. The developer build records both to files when asked. Without being asked it keeps a journal of the taps it heard and, while the Mac is locked, of the edge or corner a touch came down in and what a slide did; that is what it is for.
- A gesture or a setting that makes Knurl run something its owner did not choose.
- Knurl asking a player for anything but where it is in its track, how long the track is and whether it plays, telling it anything but where to go, opening one that you did not ask for with its Connect button or an Open App action of your own, or controlling an app that is not one of the five players in its table.
- A seek key reaching anything but the app in front, an app whose switch is off, something that says it takes text, or anything at all while the Mac is locked or an app has asked for secure keyboard entry. Or Knurl asking an app through Accessibility for more than this: what kind of thing the app is and what kind has the keyboard in it, whether that says so itself, what kinds are around it and in it, what kind the caret stands in, whether text could be put into either, and, if the app names nothing, where its window is and what kind of thing is in the middle of it.
- The update check sending anything but its one fixed question, asking anyone but GitHub, opening an address taken from the answer, or downloading or running anything.

## What is by design

- **Three taps are not a secret.** With unlocking on, anyone who can touch the Mac while it is awake can unlock it. The app says so before the feature can be switched on, and [Unlocking with a tap](docs/unlock.md) explains the guards around it.
- **Not sandboxed, not notarized.** Knurl loads private frameworks and uses an event tap, and the sandbox forbids both. Releases from 0.2.0 on are signed with the project's own certificate, which is self-signed: it shows that two copies come from the same maker, and nobody vouches for who that is. So check where a copy came from, or build it yourself. To test a copy against that certificate, run `codesign --verify -R='certificate leaf = H"66dada001445af338bedf58571773058bf763791"' /Applications/Knurl.app && echo release`. It prints `release` only for a copy signed with it. What `codesign -d -r-` prints is no test, because whoever signs a copy writes that text. 0.1.0 was ad-hoc signed and fails the test. From 0.2.0 on every build is signed with the hardened runtime, which keeps another program from starting Knurl with code of its own inside it, and with one entitlement, `com.apple.security.automation.apple-events`, without which macOS would not ask you whether Knurl may control a player. 0.1.0 had neither.
- **Accessibility access is broad.** macOS has no narrower permission for swallowing a click, sending a media key or asking an app what has the keyboard. With it an app can read what is on the screen in any other app. That Knurl asks for kinds of things alone, and only in the app in front while its switch is on, is a matter of Knurl's own code: `Sources/KnurlCore/SeekKeys.swift` and `Sources/Knurl/System/SeekKeys.swift`.
- **The guard before a seek key goes by what the app says.** A page that hides its text field from VoiceOver hides it from Knurl as well, and a page can give the arrow keys a meaning that it tells nobody. [Limitations](docs/limitations.md) has the list.
- **Control of a player is broad.** macOS either lets an app control another one or does not, and has nothing narrower. That Knurl asks a player three things and tells it one is a matter of Knurl's own code: `Sources/KnurlCore/Players.swift` and `Sources/Knurl/System/Players.swift`.
- **The update check believes GitHub about one number.** It reads the newest version's number out of GitHub's answer and nothing else, and for the update itself it opens one fixed page, this repository's latest release. A reply that would send its question on is followed only on the host that was asked, `api.github.com`, and to nobody else. Whoever can publish a release here can make Knurl say an update is out. They cannot make it fetch or run anything.
