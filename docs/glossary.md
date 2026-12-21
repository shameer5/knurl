# Knurl glossary

Developer notes. Not part of the app people install.

## Places on the trackpad

Use these to say where something happened.

### Edge zone

*Also said:* edge, strip, side

The strip along one side of the trackpad where a slide is allowed to start.

*Where:* The tinted strips on the trackpad drawing in Settings.

### Edge width

*Also said:* strip thickness, how far in the edge reaches

How far the edge zone reaches in from the rim, in millimetres.

*Where:* Settings, Feel: Edge width. 4 to 20 mm, 8 by default.

### Corner zone

*Also said:* corner, corner patch, hot corner

The square in a corner of the trackpad where a tap or a click counts as a corner tap.

*Where:* The corner patches on the trackpad drawing in Settings.

### Corner size

The side length of a corner zone, in millimetres.

*Where:* Settings, Feel: Corner size. 8 to 25 mm, 13 by default.

### Palm cut-off

*Also said:* palm limit, palm size

The length of a contact above which a touch is taken for a palm and ignored.

*Where:* Settings, Feel: Palm cut-off. 14 to 34 mm, 22 by default. Hand fitting sets it.

### Landing depth

*Also said:* how far in the finger rides

How far in from the rim a finger rides over the first 10 mm of a slide. The edge zone has to be wider than this or the slide never starts.

*Where:* The tour's page "Fit it to your hand" shows it for the last slide.

### Front and back

*Also said:* near me, near the keyboard, top, bottom

Front is the trackpad edge nearest you and back is the edge nearest the keyboard; what the app calls the top edge is the back.

*Where:* Debug console, Live: y reads 0 at the front and 1 at the back.

### Along and across

Along is movement parallel to an edge, across is movement toward the middle of the pad; a slide has to be mostly along.

*Where:* Debug console, Log: "moved in from the edge" means too much across.

### Usable span

The middle 85 % of an edge, which is as far as a fingertip's centre can reach; it is treated as the full 0 to 100 % range.

*Where:* Fixed in the engine: EngineConfig.usableSpan.

## Gestures

What a finger does, and what the app calls it.

### Edge slide

*Also said:* swipe along the edge, slider, scrub

One finger landing in an edge zone and moving along it, which turns that edge into a slider.

*Where:* Settings, Gestures: choose what each edge controls.

### Activation

*Also said:* kicking in, the gesture starting

The moment the app decides a touch is an edge slide and starts changing the level.

*Where:* Debug console, Log: "slide began".

### Activation distance

*Also said:* dead zone, how far before it starts

How far the finger must travel along the edge before a slide activates.

*Where:* Settings, Feel: Activation distance. 1 to 8 mm, 3 by default.

### Activation window

The time limit for covering the activation distance (0.4 s), so slow creeping never counts.

*Where:* Fixed in the engine: EngineConfig.activationWindow.

### Dominance

The rule that movement along the edge must be at least 2 times the movement across it.

*Where:* Fixed in the engine: EngineConfig.dominance.

### Settle time

*Also said:* landing pause

How long a finger must have been down, alone, before its slide can begin (0.07 s). The second finger of a two-finger scroll usually lands inside it, which is how a scroll that starts at the edge is told from a slide.

*Where:* Fixed in the engine: EngineConfig.settleTime.

### Relative slide

*Also said:* grab anywhere, nudge

A slide where the level moves by how far you slide, starting from wherever it already was.

*Where:* Settings, Feel: Slide mode, Relative. The default.

### Absolute slide

*Also said:* the edge is the bar, jump to position

A slide where the spot you touch is the level, so the far end of the edge is 100 %.

*Where:* Settings, Feel: Slide mode, Absolute.

### Sensitivity

*Also said:* speed, gain, how fast it moves

How much the level changes for a given slide distance in relative mode; at 1 a full-length slide covers the whole range.

*Where:* Settings, Feel: Sensitivity. 0.25 to 3.

### Corner tap

*Also said:* tap in the corner, double tap

A quick light touch that lands and lifts inside a corner zone without moving (under 0.35 s, under 2.5 mm).

*Where:* Settings, Gestures: choose what each corner does. Feel: single or double tap.

### Corner click

*Also said:* pressing the corner, double click

A physical press of the trackpad by a finger that landed in a corner zone; it counts the same as a corner tap.

*Where:* Needs Accessibility access, so the click can be kept from reaching whatever is under the pointer.

### Trigger

*Also said:* fire, go off

A corner action running because the required number of taps or clicks arrived in time.

*Where:* Debug console, Log: "hit 2 of 2", then the action.

### Tap interval

The longest pause allowed between the two taps of a double tap (0.45 s).

*Where:* Fixed in the engine: EngineConfig.multiTapInterval.

### Cooldown

A short pause after a trigger (0.4 s) in which corner taps are ignored, so one gesture cannot fire twice.

*Where:* Fixed in the engine: EngineConfig.triggerCooldown.

### Run Shortcut

*Also said:* automation, a shortcut from the Shortcuts app

A corner action that runs one of your shortcuts from the Shortcuts app, chosen by name. Not the same as Keyboard Shortcut, which presses keys.

