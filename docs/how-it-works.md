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
- `SeekKeys` in `KnurlCore` is the table of apps in which Knurl moves a video that no dictionary reaches. `SeekBar` says which slider on a page is its seek bar and what that says, and `SteppedSlide` when it is stepped. `KeyScene` decides whether a step or a key may go out, and `JogSlide` when a key does. [Video in other apps](#video-in-other-apps) has their rules.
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
3. If none is picked and a video plays in the app in front, that video, if the app is switched on under Video in other apps. [Video in other apps](#video-in-other-apps) says how.
4. Otherwise one that plays behind what is in front. Those that make sound on this Mac are asked first, then every other one that is open, because one that plays on a speaker in another room makes no sound here. If two of them play, it is the one that comes first in the list above.
5. Otherwise a video that is paused on the page in front, if that app is switched on and its page shows a seek bar.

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

A browser has no dictionary to ask where its video is, and neither has IINA. Knurl has two ways to move a video there, and uses neither in any app until you switch that app on in Settings, under the players. `SeekKeys` in `KnurlCore` has a row for each app it knows: Safari, Chrome, Arc, Dia, Edge, Brave, Firefox and IINA.

- **The seek bar of the page.** Many players draw their seek bar as a slider that a screen reader can use. It says where the video is and how long it is, and it can be told to go a step forward or back. Where the page in front shows one, Knurl steps it, and the video scrubs like a track: the meter shows its time, its length and the browser's mark.
- **The app's arrow keys.** Where the page shows no such bar, or the bar turns out to be no use, Knurl presses the left and right arrow keys. That goes out blind. Nobody says where the video is or whether a key moved it, so the overlay counts the presses and follows nothing. IINA has no pages, and is moved by its keys alone.

The seek bar was measured on YouTube's page and on the W3C's example of a seek slider, in WebKit and outside any browser. By hand, on one Mac, a video has been scrubbed by its seek bar in Safari, Chrome, Arc and Dia, and, with an earlier test copy, by the keys in one of them: [Limitations](limitations.md#used-by-hand-never-measured) says what that leaves open.

#### The seek bar of a page

As the slide begins Knurl asks the app in front what kind of thing it is and what has the keyboard. From there it goes outwards, asking each thing what kind it is and what holds it, as far as the window, and takes the outermost page on that way. Where that leads to no page, because the address field has the keyboard or nothing says that it does, it asks where the window is and what is in the middle of it, and goes outwards from that in the same way. The page is then asked for the controls that can be seen on it, which is what a screen reader asks for its list of controls, and each control for its kind. Each slider among them is asked where it stands, between what ends, how wide it is, and for its own words for where it stands.

A slider is taken for a seek bar only if its words tell two times and nothing else that counts: the time gone and the whole, as "0 Minutes 25 Seconds of 10 Minutes 34 Seconds" does, or "0:45 of 6:00". Only the digits are read, so the language does not matter. Digits with one point, comma, apostrophe or space between them are one number, as in 3.5, 1,000 and 1 000, and a number written so is no part of a time: "3.0 of 5.0" is a mark and "1,000 of 5,000" a count. Words longer than 200 characters are not read at all. More than six numbers are no two times, and neither is anything that comes to more than a million seconds. The numbers have to tell the same. Either the slider counts in seconds, ends at the whole to the second and stands where the time gone says, to a second and a half. Or it stands at the same share as the two times. One that counts in seconds also says how its words are meant, so there a part of a time may be left out for being nought: the W3C's own example of a seek slider said "1 Minute 30 Seconds of 5 Minutes" at 90 of 300, and is read as that. Everywhere else both times have to be written in minutes and seconds at least. A browser may give a page's sliders no numbers at all and nought for both ends, and then the words alone are gone by, unless they come to a day or more.

- A slider for the volume says one number and is none. Neither is a bar that says a percentage alone, or one time.
- A time whose parts stand apart by a point or by one space, "10.34" or "0:25 10:34", is one number by that rule, and so is the last part of a time that is written to the tenth of a second, "0:45.2 of 6:00.5". Such a bar is not read, and the keys move its video.
- Of two sliders that pass, the wider one is taken. A page with two players has two, and the bigger one is the one somebody watches.
- A player in a frame has a page of its own. The page around it is asked, which finds what is in the frame too.
- The page is asked for 96 controls at most. YouTube's showed 28.
- The app has half a second for all of this together. A browser that has not described its page yet is asked again every tenth of a second, for half a second, as long as nothing speaks against a step by then. After that the keys do it, where a video plays. Chromium describes no page until something that reads the screen has asked. By its source, being asked what kind of thing the app is starts that in some versions and a question to the page itself in others, which is why both are asked, and the description comes a moment later.

#### How a slide steps

A step is what a screen reader's "increase" and "decrease" do to a slider. On YouTube's page that was the page's own arrow key, given to the bar and to nothing else: 5 seconds, times how fast the video plays. This is what was measured of that bar, in WebKit on a MacBook Air (13-inch, M4) with macOS 26.5.2 on 26 December 2026, and the rules follow from it.

- While a video plays and nobody touches it, the bar's number stands where it last was. So nothing it says is believed until a step has gone out and it has changed, and the meter shows nothing before that.
- A step that comes by itself is answered: 10 to 160 ms later the bar says where the video is now. Knurl gives it 0.3 s. A few answers never came, one of them while the video was loading, and the step had arrived all the same.
- Steps in quick succession all arrive, 30 with no time between them and 80 that were 5 ms apart. But the bar is left at a place that the video passed on the way, for six seconds and more. So the steps of a run are counted, and the bar is asked afresh before the next step that is read back.
- A video that is paused takes steps and answers them like one that plays.

How far a slide goes is decided as for a player: by how fast the finger moves, with the same two speeds, the same reach, the same sensitivity and the same two modes. [How far a slide goes](#how-far-a-slide-goes) has the numbers. What differs is that the video gets there in steps.

In absolute mode the place the finger is at is the place in the video, as over a player: each time the finger moves, the video is owed the way from where it is to there, and under a finger that rests it plays on. Until the bar has answered a step nobody knows how far that way is. So where nothing seems owed, the first move of the finger sends one step back to hear from the bar, and a step back cannot end the video. Where the finger points is a place and no count, so what is owed is worked out again from every answer of the bar, and the first step after 0.4 s without one is read back whatever is owed. A finger rests for as long as it wanders no further than half a millimetre.

A step goes as far as its page makes it go, so one can take the video past the place the finger points at: past it the way the steps went since the bar's answer before, wherever that answer said the video was. That is told from the bar's answer to a step, so not at the first answer of a slide, the first after a run or the first of a bar that was taken up, and not where as many steps went back as forward since the answer before. After one step, the video is left where it is unless it was nearer just before that step. Where it was nearer, what is owed from where it is now is stepped like any other way, and so it is after more steps than one, where the place may lie between them. At the third time past that is told so, the video is left where it is whatever. Where it is left, nothing more goes out until the finger moves.

Where the video was just before a step is one step before where it is now, once it is known how far a step goes on this page. Until then it is what the bar said just before the step, where the bar can be taken at its word, and that takes two things. The video is paused or taken to be, and cannot have begun again since the bar's answer before; or the step went out no later than 0.6 s after that answer. And one step can have led from what the bar said to what it says now: the way the step went, and no further than 21.5 s, which is a step of 5 s at four times the speed and a second and a half. A bar that said a place from which no step leads here was not where its video was. One that has said nothing for longer, over a video that plays, may be behind its video or beside one that stands still, and so may one that has said something new by itself since: nobody can tell which. And a video that is taken to be paused may play all the same, as one that is set to repeat does in Safari. Where it stands earlier than at the bar's answer before, and can have come to its end since and on to where it is now, by playing at four times the speed or by its steps and with a second for a bar that counts whole seconds, it may have begun again unseen, and what its bar said before the step is as old as that. In each of these the video is taken to have been 5 s before where it is now, which is as far as a step is taken to go until that is known.

Something else can move the video under a finger that rests: a click on the page, a chapter, a page that puts the video back after every step. That is told in three ways. Before a step, the bar says a place that the video cannot have played to since its answer before: further from there than four seconds for every second since, and a second and a half. Or its answer to a step went the other way than the steps since its answer before: to an earlier place after steps forward, or after steps back to a later one than the video can have played to in that time. Or another bar of a video as long is taken up. Each time, in absolute mode, what is owed is worked out again from where the video is now. That is done three times between two moves of the finger, and after that the video is left where it is until the finger moves. So between two moves of the finger the answers of a bar tell of three times past the place at the most, and what else moves the video is followed three times. In relative mode the finger points to no place: what it has asked for is still owed from wherever the video is now, nothing is worked out again and nothing is counted, and the steps go out until what was asked for is done. In either mode an answer that went the other way says nothing about how far a step goes. A step whose answer does not tell of it, as the first of a slide, can take the video past the place once more than that.

- A step is made once half of one is owed. With steps of 5 s, a slow finger makes the first after 5 mm and one more every 10 mm.
- A step by itself is read back: the bar is asked where the video is, about a hundred times a second, until it says another place or 0.3 s have passed. Two such steps are at least a tenth of a second apart.
- A flick owes many steps at once. They go out in runs of up to ten, each 5 ms after the browser has taken the one before, and the trackpad ticks once for each run.
- The first steps of a slide go out one at a time and are read back, however fast the finger is: three of them as a rule. The first says where the video is, and the next two how far a step goes on this page, as a multiple of 1.25 s: that is what YouTube's speeds come to. A step counts for that only if the bar answered it by itself, no later than 0.6 s after its answer before, the answer did not go the other way than the step, and neither the start nor the end of the video can have cut it short. Two count together only in a row and the same way. A bar counts in whole seconds, and a video that plays is taken to play at its usual speed while a step is measured, though it may play at twice that or hardly at all. So how far a step goes is settled only once one multiple fits what was measured and no other does, which takes a step or two more over a video that plays, where the answers take long. Until then a step is taken for 5 s. After a run, the next step that comes by itself after 0.4 s without one is read back again, and puts right what the count got wrong.
- The meter goes ahead of the steps, as it does over a player. It shows where the page said the video is and the whole steps that the finger has asked for since.
- No step is meant to go into the end of the video, where a page goes on to the next one: steps forward are counted off against the room before the end, by where the video is taken to be. Until the bar has answered a step, that is where the bar said when it was found, played on from there. Until it is known how far a step goes, the room is counted in steps of 5 s, so a step that goes further can still run into the end. Back at the start a page stops by itself, so the last step back may be a short one.
- While the finger is down the trackpad ticks as the bar is found, with every step that goes by itself, once for every run, and as the finger pushes past an end.
- What a flick still owes when the finger lifts is stepped after it. No run begins later than three seconds after the lift, and one that has begun by then is finished. What is left is let go. While those steps go out the meter stays up and points where the video is about to be, and at the end it shows where they got to. A meter that has gone by then is not brought back: it goes 0.9 s after the last step or answer. A fast slide along the whole edge owes a film of two hours some 340 steps. How many of those a browser takes in three seconds has not been measured. A made-up page that takes a step at once took 433 in most runs of the self-test and up to 503 in some, on a MacBook Air (13-inch, M4), the last one three seconds after the lift. The self-test prints the count. Three seconds are a choice of feel, not a measurement. A step that would be read back is not made any more once the finger has been gone for a second. Both limits are told before the app is asked which page is in front, and where the app is slow to say, that can take up to three quarters of a second more.
- Where a slide ends before its steps are all made, because its app has gone behind another, its page is too slow, or the bar is gone, is another video's or threw the video, the steps of a run that did go out are counted, what is still owed is let go and the meter is left where the steps got to. The stepping is over too once a video that plays has come to its end, by where it is taken to be since its bar last answered a step: it is another one by now, or none. One whose bar has answered no step yet is still stepped, since that bar may have been old when it was found. The slide finds that out when it is next asked for a step. Until then what the finger does is kept, and the meter stays where it is: a step back that was already on its way takes the video back from its end, and the slide goes on from there with what the finger has done in between, counted from where that step left the video. So it does where the bar, asked a moment before, says a place that the video cannot have played to, as told above, and where another bar is taken up. Once the stepping is over, what was kept is let go with the rest, and a finger that moves on asks the bar for nothing more, whatever ended it: nobody makes a step for that slide any more, the meter stays where it is, and the next time it is drawn it is stretched past no end any longer. Where the bar does not answer, says the start or takes no step, the arrow keys take over under the same finger over a video that plays, as told below, and the count of their presses takes the meter's place. A video that is paused is moved by its bar or not at all, and no key is pressed for it.
- A slide that begins ends the stepping of the one before it: on whatever edge, whatever that edge is set to, and though it may be over again by then. No step goes out after the one under way, and none that waited for the app to say which page is in front. A bar that says nothing is not looked for any more, and the bar is not asked where the last step took the video.

#### When the bar is no use

- **It does not answer.** Until it is known how far a step goes on this page, two steps in a row that the bar does not answer end the stepping: the first two of a slide, or two later ones, as when a video is loading. Nothing here knows where the video is then. The arrow keys take over under the same finger. After a bar that answered no step of the slide they get all of it, since its steps may have moved nothing. After one that had answered they press only what the finger does from there on. The meter stands where it was until a key is counted, and from then on the overlay counts the keys. The steps may have moved the video all the same. Once it is known how far a step goes, a step that gets no answer is counted like a step of a run.
- **It says the start.** A video at its start goes nowhere on a step back, and its bar has nothing new to say. Two steps back from a bar that says the start look like a bar that does not answer, and are not held against it: the keys take over as they do above, and the next slide tries the bar again. A video that is paused there is left alone, and nothing is said.
- **It takes no step.** If the browser refuses the first step, the keys take over at once.
- **It throws the video.** A step that takes the video further than a minute is none. By WebKit's source, a slider that the browser moves by itself goes a twentieth of its length for a step, six minutes of a film of two hours. This is judged when the bar answers a step, from its answer before: further than a minute for each step in between, on top of what a video plays in that time at four times the speed. It is not judged at the first answer of a slide, at the first after a run or after another bar was taken up, or where as many steps went back as forward in between. A video that is earlier than it was, may have come to its end since by playing or by those steps, and stands no further from its start than it can have got from there in that time, is taken to have begun again and is not judged, with a second allowed for a bar that counts whole seconds. So the slide ends at the second step that the bar answers at the earliest, and the next one uses the keys. Where the bar says before a step that something else has moved the video, a click on the page or a chapter, that is not the step's doing. The steps are counted and judged from there, and a row of measured steps ends there. An answer to a step that went the other way than the steps, and no further than a throw, is not the step's doing either: it counts as something else that moved the video, and [How a slide steps](#how-a-slide-steps) has what is done about that. A row of measured steps ends there too.
- **It is gone, or it is another video's.** A bar that says it is no more, says another length, or no longer says two times, ends the slide. So does one that took a step and then takes no more. If either comes after a step, before the bar has answered a single one, it is not tried again for that video: every slide would end after one step and show nothing. One that had answered is tried again at the next slide, since its page may only have put it away for a while, and so is one that went before any step had gone to it.
- **It is late.** A bar that is gone says so at once. One that says nothing for the quarter of a second it gets belongs to a browser that is busy. It is asked once more, and if that is late too the slide ends. The time that a late question took is no part of what the bar gets to answer a step in. A step that was not taken in that time ends the slide at once, with no step after it and no key, because it may still arrive. So does an app that does not say in time which page is in front, where no bar of this video is found there. A bar whose page ends two slides in a row so is no use from then on. A slide in between that came to its end after the bar had answered a step starts that count again, and so does one that the next slide cut off after it had.
- A bar that was no use is not tried again while its page shows the same video: one that left the first two steps of a slide unanswered, one that took none, one that threw the video, one that went or took no more steps after a step, before it had answered one, and one whose page was too slow at two slides running. A video is known by its length and the process that shows it, and by nothing else. Sixteen are remembered, and sixteen whose page was too slow for a slide and has kept up with none since, until Knurl quits.
- After two bars in one browser that never answered, and none that did, that browser is not asked for a seek bar for ten minutes. One that carries out no step at all would otherwise cost every new video a slow slide.
- A video that is paused is moved by its bar or not at all. Nothing but its page says that it is there, and no key is pressed for it.

#### What keeps a step out of the wrong place

A step goes to the seek bar itself and not to whatever has the keyboard. On YouTube's page, with the caret in the page's search field, two steps moved the video while the field heard no key and kept its caret. So what has the keyboard is not asked for a step, and neither a text field nor secure keyboard entry nor a held modifier key holds one back. This is looked at as the slide begins, and again before every single step, before every question to the bar, before the app is asked which page is in front, before the page in front is looked through for a bar, and before a browser is asked once more for a page that it had not described:

- The Mac is not locked, and the screen is this account's.
- The app is the one in front.
- Knurl has Accessibility access.
- The app's switch is on.
- Knurl is on, the edge still has the playback position, and no player has been picked in Settings since the slide began.

If one of these is not so, the app is asked nothing more, no step goes out, the slide is over, and the overlay says why: that the app is not in front any more, that Knurl needs Accessibility access, or "Nothing to scrub" for the rest. It says nothing where another slide has begun by then, or the finger has been gone for more than a second. A slide that begins so over a video that does not play says "No playing video found" instead, unless it is the access that is missing or the Mac is locked: a lock screen is told "Nothing to scrub" and no more. Where the refusal comes only while a browser is asked once more for a page that it had not described, such a slide says "No playing video found" whatever the reason but a locked Mac.

The bar that was found is still there to be stepped when somebody has gone to another tab, or to another window of the same browser. So before every step that goes by itself, and before every run, the app is asked again which page is in front, with the questions that found it. It is asked that also when the bar says nothing, before the bar is taken to be gone. If that is another page than the bar's, or the app does not say within a quarter of a second, the page in front is looked through for its seek bar. A bar that says nothing is looked for there whatever that page is called, since its own page may have made it anew. A bar there of a video as long, to a second and a half, is stepped from there on.

Whether it is the same bar is told by where it stands. Where the bar before last said, where the steps since have taken the video by the count, or anywhere between the two, to a second and a half, it is the same bar under another name: a browser may come to call the same page something else, and a run leaves a bar at a place on the way. While a step is being read back, before it is known how far a step goes, so is a bar that stands up to 20 s further the way that step went than the bar said before it, to the same second and a half: the step may have taken it there. Anywhere else it is another video's. That one is not measured against the bar before. How far its steps go is measured afresh, a step that the bar before was still to answer is not waited for, and the meter shows nothing new until this one has answered a step.

Anything else ends the slide: no step, no key, and nothing held against the bar unless the app was too slow to say. The page in front is looked through twice between two steps and no more. A bar that is yet another at the second look ends the slide in the same way, and one that says nothing where it was found again is gone. Within a run the page is not asked again, so the steps of a run that are left when a tab changes, nine at most, still go to the bar that was found.

#### When a video plays

An app that plays a video keeps the display from going to sleep, and gives macOS a name for it that it uses for nothing else. macOS lists these holds to whoever asks. Knurl looks for that one name under the process in front, as the slide begins. A video it moved less than three seconds ago counts as playing still, because the app may let the display go while it fetches the new place.

The keys move no paused video, and none that the app does not keep the display lit for. Safari does so only for a video with sound that is not set to repeat, Firefox only for one that has a soundtrack, and the Chromium browsers for a silent one too, if it is large enough in the page. Such a video is moved only by the seek bar of its page, and is taken to be paused: its meter stands still between two steps. When Knurl finds no playing video in the app in front, no seek bar on its page and nothing playing behind it, the overlay says so.

#### What keeps a key out of the wrong place

An arrow key moves the caret in what somebody is writing, a slider, the choice in a list. So where the keys do it, Knurl looks at all of this before the first key and again before every single one, and the key goes out within a twentieth of a second of that look or the look is taken again. If one thing is not as it should be, no key is pressed, the slide is over, and the overlay says why.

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

Where the keys do it: one press for every 8 mm of finger, the first after 4.5 mm. How fast the finger moves makes no difference, nor whether slides are relative or absolute. Sensitivity does.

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
- For the seek bar: what kind of thing the app is, what kind of thing has the keyboard and what kinds it is in, out to the window. If that leads to no page, where the window is, what is in the middle of it and what kinds that is in. Of the page, the controls that can be seen on it, 96 at most, and of each its kind. Of each slider among them, where it stands, between what ends, how wide it is, and its own words for where it stands. A page can write what it likes there. Knurl reads the digits in it, and nothing of words longer than 200 characters. Never what a page or a control is called, an address, or anything written on the page.
- None of what a page says is written down or logged. This much is kept until Knurl quits: of a seek bar that was no use, how long its video is and which process showed it, for sixteen of them at most; the same of a bar whose page was too slow for a slide over its video and has kept up with none since, for sixteen more; and of a process, how many of its bars never answered a step and when the last one did not, or that one of them did.
- It has half a second for all the questions of one kind together. No app is asked but the one in front, and only if its switch is on: that is looked at before each search for the page and before each question to a bar, and the look before a search holds for all of that search, up to half a second. It is asked for a seek bar when a video plays in it, and also when none does and no player is there to move instead. During a slide it is asked again which page is in front, before every step that goes by itself and before every run, and also when its bar says nothing.
- A browser that is asked begins to keep a description of its pages, the one it keeps for VoiceOver, and that is some work for it. When it stops is up to the browser.
- The seek bar is told to go one step forward or back, as a screen reader tells it, and asked where it stands after that. Each of these gets a quarter of a second.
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
- At the middle of the bottom edge macOS draws the account's picture and the password field. A meter or a label that belongs there sits 180 points up, which is meant to clear them. That it does has not been confirmed.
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
| Video in other apps | Whether a slide moves a video in an app, by the seek bar of its page or by the app's own arrow keys, one switch for each app | Off |
| Corner taps | Single or double | Double |
