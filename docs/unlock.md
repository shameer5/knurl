# Unlocking with a tap

At the lock screen, three taps on the case make Knurl type your login password. It is off unless you switch it on in Settings, Gestures, Palm rests, and type your login password there.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="images/unlock-warning-dark.png">
    <img src="images/unlock-warning-light.png" width="440" alt="The warning shown before unlocking is switched on: three taps are not a secret">
  </picture>
</p>

## What it costs

Three taps are not a secret. With this on, anyone who can touch the Mac while it is awake can unlock it. Use it only where you would leave the Mac unlocked anyway.

Knurl also listens for two minutes after the display has gone dark at the lock screen. In that time three knocks that pass for taps open the Mac with nobody at it. How often that happens by accident has not been counted.

## How it works

Knurl keeps the password in your login keychain, in an item that only this copy of Knurl reads without the keychain asking you. At the lock screen a triple tap makes it type the password and Return.

When you type the password into Settings, Knurl asks this Mac whether it is right, and keeps none that the Mac refuses. A slip shows there, not at the lock screen. Knurl opens only this Mac's own list of users for that. What macOS then does for an account that a company's server looks after has not been tried. A wrong password counts as one failed attempt, as it would at the lock screen. An account that this Mac has no record of cannot be checked, and its password is kept as typed.

The field shows dots. The small glyph beside it, a tiny field with three dots, shows the letters and hides them again; its dots are orange while the letters show. If the Mac refuses the password, the sheet says "Wrong password. Type the one you unlock this Mac with." and stays open. VoiceOver is told the same, and before it that the password is being checked. Nobody has listened to that with VoiceOver yet.

The display goes dark about five seconds after the Mac is locked. Knurl goes on listening for two minutes after that, for three taps and for nothing else. When it hears them it wakes the display and types once the display is lit, unless something stops the try before that: one of the guards below, Accessibility switched off for this copy, or a password it cannot read. When the try is over, Knurl stops holding the display awake. Three taps that come later than the two minutes do nothing.

Those two minutes cost little. Listening takes about 5 % of one efficiency core, which the processor's own count of energy puts at 6 thousandths of a watt on a MacBook Air (13-inch, M4): over two minutes, less than a thousandth of a percent of its battery. That is Knurl's own work on the processor. What the sensor itself draws while it reports is not in that number, and was not measured. The limit is there for a Mac that something keeps awake, which would otherwise be listened to for hours with nobody near it. A Mac that says it is going to sleep stops listening at once, and the two minutes run on while it sleeps.

## What keeps the password out of the wrong place

- Knurl types only while macOS says the Mac is locked and your own session has the screen, and checks again before every key.
- The keys go straight to the lock screen's own process, where no other app can receive them. Knurl tells that process by where macOS keeps it, not by its name alone, which any app could give itself. Only if that leaves the Mac locked for three seconds are they sent the way a keyboard sends them, never the other way round, and then only while the lock screen is in front.
- The Return that hands the password in follows a moment after it, once all of that has been asked again.
- Once Knurl has typed the password and the Mac is still locked, nothing more is typed until the Mac has been unlocked, so a wrong password is not typed over and over. Quitting Knurl does not lift that. One try may type the password twice, once each way, so a wrong password costs two failed attempts.
- A try does not outlive a sleep of the Mac. If the Mac sleeps for more than half a second between the taps and the typing, nothing is typed when it wakes, and a password that was already typed is not followed by its Return.
- The keychain is never allowed to put up a question at the lock screen, where nobody could see it.
- Switching the feature off, switching the taps off, or resetting Knurl's settings removes the password from the keychain. Turning Knurl off from its menu bar icon keeps it. Deleting the app does not remove it: switch the feature off first, or delete "Knurl (unlock with a triple tap)" in Keychain Access.
- A password that another copy of Knurl saved is removed as well. To the keychain every update and every rebuild is another copy, and it refuses that copy the password. Knurl looks for one when it opens with unlocking on, and when three taps at the lock screen find a password it cannot read. It removes the password, switches unlocking off, and says so under the switch until unlocking is on again.
- Only a refusal by an unlocked keychain has a password removed. By Apple's published source a locked keychain refuses every password in the same way, this copy's own among them. So Knurl asks the keychain whether it is unlocked, before and after it asks for the password, and removes nothing from one that is locked or does not say.
- Settings goes by the same question. The line under the switch asks for Accessibility first, if that is missing. Then, if the keychain is locked or does not say, it tells you to unlock it in Keychain Access and to leave the switch on. On macOS 26 that app is in `/System/Library/CoreServices/Applications`. It tells you to enter the password again if none is saved, if the keychain is unlocked and still does not give this copy the one that is, or, in case the password has changed, after a try that did not unlock the Mac. Three taps that find the keychain locked, or Accessibility missing, type nothing and do not count as such a try: once the keychain is unlocked or the access is granted, Settings does not mention them.

## What it does not do