*Where:* Settings, Gestures: choose Run Shortcut for a corner, then pick one in the row that appears under it.

### Mute Sound and Mute Microphone

Two corner actions: the first silences what the Mac plays, the second what it hears. The microphone is muted with its own mute switch; one without a switch cannot be muted.

*Where:* Settings, Gestures. The toast says "Microphone muted" or "Microphone on".

### Hand fitting

*Also said:* calibration, fit to my hand, measure

3 slides along any edge, measured while gestures are paused. The edge width becomes the deepest landing depth of the last 5 slides plus 2 mm, and the palm cut-off 2 times the widest fingertip.

*Where:* The tour's second page. Settings, Feel: Fit to my hand. Undo puts both values back.

### Measured slide

A slide that hand fitting counts: one finger alone, at least 20 mm along an edge, twice as far along as across, starting within 14 mm of the rim.

*Where:* The fit page counts them: "1 of 3".

## Beside the trackpad

Two taps or three on the case beside the trackpad. The note "What the motion sensor says" has the measurements behind every number here.

### Palm rest

*Also said:* the empty space next to the trackpad, the metal beside the trackpad

The flat part of the case left and right of the trackpad. Nothing there senses touch, so a tap on it is felt as a jolt of the whole Mac.

*Where:* Settings, Gestures, Palm rests.

### Motion sensor

*Also said:* accelerometer, gyroscope, IMU

The chip inside the Mac that measures how the case is pushed (accelerometer, in g) and how it turns (gyroscope, in degrees a second), 800 times a second each. Reading it needs no permission and no password on this Mac.

*Where:* Terminal: Knurl --motion 5 (dev build) prints what it says; add --passive to listen without switching it on.

### Knock

One jolt of the case that stands out from what the case was already doing. A tap, a key press and a cup put down are all knocks.

*Where:* Debug console, Log, category motion: every knock with its strength.

### Jolt

*Also said:* strength

How far the acceleration moved in 4 samples, 5 milliseconds, in g. A knock begins when the jolt passes 0.01 g divided by the Sensitivity setting, never below 0.006 g. The bar is the same for everyone until the slider moves it or it is fitted to somebody's taps.

*Where:* Settings, Palm rests, Sensitivity.

### Ringing

The bouncing of the case on its feet after a knock: 40 to 50 times a second, gone in about a tenth of a second. A new knock has to be 2 times what the case was still doing 10 milliseconds earlier, so the ringing is not heard as more knocks and a second tap on top of it is.

### Double tap, triple tap

*Also said:* palm tap, back tap for the Mac, metal tap, knock

Two or three knocks in a row, each 0.1 to 0.5 s after the one before, with 0.3 s of quiet before the first, while the Mac lies still and no key, button or trackpad touch explains them. What tells the two gestures apart is the count, which is a matter of when and so is what the sensor reads best. Where on the case the taps land is not used.

*Where:* Settings, Gestures, Palm rests.

### The wait for a third

After two knocks Knurl waits for a third: 1.6 times the gap between the first two, never longer than 0.5 s. That delay is the price of having a triple tap. With nothing set for a triple tap and unlocking off there is no wait, and a double tap answers 0.15 s after its second knock.

### Out of step

A third knock that follows the second in less than the first gap divided by 2.5. People tap evenly, so slow, slow, quick is not a triple tap. Ignored.

### Stray

A knock with less than 33.3333 % of the strength of the strongest knock in its tap: a hand shifting, a bump through the desk. Neither counted nor held against the tap.

### Too soft

A knock that was felt but stayed under the bar the Sensitivity setting puts up. It does not count; Settings shows it as a grey bar under the line.

*Where:* Settings, Palm rests, Try it.

### Fit to your taps

*Also said:* calibration, sensitivity calibration, fit to my taps

Sensitivity set from taps made the way you normally tap. Once 6 knocks are in (three double taps), the bar is put at 40 % of the softest of the latest 12, so an ordinary tap clears it with room to spare, and Sensitivity becomes the nearest notch of the slider that gives that bar. A knock under a third of the middle one is left out as a stray. Taps that were too soft to count are fitted to as well, which is the point; knocks ignored for another reason are not. Every further tap refines it.

*Where:* The tour's page for taps. Settings, Palm rests: Fit to My Taps. Undo puts Sensitivity back.

### Trying taps

*Also said:* rehearsal

While the tour's page for taps is the window being worked in, a tap is heard and shown and runs nothing, so trying one mutes no sound and locks no screen. Behind another window, and at the lock screen, a tap does what it is set to do.

*Where:* Debug console, Log, category motion: "shown in the tour and not acted on". Terminal: Knurl --selftest --tour opens that page and checks it.

### Try it

*Also said:* the bars

A bar for each knock as it lands, its height how hard the knock was, against a line that marks the least that counts. Under it, what the tap came to: a double tap, a triple tap, or why it was ignored. Knocks that a key press or a trackpad touch explains are not shown.

*Where:* Settings, Gestures, Palm rests.

### Signature

Six numbers for a knock: the direction the case was first pushed sideways and the direction it turned. A part is left as zeros when it was too weak to read (under 0.003 g sideways, under 0.35 degrees a second). No longer used to tell left from right: only to refuse knocks that tipped the case opposite ways, which one finger on one spot does not do.

