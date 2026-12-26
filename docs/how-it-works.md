# How it works

Knurl has two inputs, the trackpad and the motion sensor, and one place where a gesture becomes an effect. This page follows each path, then lists every rule that stands between a stray touch and an action.

## The path of a touch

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
                          |--> SeekKeys       the arrow keys, for a video in an app in front
                          |--> Actions        what a corner does
                          |--> HUD            the on-screen meter and corner label
                          |--> TouchFeed      what the trackpad drawing shows
                          '--> Haptics        the trackpad's actuator
```

1. `MultitouchBridge` asks the private MultitouchSupport framework for contact frames: the position, state and size of every finger on the trackpad, many times a second. A frame whose numbers make no sense is dropped whole.
2. `GestureEngine` in `KnurlCore` decides what those frames mean. It is pure: frames and timestamps go in, events come out, so the tests replay synthetic touches without a trackpad. One of them feeds it random fingers while the settings change underneath and checks that every slide begins once, ends once and was earned. Asked for it, the engine also names the corner that waits for its second tap. That is not an event, because nothing has happened yet.
3. `GestureRouter` turns events into effects. It writes levels through `SystemLevels`, moves a player's playhead through `Players`, moves a video through `SeekKeys`, runs corner actions, drives the HUD and fires haptics, and it tells the trackpad drawing which edge and which corner to light through `TouchFeed`. The fingers on the drawing come from the bridge itself.
4. A click tap (`ClickTap`, a `CGEventTap`) lets the engine swallow clicks that land in an active corner. The tap needs Accessibility, and so does sending media keys, shortcuts and seek keys, and asking an app what has the keyboard.

`SystemLevels` reaches each level its own way: CoreAudio for volume, the private DisplayServices framework for the brightness of Apple's displays, DDC/CI through IOKit's private IOAVService calls for other monitors, and the private CoreBrightness framework for the keyboard backlight. The HUD needs a private one for a single thing, to show in front of the lock screen: SkyLight, an app's side of the window server.

The private frameworks are loaded with `dlopen` and their symbols are looked up by name, so a symbol that disappears in a future macOS disables one feature instead of stopping the app from launching.

## The path of a tap on the case

```
motion sensor   accelerometer and gyroscope, 800 samples a second each (IOKit HID)
   v
MotionSensor --> MotionPairer --> KnockDetector --> PalmTapRecognizer     KnurlCore, unit tested
                                                         |  double tap or triple tap
                                                         v
                                   PalmTaps: was a key, a button or the trackpad involved?
                                                         v
                                                    GestureRouter --> Actions