- It does not listen to a dark screen for longer than two minutes. After that the motion sensor is off, as it is whenever the screen sleeps without the Mac being locked: touch a key first and wait a second. Once it has typed the password and the Mac is still locked, it does not listen to a dark screen at all until you have unlocked the Mac by hand, since three taps would type nothing. A copy of Knurl that is opened while the screen is dark cannot tell how long it has been dark, and listens for nothing until the screen has been lit.
- It does not wake a sleeping Mac. A Mac that is asleep hears nothing: wake it first.
- It does nothing while another user has the screen.
- It does not work at the login window after a restart, where Knurl is not running yet.
- If your macOS does not take keys sent straight to the lock screen, unlocking takes about four seconds, because the keyboard's way is only ever second.
- An updated or rebuilt copy of Knurl cannot read what the one before it saved, whatever the two were signed with. It removes that password and switches unlocking off. Settings says so, and switching it on again asks for the password. [Development](development.md#keeping-permissions-across-rebuilds) says what a certificate of your own does keep.

## Seen at a real lock screen

On one Mac, a MacBook Air (13-inch, M4) on macOS 26.5, on 23 December 2026: a triple tap at the lock screen unlocked it. The password went straight to the lock screen's own process, and macOS let the user in a third of a second after the Return. The keyboard's way was not needed, and has not been seen to let anyone in.

Also seen there, with a wrong password saved: both ways typed it, macOS refused it both times, and Knurl typed nothing more until the Mac had been unlocked by hand. The password was not checked when it was typed into Settings then, so the slip showed only at the lock screen. It is checked now.

With the Mac locked, Knurl read it as locked, and the motion sensor still reported and taps were heard while the display was lit. The display goes dark about five seconds after locking if nothing touches the Mac.

On 24 December 2026 a triple tap unlocked the same Mac from a dark lock screen, three times within a minute. Each time the Mac had been locked with a double tap, its display went dark five or six seconds later, and the taps came two to eight seconds after that. The display said it was lit a tenth of a second after Knurl asked, the password went a second and a half later, straight to the lock screen's own process, and the Mac was unlocked two to three seconds after the taps. A double tap on the dark lock screen was heard and did nothing. Knurl waits for the display to say it is lit and then as long as it waits after locking, a second and a half; whether less would do has not been tried. If the display stays dark for three seconds nothing is typed, and the try does not count. Not tried that day: three taps that come later than the two minutes, a Mac that locked itself, a Mac on battery, and the sensor going off behind the dark screen once the password was typed and the Mac stayed locked.

Four changes made since those taps bear on them: Knurl tells the lock screen's process by where macOS keeps it, every build is signed with the hardened runtime, a sleep of the Mac calls a try off, and a display that Knurl lit is handed back to macOS when the try is over. A test copy of 0.2.0 with all four, signed as the release is, has unlocked the same Mac by a triple tap since, between 25 December 2026 and 1 January 2027. Whether its lock screen was lit or dark was not written down, nor whether the Mac had locked itself or ran on battery, nor what the display did afterwards. With the last of the four, what macOS does with the display once a try has unlocked a Mac that had locked itself is not known: it may go dark again soon after. The first of the four was looked at on the same Mac, locked, on 24 December 2026, with nothing typed: the app that macOS had in front and the process that carries the lock screen's name were both the program at the place Knurl goes by.

No automated check can repeat any of this without locking the Mac. Other Macs and other versions of macOS have not been tried. Nor has a Mac that is set to ask for its password only a while after its display has gone to sleep. The two minutes are counted from the moment the display went dark, not from the moment the Mac locked. With a wait of two minutes or more, Knurl therefore never listens behind the dark display, and a key has to be touched first. With a shorter wait it starts listening when macOS says that the Mac is locked, for what is left of the two minutes, and whether macOS says so behind a dark display has not been seen.

A copy of Knurl that was rebuilt is a different app to macOS. Accessibility then stays switched on in System Settings while macOS refuses the new copy, unless both copies were signed with the same certificate. The saved password is not readable by the new copy either way: on 24 December 2026 a rebuild signed with the same self-made certificate was refused it, without a question. The new copy removes it and switches unlocking off. Grant access again from Knurl's own Settings, General, and switch unlocking on again, which asks for the password. The developer build's tap journal says when a password was removed, and which of the two stopped an unlock.

What is checked: the keychain round trip, that a copy of the app which did not save the password is refused without a question, that it then removes the password and switches unlocking off, that a password it saved itself is left alone, which of the keychain's answers count as that refusal, which of them have Settings ask for the password again, that a password the Mac refuses is never saved, what VoiceOver is given to say when a password is not kept, that this Mac has a record to check one against, that the lock state reads as unlocked when it is, which actions may run while the Mac is locked, the rules for when the motion sensor goes on listening once the display is dark and for how long a display has been dark, tried on made-up displays and times, and that the clocks which tell of a sleep agree while the Mac is awake. No check asks the Mac about a real password, none locks a keychain, and none darkens a real display.

If you find a way past any of the guards above, please report it privately: see [SECURITY.md](../SECURITY.md).