### Through the desk

Knocks that jolted the case and did not tip it. A tap on the case tips it; a cup put down beside the Mac lifts all of it at once. Ignored.

### One gesture, one action

*Also said:* double firing, the conflict

A corner tap also jolts the case, and a corner and a tap on the case can be set to the same thing. Two guards keep one gesture from running it twice: a finger landing on or leaving the trackpad cancels a tap on the case heard at the same moment, and the same action from another place within half a second is refused.

*Where:* Debug console, Log, category action: "skipped, the same gesture just ran it".

### Unlock with a triple tap

*Also said:* knock to unlock

At the lock screen, three taps make Knurl type your login password, which it keeps in your keychain. Off unless you switch it on and give the password. Three taps are not a secret: with this on, anyone who can touch the Mac can unlock it. Knurl types only while the lock screen is up, sends the keys to the lock screen's own process first, and after a try that left the Mac locked does not type again until you have unlocked it yourself.

*Where:* Settings, Gestures, Palm rests.

### At the lock screen

With the Mac locked, a corner or a tap on the case runs only what the keyboard's own media keys do there: mute, play or pause, next and previous track. Apps, shortcuts and keys wait until it is unlocked.

### Stillness

A Mac that is being carried or shifted is not listened to: its acceleration, smoothed over a tenth of a second, may not stray more than 0.02 g from its one-second average.

### Pairing

*Also said:* stamp

Matching each accelerometer sample with the gyroscope sample taken at the same moment. The two arrive in separate batches of 8; both carry a stamp that changes every 16 samples at the same instant, and that lines them up exactly.

### Open App

*Also said:* quick launcher, summon

An action for a corner or a tap on the case that brings one app of your choice to the front, and hides it again when it is already in front. What comes forward after hiding is macOS's choice, as after Command-H.

*Where:* Settings, Gestures: choose Open App for a corner, then pick the app.

### Accent

The system's own Orange, which Knurl asks for when it starts, for itself alone. Every switch, slider and zone picks it up. The Mac's accent in System Settings is not touched, and nothing is saved.

*Where:* Theme.swift, adoptAccent.

### One Knurl at a time

The app and its developer build are two apps to macOS. Opened together, each would act on every gesture, so a mute would be done and undone at once. A copy that is opened asks any other that is running to quit.

*Where:* Debug console, Log, category app.

### Stale Accessibility entry

*Also said:* it still says Grant access

macOS gives Accessibility access to one exact copy of an app. After the app is rebuilt or updated the list in System Settings can still show it switched on while the new copy has none. Grant access clears that entry and asks again.

*Where:* Settings, General, Accessibility access.

## Feedback

What you see and feel while it works.

### Level meter

*Also said:* HUD, overlay, the bar, the pill

The capsule that appears at the screen edge matching the trackpad edge and shows the level while you slide.

*Where:* Settings, General: the level indicator switch. Debug console, Controls: HUD.

### Stranded overlay

*Also said:* the overlay did not come, no overlay over full screen

When a full-screen space closes while the overlay's window is hidden, macOS leaves that window on one space only. It still joins spaces made later and never again the ones that were already there, so the level meter and the toasts stopped showing over apps kept in full screen and went on showing on the desktop. Knurl asks macOS, each time the overlay is shown, whether its window is on the space in front, and makes a new one on the spot if it is not. A moment later it asks once more whether the overlay can be seen.

*Where:* Debug console, Log, category app: "overlay window was not on the space in front, made again". The dev build keeps the same lines in ~/Library/Logs/Knurl/overlay-journal.txt. Terminal: Knurl --selftest --overlay does it for real with two windows of its own.

### Toast

The small label that appears in the matching screen corner when a corner action runs.

*Where:* Debug console, Controls: HUD.

### Trackpad diagram

*Also said:* the drawing, the pad picture

The drawing of the trackpad in Settings and the tour. An edge is drawn as a lane and a corner as a key. Each is its own piece with a gap around it, and a lane runs between the keys at its two ends, so no two overlap.

*Where:* Settings, left side. The tour. Debug console, Live.

### Liquid Glass

*Also said:* glass, the frosted look

Apple's translucent material in macOS 26. Knurl uses the system's own for the level meter, the toast, the Settings toolbar and the tour's buttons. On macOS 14 and 15 a blur stands in.

*Where:* Seen on the level meter. Terminal: Knurl --show meter (dev build).

### Detent

*Also said:* tick, notch, click feel

A light haptic tick each time the level crosses a 10 % step, with 1 % of slack so a finger resting on a step does not chatter.

*Where:* Settings, Feel: Haptic feedback. Debug console, Controls: Haptics.

### Limit bump

*Also said:* end stop, hitting the wall

A firmer haptic tick when the level reaches 0 or 100 %, once for each arrival however long you keep pushing.

*Where:* Debug console, Controls: Haptics.

### Rubber band

*Also said:* stretch, overshoot

The meter stretching slightly when you keep sliding past 0 or 100 %.

*Where:* Seen on the level meter at either end.

### Pointer hold

*Also said:* freeze the cursor, pin the pointer