```

`MotionSensor` opens the two sensors as HID devices and asks their driver for a report every 1.25 ms. `MotionPairer` lines the two streams up by a stamp both carry. `KnockDetector` finds knocks: a jump in acceleration within 5 ms that stands above the background and above the ringing of the knock before. `PalmTapRecognizer` counts them: two in a row are a double tap, three a triple tap.

Every number in them was measured, on one MacBook Air (13-inch, M4) lying on a desk. The record is the note "What the motion sensor says" in [`Glossary.swift`](../Sources/Knurl/Dev/Glossary.swift), which the dev build prints with `--glossary`.

## Smaller pieces

- `HandFit` in `KnurlCore` watches raw frames for slides along an edge and turns three of them into an edge width and a palm cut-off.
- `DDCMessage` in `KnurlCore` builds and checks the bytes a monitor is sent and answers with.
- `TickGate` in `KnurlCore` decides when a slide ticks: once for each tenth it crosses and once on reaching either end.
- `Player` in `KnurlCore` is the table of media players an edge can scrub through, `ScrubScene` picks one, and `ScrubSlide` decides how far a slide goes and when the player is told. [Scrubbing](#scrubbing) has their rules.
- `SeekKeys` in `KnurlCore` is the table of apps whose own keys move their video. `KeyScene` decides whether a key may be pressed, and `JogSlide` when. [Video in other apps](#video-in-other-apps) has their rules.
- `ShortcutsApp` lists and runs shortcuts through `/usr/bin/shortcuts`.
- `Unlock` keeps the login password in the keychain and types it at the lock screen. When Knurl opens with unlocking on, and when three taps find a password that cannot be read, it removes one that another copy of Knurl saved and switches unlocking off. `SavedPassword` in `KnurlCore` decides whether another copy saved it: only if the keychain refuses it (`errSecAuthFailed`) and says that it is unlocked. It also decides what Settings says of a password that cannot be read: that none is saved, that this copy cannot read it, or that the keychain is locked. Settings looks when its Gestures page opens and each time Knurl comes back to the front. [Unlocking with a tap](unlock.md) covers it.
- `LockScreenSpace` holds the overlay in front of the lock screen. [While the Mac is locked](#while-the-mac-is-locked) covers it.
- `Updater` asks GitHub once a day for the newest version's number, and `UpdateCheck` in `KnurlCore` decides what the answer means: which version is newer, when to ask again, and when Knurl may still say it is up to date. A pre-release is never offered.

## Scrubbing

An edge can be set to the playback position instead of a level. A slide along it then moves the playhead of a media player. No edge does until you set one to it.

Knurl reaches a player with Apple events, which is what AppleScript uses, and a player says in its scripting dictionary what may be asked of it. `Player` in `KnurlCore` holds one row for each of the five that Knurl knows, Music, Spotify, TV, QuickTime Player and VLC: which properties hold the position, the length and the state, and of what type they are. Another player is another row.

### Which player a slide moves

This is decided once, as the slide begins. The players are asked in this order, and no further than needed:

1. The player picked in Settings, if one is, and no other.
2. If none is picked, the app in front, if it is one of the five and has something loaded, playing or paused.
3. If none is picked and a video plays in the app in front, that video, if the app's seek keys are switched on. [Video in other apps](#video-in-other-apps) says how.
4. Otherwise one that plays behind what is in front. Those that make sound on this Mac are asked first, then every other one that is open, because one that plays on a speaker in another room makes no sound here. If two of them play, it is the one that comes first in the list above.

A player that is paused behind another app is left alone, since nothing would show that it moved. Something without a length, such as a radio station, cannot be scrubbed.

When there is no player to move, the overlay says so: that there is nothing to scrub, that the player picked in Settings is not open, or which one has to be connected first. It asks for that only when the player is the picked one, the one in front, or one that is making sound.

### How far a slide goes

By how fast the finger moves. A slow finger moves the playhead half a second for each millimetre, in a song and in a film alike, to go back over a few words. A fast one covers a stretch that grows with the track: all of a song in one slide along the whole edge, and of anything longer than 400 seconds the square root of 400 times its length, in seconds. The two speeds are 30 and 250 mm a second, with a smooth passage between them. On the bottom edge of a 13-inch MacBook Air that comes to:

| Slide | Song, 3 minutes | Episode, 40 minutes | Film, 2 hours |
|---|---|---|---|
| A nudge, 5 mm in 0.4 s | 2.5 s | 2.5 s | 2.5 s |
| Careful, 20 mm in 1 s | 10 s | 10 s | 10 s |
| An ordinary stroke, 32 mm in 0.3 s | 43 s | 3 min | 5 min |
| The whole edge in 4 s | 56 s | 1 min | 1 min |
| The whole edge in half a second | 2 min 50 s | 15 min | 25 min |

These numbers are a choice of feel. The speeds were set against 31 recorded strokes of one hand.

- Sensitivity multiplies all of it. In absolute mode the place you touch is the place in the track, and neither the speed nor the sensitivity plays a part.
- A finger has to move half a millimetre to count as having moved. The longest wander of a resting finger in the recordings was that long, and without this the music would jump under a finger that holds still.
- A slide takes the playhead no nearer to the end than two seconds, or a tenth of a clip shorter than twenty, because at the end a player goes on to the next track. If the track ends under the finger, the rest of that slide moves nothing: what plays then is another one.
- The trackpad ticks as for a level: at every tenth of the track and at both ends.

### What the player is asked and told

- As the slide begins: how long the track is, where the playhead is, and whether it plays. Where the playhead is after that Knurl works out from the finger and the clock, so what the overlay shows is where the player was sent.
- The player's mark in the overlay is not asked of the player. It is cut from the icon that macOS has for the app, the first time the overlay shows that player, and kept until Knurl quits. No track's picture is read.
- During the slide, two of the three again: whether it plays, and then how long the track is. Knurl asks before each order, and about four times a second while the finger rests, trembling or not. A track that somebody has paused stands still in the overlay from then on, and a finger that moves on takes it from there.
- An order leaves only when the player has just said that its track is as long as it was, to the second. Another length means that another track has come on, because somebody asked for the next one or the player faded into it early. No length means that what plays now has none, such as a radio station. The slide ends there. Between the answer and the order lies a short moment, and a track that comes on in it is moved.
- A player that does not say is asked again a tenth of a second later and gets no order meanwhile, because it would carry that out on whatever it plays once it wakes. After a second without an answer the slide ends.
- While the finger moves: where to go, at most four times a second for Music, Spotify and TV, and ten times for QuickTime Player and VLC. The place is worked out as the order leaves, so it is always the newest. The next order waits until the player has taken the last one, for two seconds at most, and then for its word that it is still at the track. A player that hangs has one order waiting for it and no more.
- When the finger lifts: the last place, unless it has been sent already. A slide that begins before that has arrived waits for it and starts from there. It still goes by the app that was in front when it began.
- What the finger did before the player had answered is not lost. It counts from where the player says it was, even if the finger has lifted by then. If no order has left within a second of the lift, none does: a player that begins to move later than that would seem to move by itself.
- As the slide begins a player has half a second to answer each question and is passed over after that. The overlay follows the finger whatever the player is doing. If the player quits, or is taken away from Knurl in System Settings, the slide ends at the next question; if it closes the track, a second later.
- Every event goes to a process that is running, by its number. One addressed to an app by name would open it. No slide opens a player and no check does. The Connect button in Settings opens one, because macOS cannot ask about one that is not open, and so does an Open App action that you set to it.
- No slide makes macOS ask for permission. An event to a player that was never connected comes back refused.
- Spotify's dictionary gives a track's length in seconds and people report milliseconds. A length of ten thousand or more is taken for milliseconds, unless the playhead would then be past the end.
- VLC counts in whole seconds, and by its source it drops an order to go to 0. A slide there goes back to the first second and no further. It goes to the nearest whole second, so a slide stops a whole second short of the end there, however short the clip.

### Video in other apps

A browser has no dictionary to ask where its video is, and neither has IINA. They do have keys that move it, the left and right arrow keys, and Knurl can press those. It does so in no app until you switch that app on in Settings, under the players. `SeekKeys` in `KnurlCore` has a row for each app it knows: Safari, Chrome, Arc, Dia, Edge, Brave, Firefox and IINA.

This goes out blind. No app says where its video is or whether a key moved it, so nothing here follows a playhead. Nobody has tried it on a real video yet either: [Limitations](limitations.md#never-run-for-real) says what that leaves open.

#### When a video plays

An app that plays a video keeps the display from going to sleep, and gives macOS a name for it that it uses for nothing else. macOS lists these holds to whoever asks. Knurl looks for that one name under the process in front, as the slide begins. A video it moved less than three seconds ago counts as playing still, because the app may let the display go while it fetches the new place.

A paused video is not moved, and neither is one that the app does not keep the display lit for. Safari does so only for a video with sound that is not set to repeat, Firefox only for one that has a soundtrack, and the Chromium browsers for a silent one too, if it is large enough in the page. When Knurl finds no playing video in the app in front and nothing plays behind it, the overlay says so.

#### What keeps a key out of the wrong place

An arrow key moves the caret in what somebody is writing, a slider, the choice in a list. So Knurl looks at all of this as the slide begins and again before every single key, and the key goes out within a twentieth of a second of that look or the look is taken again. If one thing is not as it should be, no key is pressed, the slide is over, and the overlay says why.

- The Mac is not locked, and the screen is this account's. Keys at a lock screen go to the password field.
- The app is the one in front, and its switch is on.
- Knurl is on, the edge still has the playback position, and no player has been picked in Settings since the slide began.
- Knurl has Accessibility access.
- No app has asked macOS for secure keyboard entry, as a password field does.
- Nobody holds ⌘, ⇧, ⌥ or ⌃. An arrow key means something else with each of them.
- The app says what has the keyboard, and that thing says so too. One that does not say is asked again for up to a second, and a slide that begins in the meantime waits for that.
- It takes no text: by its kind, because its text or the selection in it could be set, or because it is part of something that can be written in.
- The caret does not stand in anything like that either. While a field shows suggestions, Chrome and Firefox say that the one marked has the keyboard, and an arrow key would still move the caret in the field.
- In a browser it is the page, or a group, a button, a check box or a link on the page. That is what a click on a player leaves the keyboard with. Between it and its page there are only groups and plain lists. Everything else is refused because it is not on this list: sliders, lists to choose from, menus, tabs, tables, trees, toolbars, the browser's own fields and buttons, and whatever nobody thought of.
- It does not call itself an application, nor does what it is in, as far as its page, nor one of the first eight things in it. That is how a page says that it keeps the keys for itself: a spreadsheet, a drawing, a game. Some players say it too, and get no key.
- It is not the page of a frame, and not a group that holds nothing or holds another page. Mail and document sites keep what is being written in a frame, and a frame that has not said yet what in it has the keyboard looks like one of these. Safari's own word for a video is enough without anything in it.
- In IINA it is the window itself and not something in it.

A page can give the arrow keys a meaning of its own and say so nowhere. Knurl cannot see that, and [Limitations](limitations.md#known-limits) names where it matters.

#### How a slide presses

One press for every 8 mm of finger, the first after 4.5 mm. How fast the finger moves makes no difference, nor whether slides are relative or absolute. Sensitivity does.

| Slide | Presses |
|---|---|
| A nudge, 5 mm | 1 |
| Careful, 20 mm | 2 |
| An ordinary stroke, 32 mm | 4 |
| The whole bottom edge of a 13-inch MacBook Air | 13 |
| Its whole right edge | 8 |

- Two presses are at least a tenth of a second apart, about as fast as macOS repeats a key that is held down. What a flick still owes when the finger lifts is pressed after it, and nothing is pressed any more once the finger has been gone for a second.
- One slide makes 20 presses at most, whatever happens.
- A finger that turns back takes back what has not been pressed yet, and then presses the other key.
- The trackpad ticks with every press. The overlay counts them: "3 steps forward" in a browser, where a step is as long as the page makes it, which YouTube and Netflix give as 5 and 10 seconds. IINA comes with 5 seconds a step, so there it says "+15 s".

These numbers are a choice of feel too.

#### What the app is asked and sent

- What kind of thing the app itself is, and what kind of thing has the keyboard in it. Whether that says so itself, whether its text or the selection in it could be set, and whether it is part of something that can be written in. What kinds of things it is in, out to the window, and what kinds the first eight things in it are. What kind of thing the caret stands in, and whether that takes text. If the app names nothing, where its window is and what kind of thing is in the middle of it, because that makes a Chromium browser look at its page. Never a title, a text, a value or an address.
- It has half a second for all of these together. No app is asked but the one in front, and only if its switch is on and a video plays in it.
- A browser that is asked begins to keep a description of its pages, the one it keeps for VoiceOver, and that is some work for it. When it stops is up to the browser.
- The key goes down and up again, in the process that was asked and in no other, without any modifier.

## What keeps it from firing by accident

### An edge slide

An edge is where a resting palm, a scroll and an ordinary pointer movement all end up, so a slide has to earn its start. All of these must hold:

- The finger landed inside the edge strip. One that wandered in from the middle is ordinary pointing.
- It was the only finger on the pad from the moment it landed, and stayed alone for 70 ms. The second finger of a two-finger scroll lands inside that time.
- It moved briskly along the edge: the activation distance within 0.4 s, and at least twice as far along the edge as across it. A palm creeping along the edge never covers the distance in time.
- Its contact patch is shorter than the palm cut-off, so finger-sized and not palm-sized.
- No key was pressed in the last 0.35 s, and no mouse button is held, so typing and dragging are left alone.

### A corner tap

A corner tap has to land and lift inside the corner, alone, quickly and without moving. A finger that was already resting on the pad when a setting changed or the trackpads restarted counts for nothing until it lifts. With Accessibility a press of the trackpad in a corner counts as soon as it goes down. Without it Knurl does not hear of presses, and a short one counts as the tap it looks like.

With Corner taps set to double, the first tap arms its corner and a second one in the same corner, counted within 0.45 s, fires it. A tap in another corner arms that one instead. For 0.4 s after a corner has fired no tap counts. With Corner taps set to single a corner fires at once and is never armed.

The trackpad drawing in Settings and in the tour shows both. An armed corner has a faint light in it for as long as a second tap would still count, and a corner that fires blooms and fades. A corner with nothing set for it is not armed, does not fire and does not light. There is one drawing for every trackpad: with two, it lights the corner that was tapped last.

### A tap beside the trackpad

Taps beside the trackpad are heard by a sensor that also feels typing, clicking and a cup being put down. Two or three knocks count as a tap only if all of these hold:

- Each knock comes 0.10 to 0.50 s after the one before, and the first after 0.3 s of quiet.
- After two knocks Knurl waits for a third: 1.6 times the gap between the first two, at most half a second. If nothing is set for a triple tap and unlocking is off, it does not wait, and a double tap answers 0.15 s after its second knock.
- A third knock keeps step with the first two: slow, slow, quick is not a triple tap. A fourth knock within 0.15 s of the third cancels the lot. One that comes later is not part of the tap, and the three stand.
- Each knock stands out from what the case was already doing, so the ringing of one knock is not taken for the next, and on a train the bar rises by itself.
- A knock with less than a third of the strength of the strongest one is a stray. It is not counted, and it is not held against the tap.
- The knocks landed on the case. A tap there snaps the case round, sharply for its strength, and the gyroscope shows it before the accelerometer shows the knock. A knock on the desk comes up through the feet and turns the Mac slowly or not at all: one such knock among them and it is not a tap.
- Neighbouring knocks did not move the case opposite ways, which one finger on one spot does not do. Two things are compared, the way each knock first pushed the case and the way it first swung it round, and the tap is refused when the two knocks come out nearer opposite than at right angles, taken together. The swing is read from the first swing alone, because the case swings straight back.
- No key, mouse button or trackpad touch from 0.3 s before the first knock on. Typing never counts, and neither does a tap on a corner.
- The Mac is lying still, not being carried or shifted.

### One gesture, one action

A corner tap also jolts the case, and a corner and a tap on the case can be set to the same thing. Two guards stand between that and a mute that undoes itself: a finger landing on or leaving the trackpad cancels a tap on the case heard at the same moment, and the same action coming from another place within half a second of it is refused, once. The two are compared by when they happened, since a tap on the case is accepted a moment after its last knock.

### While the Mac is locked

A corner or a tap runs only what the keyboard's own media keys do there: mute, play or pause, next and previous track. Apps, shortcuts and keys wait until it is unlocked. An edge slide is not held back: it changes the level its edge is set to, which is volume, brightness or the keyboard backlight, or it moves the playhead of a player you connected. If there is none to move, the overlay says only that there is nothing to scrub and names no player. No seek key is ever pressed there.

The overlay shows there too: the level meter while an edge is slid, and the label of those four actions, also when it says why one could not run. It is drawn in front of the lock screen, where whoever stands at the Mac sees it, so nothing else of Knurl's is. Any other label stays behind the lock screen, on the desktop.

- It shows only while the Mac is locked, its display is lit and this account is the one on the screen. When the touch that asks for it is the one that lights a dark display, it shows as soon as the display is lit, for what is left of its time.
- It lets every click through and never takes the keyboard.
- It goes at once when the Mac is unlocked, when the display goes dark, when another account takes the screen and when the Mac goes to sleep. What is left of it shows on the desktop. After a sleep nothing of it comes back.
- If nothing takes it away it goes by itself, five seconds after it was last shown, even if Knurl's main thread hangs. So the meter of a finger that lies still on an edge for longer than that is gone until the level changes again.
- At the middle of the bottom edge macOS draws the account's picture and the password field. A meter or a label that belongs there sits 180 points up, which is meant to clear them. Nobody has looked.
- The meter of an edge that scrubs carries the edge's symbol there, and not the player's mark. How far the track has got still shows.

macOS stacks its spaces by a level of their own, and a window's own level only counts inside its space. The desktop and full-screen apps are at 0 and the lock screen is at 300, so no window level is high enough. Knurl keeps a second panel for the lock screen in a space of its own at 400, made when an overlay is first wanted there. Two things are read back from the window server: the level the space got, and the space the window ended up in. If either differs from what was asked for, the overlay counts as refused. What the calls that show and hide the space return is kept for the developer build's journal and not acted on. If this macOS lacks one of the calls, or will not have such a space, the overlay stays behind the lock screen and nothing else changes.

Once the display is dark the motion sensor is off and a tap on the case is not heard. With [unlocking](unlock.md) on it stays on for two minutes more at the lock screen, and in that time three taps unlock and no other tap does anything. Once Knurl has typed the password and the Mac is still locked, it does not: nothing more is typed until the Mac has been unlocked by hand, so until then the sensor goes off with the display. It goes off at once when the Mac says it is going to sleep, and comes back on when the display next wakes, or when the Mac wakes with its display still lit. A copy of Knurl opened behind a dark display listens for nothing until the display has been lit.

## The settings behind the rules

| Setting | What it changes | Default |
|---|---|---|
| Edge width | How wide the strip along each edge is | 8 mm |
| Corner size | The side length of the corner zones | 13 mm |
| Palm cut-off | A touch longer than this is taken for a palm and ignored | 22 mm |
| Sensitivity | How much of the range a full-length slide covers, and how far a slide scrubs | 1.00×, all of it |
| Activation distance | How far a finger must travel along the edge before the slide takes over | 3 mm |
| Slide mode | Relative (grab anywhere, the level moves by how far you slide) or absolute (where you touch is the level, or the place in the track) | Relative |
| Player | Which player an edge scrubs through: the one the rules above pick, or always the same one | Automatic |
| Video in other apps | Whether a slide presses an app's own arrow keys while a video plays in it, one switch for each app | Off |
| Corner taps | Single or double | Double |