Keeping the pointer still while you slide, because macOS would otherwise move it with your finger. It is let go at once when the edge's control is unavailable.

*Where:* Settings, Feel: the pointer hold switch.

### Actuation ID

The number that selects which of the trackpad's built-in haptic patterns plays; the right numbers have to be found by feel.

*Where:* Debug console, Controls: Haptics.

## When it goes wrong

Words for describing a problem. Say which one you saw, then copy the diagnostic report.

### False trigger

*Also said:* misfire, it went off by itself, accidental

Something happened that you did not ask for, such as the volume changing while you were only moving the pointer.

*Where:* Debug console, Log: the "slide began" or corner line just before it.

### Missed gesture

*Also said:* it did not work, no response, ignored

You did the gesture and nothing happened.

*Where:* Debug console, Log: the line after the touch says why it was ignored.

### Late start

*Also said:* laggy start, slow to kick in

The slide activates, but only after more movement than feels right.

*Where:* Settings, Feel: lower the activation distance.

### Jump

*Also said:* it snapped, sudden change

The level leaps instead of moving smoothly, most likely at the start of an absolute slide.

*Where:* Settings, Feel: Slide mode.

### Twitchy or sluggish

*Also said:* too fast, too slow

The level moves too far, or not far enough, for the distance you slid.

*Where:* Settings, Feel: Sensitivity.

### Pointer creep

*Also said:* cursor moved, cursor drift

The pointer moves during a slide even though pointer hold is on.

*Where:* Settings, Feel: the pointer hold switch. Not yet tested with a real finger.

### Click-through

*Also said:* it clicked what was under the cursor

A corner tap or click also clicked whatever was under the pointer.

*Where:* Debug console, Status: Accessibility must be granted and the click tap installed.

### Dead click

*Also said:* my click did nothing

An ordinary click was swallowed because the app took it for a corner click.

*Where:* Debug console, Log: "click swallowed".

### Double fire

One gesture ran its action twice.

*Where:* Debug console, Log: two trigger lines close together.

### Palm

*Also said:* resting hand, heel of the hand, thumb

A contact too large to be a fingertip; anything longer than the palm cut-off (22 mm by default) is ignored.

*Where:* Debug console, Live: watch the major axis column while resting your palm.

### Typing guard

Slides and corner taps are refused for a moment after a key press, so brushing the pad while typing does nothing.

*Where:* Debug console, Log: "keys were pressed a moment ago".

### Drag guard

*Also said:* click and drag

A slide is refused while a mouse button is held, so dragging a window or a selection along the edge of the pad stays a drag.

*Where:* Debug console, Log: "a mouse button is held".

### Stale touch

*Also said:* finger was already down

A finger that was already on the pad when a setting moved the zones or the trackpads restarted. It did not land in any zone, so it counts for nothing until it lifts.

*Where:* Debug console, Log: "the finger was already on the pad".

### Company

*Also said:* second finger, two fingers

Another finger on the pad; a slide or tap only counts if its finger was alone the whole time.

*Where:* Debug console, Log: "other fingers on the pad".

### Stuck meter

The level meter stays on screen after you lift your finger.

*Where:* Debug console, Log: check for a "slide ended" line.

### Unavailable

The thing an edge controls cannot be read right now, for example an audio output with no volume control.

*Where:* The meter shows a crossed-out state. Debug console, Controls shows "unavailable".

## Under the hood

Developer words for the moving parts, in the order a touch passes through them.

### Contact frame

*Also said:* touch frame, frame

One report from the trackpad listing every finger it currently sees, sent many times a second.

*Where:* Debug console, Live: frame count.

### Malformed frame

A contact frame whose numbers make no sense. It is dropped whole and counted; a count that keeps rising means macOS changed the frame layout.

*Where:* Debug console, Live: Malformed.

### Touch state

The trackpad's own stage for each finger: hovering, touching down, touching, lifting, leaving.

*Where:* Debug console, Live: state column. Only 3 and 4 count as contact.

### Major axis

The long side of a finger's contact patch in millimetres, which is how palms are told from fingertips.

*Where:* Debug console, Live.

### Touch bridge

The part that listens to the trackpad through Apple's private MultitouchSupport framework.

*Where:* MultitouchBridge.swift. Debug console, Status: Restart touch bridge.

### Gesture engine

*Also said:* recognizer

The pure logic that turns contact frames into slide and corner events; it has no side effects, so tests can replay touches through it.

*Where:* KnurlCore/GestureEngine.swift and its tests.

### Candidate

A touch that started in an edge zone and may still become a slide.

*Where:* Debug console, Live: Recognizer reads "candidate".

### Flicker

A contact that vanishes for a frame or comes back under a new number. A touch that lands in a corner within 0.04 s of one leaving it is taken for the same touch, and neither half counts as a tap.

*Where:* Debug console, Log: "the contact only flickered". Fixed in the engine: EngineConfig.minTapGap.

### Event

What the engine reports: slide began, slide changed, slide ended, corner triggered.

*Where:* Debug console, Log.

### Router

The part that turns engine events into effects: system levels, corner actions, haptics and the meter.

*Where:* GestureRouter.swift.

### Click tap

*Also said:* event tap

A system hook that sees mouse clicks before apps do, used to swallow corner clicks; it needs Accessibility access.

*Where:* Debug console, Status.

### Echo click

The click macOS creates from a tap when tap to click is on. One is swallowed after each corner tap so it does not click through; with tap to click off, none is expected.

*Where:* Debug console, Log: "echo of the corner tap".

### Touch recording

*Also said:* trace, replay

The last few seconds of raw contact frames, saved so a misfire can be played back through the engine exactly as it happened.

*Where:* Debug console, Status: Copy diagnostic report includes it. Terminal: Knurl --replay <file>.

### Listen mode

*Also said:* dry run

Watching the real trackpad and printing what the recognizer would do, without doing any of it. Safe to leave running during ordinary work to count false triggers.

*Where:* Terminal: Knurl --listen 60 (dev build).

### Simulator script

A canned gesture played through the engine as if a finger did it.

*Where:* Debug console, Simulate.

### Self-test

An automated run that plays scripts, checks that the real volume, brightness and backlight moved, and puts them back.

*Where:* Terminal: Knurl --selftest (dev build).

### Snapshot

A picture of a window or the meter rendered off screen to a PNG, for reviewing the look without a screenshot. Liquid Glass is only drawn in a real window, so a snapshot shows the older blur in its place.

*Where:* Terminal: Knurl --snapshot <folder> (dev build).

### DDC/CI

*Also said:* monitor control, external display brightness

The control channel in a display cable. A monitor that is not Apple's is asked and told its brightness over it; Apple's displays use Apple's own private call instead. Written from the protocol and not yet run against a real monitor.

*Where:* DDCMessage.swift for the bytes, SystemLevels.swift for the sending. Brightness goes to the display the pointer is on.

### Dev build

The build that includes this console, the glossary, the simulator and the self-test; the release build has none of them.

*Where:* Scripts/build-app.sh --dev.

## Words from the field

What people who build input devices call these things, most build-changing first. Each has a real system that uses the word this way, and something you could ask for with it.

### Palm rejection

*Also said:* palm detection, exclusion zone

Telling a resting palm or thumb from a deliberate fingertip, so that it triggers nothing.

*Seen in:* [libinput: Palm detection (exclusion zones on the left, right and top edges, and disable-while-typing)](https://wayland.freedesktop.org/libinput/doc/latest/palm-detection.html)

*Ask for:* "Palm rejection is too loose on the left edge: resting my hand changes the brightness."

### Recognizer states

*Also said:* began, failed, state machine

A gesture recognizer follows each touch through states: possible, began, changed, ended, or failed.

*Seen in:* [Apple: UIGestureRecognizer.State](https://developer.apple.com/documentation/uikit/uigesturerecognizer/state-swift.enum)

*Ask for:* "The edge slide should fail as soon as a second finger lands", or "it began too early".

### Touch slop

*Also said:* threshold, wander, hysteresis

The distance a touch may wander before it counts as a deliberate move.

*Seen in:* [Android: ViewConfiguration.getScaledTouchSlop()](https://developer.android.com/reference/android/view/ViewConfiguration)

*Ask for:* "Give corner taps more slop", or "lower the slop before a slide starts".

### Absolute and relative mapping

Absolute means the position on the device is the value; relative means movement changes the value from wherever it was.

*Seen in:* [Wikipedia: Pointing device, classification (absolute vs. relative movement)](https://en.wikipedia.org/wiki/Pointing_device)

*Ask for:* "Make volume absolute but keep brightness relative."

### Takeover

*Also said:* pick-up, soft takeover, parameter jump

What an absolute control does when its position disagrees with the value it controls: jump to it, wait until you pass it, or scale toward it.

*Seen in:* [Ableton Live manual: Takeover Mode (None, Pick-Up, Value Scaling)](https://www.ableton.com/en/manual/midi-and-key-remote-control/)

*Ask for:* "In absolute mode use pick-up: do nothing until my finger passes the current level."

### Gain and acceleration

*Also said:* control-display gain, transfer function

Gain is how far the output moves for a given finger movement; acceleration makes the gain grow with speed.

*Seen in:* [libinput: Pointer acceleration (adaptive, flat and custom profiles)](https://wayland.freedesktop.org/libinput/doc/latest/pointer-acceleration.html)

*Ask for:* "Add acceleration: a slow slide for fine control, a quick flick to cover the whole range."

### Tap versus click

*Also said:* tap to click

A tap is a light touch that lands and lifts; a click is a physical press; a trackpad can be set to turn taps into clicks.

*Seen in:* [libinput: Tap-to-click behaviour](https://wayland.freedesktop.org/libinput/doc/latest/tapping.html)

*Ask for:* "Corner taps work but corner clicks do not", or the other way round.

### Event tap

A hook that lets a program watch and change the stream of mouse and keyboard events before apps receive them.

*Seen in:* [Apple: Quartz Event Services](https://developer.apple.com/documentation/coregraphics/quartz-event-services)

*Ask for:* "The event tap is not swallowing the corner click."

### Software button areas

*Also said:* soft buttons, clickpad zones

Regions of a one-piece trackpad where a click means something different, such as a bottom corner for right click.

*Seen in:* [libinput: Clickpad software button behavior](https://wayland.freedesktop.org/libinput/doc/latest/clickpad-softbuttons.html)

*Ask for:* "Treat the top corners as software button areas with their own actions."

### Edge scrolling

A long-standing touchpad feature where sliding one finger along an edge scrolls; the closest ancestor of this app's edge slides.

*Seen in:* [libinput: Scrolling (edge scrolling along the right and bottom edges)](https://wayland.freedesktop.org/libinput/doc/latest/scrolling.html)

*Ask for:* "Behave like edge scrolling: only a touch that starts inside the edge zone counts."

### Detent (the mechanical idea)

A point where a control resists or snaps into place, giving steps you can feel without looking.

*Seen in:* [Wikipedia: Detent](https://en.wikipedia.org/wiki/Detent)

*Ask for:* "Put a detent every 5 % instead of every 10 %", or "the detent tick is too strong".

### Notarization

*Also said:* Developer ID, Gatekeeper

Apple's automated scan of software distributed outside the Mac App Store; without it macOS warns people before the first launch.

*Seen in:* [Apple: Notarizing macOS software before distribution](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

*Ask for:* "Sign with a Developer ID and notarize the disk image." This needs a paid Apple Developer account.

## Words from the field: taps on the case, launching, the system look

For the palm rests, the app corner, the accent and Liquid Glass. Most build-changing first. Every link was opened and checked on 19 December 2026. Teaching, and telling left from right, were dropped later; their words stay here for the record.

### Back Tap

*Also said:* Quick Tap

Apple's name for a double or triple tap on the back of an iPhone that runs an action; Google's Pixel calls two taps on the back Quick Tap.

*Seen in:* [Apple Support: Use Back Tap on your iPhone](https://support.apple.com/en-us/111772)

*Ask for:* "A Back Tap for the Mac: a double tap on the case runs an action." Google's version: https://support.google.com/pixelphone/answer/7443425?hl=en

### Tap detection: threshold, duration, latency, window

The four settings accelerometer chips use for taps: how hard, how short, how long to wait before a second tap may start, and how long it may take to come.

*Seen in:* [Linux kernel: ADXL345 driver (tap threshold, duration, latent, window)](https://docs.kernel.org/iio/adxl345.html)

*Ask for:* "Shorten the window for the second tap", "raise the tap threshold".

### Whack gesture

*Also said:* framing gesture

A firm strike on a device read from its motion sensor. A pair of whacks of similar strength inside a time window marks the input as deliberate.

*Seen in:* [Hudson, Harrison, Harrison, LaMarca: Whack Gestures (TEI 2010)](https://www.chrisharrison.net/index.php/Research/WhackGestures)

*Ask for:* "Require the two knocks to be of similar strength": the paper's way of cutting false triggers a thousandfold.

### Retrigger cancel

*Also said:* mask time, crosstalk cancel

Electronic drum pads use these to stop one hit counting twice while the pad still rings, and to stop a hit on one pad triggering its neighbour.

*Seen in:* [Roland TD-25 parameter guide (Scan Time, Retrig Cancel, Mask Time, XTalk Cancel)](https://static.roland.com/assets/media/pdf/TD-25_param_e01_W.pdf)

*Ask for:* "More retrigger cancel" if one tap is ever heard as two; "crosstalk from the keyboard" if typing triggers it.

### STA/LTA trigger

Seismology's detector: the short-time average of a signal over its long-time average. It fires when the present stands out from the usual, whatever the usual is.

*Seen in:* [ObsPy tutorial: Trigger/Picker (classic STA/LTA)](https://docs.obspy.org/tutorial/code_snippets/trigger_tutorial.html)

*Ask for:* "Raise the ratio over the background", in place of a fixed threshold.

### Sudden Motion Sensor

*Also said:* SmackBook

The accelerometer older Mac notebooks carried to park the hard disk when dropped. In 2006 people used it to switch desktops by slapping the side of the Mac.

*Seen in:* [Apple Support: Mac notebooks, about the Sudden Motion Sensor](https://support.apple.com/en-us/HT201666)

*Ask for:* Prior art. SmackBook: https://tidbits.com/2006/05/29/sudden-motion-sensor-hacks/

### Enrolment

*Also said:* template, teaching

Recording a person's own examples first and judging later input against them, as fingerprint readers do.

*Ask for:* "Enrol more taps", "show how well the enrolled taps separate".

### Keystroke vibration side channel

Typing shakes a surface differently for each key, and a motion sensor nearby can recover words from it.

*Seen in:* [Georgia Tech: (sp)iPhone, decoding vibrations from nearby keyboards (CCS 2011)](https://www.eurekalert.org/news-releases/793358)

*Ask for:* "Keep no motion samples", "sensor off unless listening".

### Accent colour

The one colour a Mac uses for selections and controls, chosen by its owner in System Settings. An app's own accent only shows while that setting is Multicolour.

*Seen in:* [Apple Human Interface Guidelines: Color](https://developer.apple.com/design/human-interface-guidelines/color)

*Ask for:* "Follow the system accent", or "give the app its own accent for people on Multicolour".

### Liquid Glass, the functional layer

Apple's glass material is for controls and navigation that float above content: toolbars, sidebars, buttons, sheets. Apple's guidance says not to use it in the content layer.

*Seen in:* [Apple Human Interface Guidelines: Materials](https://developer.apple.com/design/human-interface-guidelines/materials)

*Ask for:* "Glass on the control layer, system group boxes for content", which is what the app now does.

### Summon

*Also said:* launch or toggle, quick launcher

One trigger that opens an app, brings it forward if it is already open, and hides it if it is already in front.

*Seen in:* [Apple: NSWorkspace openApplication(at:configuration:completionHandler:)](https://developer.apple.com/documentation/appkit/nsworkspace/openapplication(at:configuration:completionhandler:))

*Ask for:* "Summon Notes from the top-left corner"; "open only, never hide" if the toggle is unwanted.

## Words from the field: counting taps, unlocking, permissions that stick

For double and triple taps, unlocking with a tap, and Accessibility after a rebuild. No links here: none of these words leans on a page that was opened and checked for it.

### Multi-tap disambiguation

*Also said:* tap count, double or triple

Telling one gesture from another by how many taps it has. The same problem as double click against triple click.

*Ask for:* "Add a quadruple tap", or "make a single tap count" (it cannot: one knock is what a key press looks like).

### Inter-tap timeout

*Also said:* the wait, double-tap delay

How long a system waits after a tap before deciding no more are coming. Whatever uses a higher count makes every lower count answer later.

*Ask for:* "Shorten the inter-tap timeout", or "make it follow my tempo more closely" (it already scales with the gap between your first two taps).

### Debounce across sources

*Also said:* one gesture, one action, double firing

Refusing a second trigger of the same thing that arrives too soon after the first, when two sensors can both report one physical event.

*Ask for:* "Widen the debounce window", or "debounce different actions too".

### Convenience unlock

*Also said:* not authentication

Unlocking that saves typing and proves nothing about who is there. Authentication needs something you know, have or are; three taps are none of those.

*Ask for:* "Make it a real factor": a rhythm only you know (weak, it can be watched), or a device that has to be near (a different feature).

### Synthetic input

*Also said:* posting events, typing for me

Key presses made by a program. macOS delivers them to whatever has the keyboard unless they are addressed to one process, and needs Accessibility access for either.

*Ask for:* "Post to the lock screen's process only", which is what Knurl tries first.

### Lockout

*Also said:* rate limiting, one try

Refusing further attempts after a failed one. Here: after a try that left the Mac locked, nothing is typed again until the owner has unlocked it.

*Ask for:* "Allow two tries", or "lock it out for an hour".

### TCC

*Also said:* Privacy & Security, the Accessibility list

The part of macOS that remembers which app was allowed what. It remembers an app by its code signature, not by its name.

*Ask for:* "Reset the TCC entry for Accessibility", which is what Grant access now does before it asks.

### Ad-hoc signature

*Also said:* unsigned build, signing identity

A code signature with no certificate behind it, so it names one exact build. Every rebuild is a different app to macOS, and loses what was granted to the last. A certificate, even one you made yourself, gives all builds one identity.

*Ask for:* "Sign with my own certificate": make one named Knurl Signing and the build script picks it up.

## First things to check by hand

Everything below has been built and passes its automated tests. Real touches were watched once, passively, on 19 December 2026: frames arrive 125 times a second and none was malformed, x runs left to right, y runs from the front (0) to the back (1), and a fingertip reads a major axis of 8 to 11 mm. Ordinary pointing in the middle of the pad triggered nothing. On a Mac that has not run Knurl before, check these by hand, in this order, and note which ones fail.

- Palm size. A resting palm should read a major axis well over 22 mm. Debug console, Live.
- Hand fitting. On the tour's second page, slide an edge three times the way you would for volume. No level may move while the page is up. Check that the edge width it picks still catches your slides and that Undo puts the old values back. Its rules (the margin, twice the fingertip) are reasoning, not measurement.
- Run Shortcut, with a shortcut that does nothing you would mind. A shortcut that fails should show a second toast saying it did not run.
- Mute Microphone, while nothing else is using the microphone. It has only ever been written back as it was.
- An external monitor, if there is one: slide the brightness edge with the pointer on it. This path has never met a real monitor.
- Edge slides. Right edge moves the volume, left the display brightness, top the keyboard backlight, and the level meter appears at the matching screen edge.
- Pointer hold. The pointer stays put while you slide.
- Haptics. You can feel the begin, detent and limit ticks. Try other actuation IDs under Controls and note the numbers you prefer.
- Corner taps, with tap to click switched on and switched off. Then corner clicks. A fast double tap must still count: if it does not, the two taps are being taken for one flickering contact.
- Two-finger scrolling that starts with one finger on an edge, and dragging a window with a finger running along an edge. Neither should start a slide.
- No click-through once Accessibility access is granted.
- Play/pause, next and previous track, Mission Control. Lock screen last.
- Palm rests. Switch them on (Settings, Gestures, Palm rests) and tap the case beside the trackpad with a fingertip, the way you tap a key and not the way you knock on a door: twice, then three times. Watch Try it: a bar for every knock, and under it what the tap came to or why it was ignored. Then: does a double tap ever run the triple tap's action or the other way round, and does typing, clicking or putting a cup down ever set one off? The developer build keeps a line for each in ~/Library/Logs/Knurl/palm-taps-journal.txt.
- A corner and a tap on the case set to the same action, mute for one. Tap the corner: the sound must change once, not twice.
- Unlock with a triple tap, last, and only if you want it. Switch it on, type your password, lock with Control-Command-Q, wait a second, tap three times. If the Mac stays locked, unlock it by hand: Knurl will not type again until you have, and Settings says the try failed. No automated check can run this one.
- Grant access. After a rebuild, General says access is missing while System Settings shows Knurl switched on. One click on Grant access should clear the old entry, open the list and ask again.
- Open App. Give a corner an app; double-tap opens it, and again hides it.
- Normal use for an hour with the Log open: any false trigger at all.

## How to report a problem

- Say what you did, using the words above: "slid up the right edge", "double tapped the top-left corner".
- Say what you expected and what happened. The section "When it goes wrong" has a word for most cases: false trigger, missed gesture, late start, jump, click-through.
- Straight after it happens, open Debug console, Status, press **Copy diagnostic report** and paste it into the report. It holds the recent log, with the engine's reason for every decision, and the touch recording that lets the exact moment be replayed.
- For how something feels (too twitchy, tick too strong), say which setting or haptic number you ended up preferring.

## What the motion sensor says

Every number in the palm-rest code was measured on one MacBook Air (13-inch, M4), the development machine, lying on a desk, on 19 December 2026, with `Knurl --motion`. It runs no faster than these facts allow.

- **Reading it.** Two HID devices on Apple's vendor page, usage 3 (accelerometer) and 9 (gyroscope). Each sends a 22-byte report 800 times a second once its driver is given a report interval of 1250 microseconds, in batches of 8 every 10 milliseconds. Opening them asked for no permission and no password. The system registry reads an interval of 0 even while reports flow, so whether the sensor is on is found by listening without switching it on (`--passive`); the self-test does that after stopping.
- **Pairing.** Bytes 18 to 21 of a report change every 16 samples as a rule, in both sensors at the same sample and to the same value. That lines the two streams up exactly; without it they are right to within a batch.
- **At rest.** The acceleration moves 0.00065 g in 5 milliseconds as a rule and under 0.002 g ninety-nine times in a hundred. Sideways alone it reaches 0.002 g. The gyroscope, averaged over 10 milliseconds, stayed within 0.29 degrees a second of its resting reading.
- **What it can hear.** The accelerometer passes little above 50 swings a second: from 80 up, its resting signal has thousands of times less power than below 40, and from 160 up a hundred thousand times less. A knock therefore shows as a swing over several samples, never as a one-sample spike. The gyroscope reaches to 400, losing about three quarters of its power on the way.
- **A real knock.** Up and down by 0.018 to 0.046 g, ringing 40 to 50 times a second and gone in 60 to 100 milliseconds. Its jolt over 5 milliseconds was 0.024 to 0.058 g. Sideways it reached only 0.003 to 0.004 g, and it turned the case 0.3 to 0.6 degrees a second for a few samples: both close to what the sensor's noise does, which is why left and right are hard to tell apart for a soft tap.
- **The trackpad's own click is not felt.** Twelve haptic ticks, four kinds, moved the reading 0.0002 to 0.0005 g: nothing. So Knurl's own ticks cannot set it off, and there is no built-in test knock.
- **Cost.** About 5 % of one processor core while the sensor is on. It is on only while palm taps are switched on, and off while the screen sleeps.
- **Taps as first taught.** Usual strength 0.027 g. The push of a left tap and of a right tap pointed 28 degrees apart, the turn 67 degrees apart. The first rule for telling sides apart asked for a fixed difference that pushes 28 degrees apart can never reach, and let the noisy turn count as much as the clean push: 10 of 12 knocks told apart, so both sides became one gesture. The rule was then rewritten to count everything in scatters.
- **Why the first version was finicky.** The lesson also set how hard a tap had to be: 35 % of the strength taught. It asked for a knock as on a door, and the knocks taught were 0.324 g, which put the bar at 0.113 g, and at 0.057 g with Sensitivity at its top. Ordinary taps there were 0.027 g. So most taps were never heard at all, and the ones that were had their side decided by which way the case turned, a reading that a soft tap buries in the sensor's noise. Both were this project's mistakes, not the sensor's.
- **Ordinary use, nobody tapping.** Three minutes of pointing, scrolling and typing, listened to without acting: 69 knocks of 0.010 to 0.089 g, and three pairs that the rules of the time would have called a double tap. A tap is therefore not told from use by how hard it is. What tells it is that no key, button or trackpad contact came with it, and how many there were.
- **Left and right, dropped.** Sides were then replaced by counts. Two taps or three is a matter of when the knocks came, which the sensor reads to a millisecond; which side they came from is a matter of a turn of half a degree a second.
- **Not measured.** Music from the Mac's own speakers (one check: the loudspeakers barely reach the accelerometer), a Mac on a lap or a bed, other Mac models (some are reported to need administrator rights), how often a real double or triple tap is missed or miscounted, and whether the sensor reports at the lock screen. The developer build's tap journal is where the first of those numbers will come from.

