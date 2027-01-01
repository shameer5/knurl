#if DEBUG
import Foundation
import KnurlCore

/// The shared vocabulary for talking about this app: what to call a thing when describing how it feels or fails.
/// Shown in the debug console and exported with `Knurl --glossary`. Developer builds only.
///
/// Numbers are read from the engine's and the settings' defaults, so this text cannot drift from the code.
enum Glossary {
    struct Reference {
        let title: String
        let url: String
    }

    struct Term: Identifiable {
        let name: String
        /// Everyday ways of saying it, so the term can be found from a description.
        var alsoSaid: [String] = []
        /// One plain sentence.
        let meaning: String
        /// Where to see or change it in the app.
        var whereToLook: String? = nil
        /// A real system or paper that uses the term this way. Every link here was opened and checked.
        var seenIn: Reference? = nil
        /// What to ask for, using the term.
        var askFor: String? = nil
        var id: String { name }
    }

    struct Section: Identifiable {
        let title: String
        /// One line on what this group of terms is for.
        let blurb: String
        let terms: [Term]
        var id: String { title }
    }

    /// Long-form notes. Paragraphs are separated by blank lines; a line starting with "- " is a bullet.
    /// Inline Markdown only (bold, links).
    struct Note: Identifiable {
        let title: String
        let body: String
        var id: String { title }
    }

    static let sections: [Section] = [places, gestures, scrubbing, beside, feedback, updates, problems, internals, field, field2, field3]
    static let notes: [Note] = [firstChecks, reporting, motion]

    private static let engine = EngineConfig()
    private static let defaults = KnurlSettings()
    private typealias Limits = KnurlSettings.Limits

    private static func n(_ value: Double) -> String { String(format: "%g", value) }
    private static func range(_ range: ClosedRange<Double>) -> String { "\(n(range.lowerBound)) to \(n(range.upperBound))" }

    // MARK: This app's words

    private static let places = Section(
        title: "Places on the trackpad",
        blurb: "Use these to say where something happened.",
        terms: [
            Term(name: "Edge zone", alsoSaid: ["edge", "strip", "side"],
                 meaning: "The strip along one side of the trackpad where a slide is allowed to start.",
                 whereToLook: "The tinted strips on the trackpad drawing in Settings."),
            Term(name: "Edge width", alsoSaid: ["strip thickness", "how far in the edge reaches"],
                 meaning: "How far the edge zone reaches in from the rim, in millimetres.",
                 whereToLook: "Settings, Feel: Edge width. \(range(Limits.edgeWidthMM)) mm, \(n(defaults.edgeWidthMM)) by default."),
            Term(name: "Corner zone", alsoSaid: ["corner", "corner patch", "hot corner"],
                 meaning: "The square in a corner of the trackpad where a tap or a click counts as a corner tap.",
                 whereToLook: "The corner patches on the trackpad drawing in Settings."),
            Term(name: "Corner size",
                 meaning: "The side length of a corner zone, in millimetres.",
                 whereToLook: "Settings, Feel: Corner size. \(range(Limits.cornerSizeMM)) mm, \(n(defaults.cornerSizeMM)) by default."),
            Term(name: "Palm cut-off", alsoSaid: ["palm limit", "palm size"],
                 meaning: "The length of a contact above which a touch is taken for a palm and ignored.",
                 whereToLook: "Settings, Feel: Palm cut-off. \(range(Limits.palmLimitMM)) mm, \(n(defaults.palmLimitMM)) by default. Hand fitting sets it."),
            Term(name: "Landing depth", alsoSaid: ["how far in the finger rides"],
                 meaning: "How far in from the rim a finger rides over the first \(n(StrokeWatcher.landingTravelMM)) mm of a slide. The edge zone has to be wider than this or the slide never starts.",
                 whereToLook: "The tour's page \"Fit it to your hand\" shows it for the last slide."),
            Term(name: "Front and back", alsoSaid: ["near me", "near the keyboard", "top", "bottom"],
                 meaning: "Front is the trackpad edge nearest you and back is the edge nearest the keyboard; what the app calls the top edge is the back.",
                 whereToLook: "Debug console, Live: y reads 0 at the front and 1 at the back."),
            Term(name: "Along and across",
                 meaning: "Along is movement parallel to an edge, across is movement toward the middle of the pad; a slide has to be mostly along.",
                 whereToLook: "Debug console, Log: \"moved in from the edge\" means too much across."),
            Term(name: "Usable span",
                 meaning: "The middle \(n(engine.usableSpan * 100)) % of an edge, which is as far as a fingertip's centre can reach; it is treated as the full 0 to 100 % range.",
                 whereToLook: "Fixed in the engine: EngineConfig.usableSpan."),
        ])

    private static let gestures = Section(
        title: "Gestures",
        blurb: "What a finger does, and what the app calls it.",
        terms: [
            Term(name: "Edge slide", alsoSaid: ["swipe along the edge", "slider"],
                 meaning: "One finger landing in an edge zone and moving along it, which turns that edge into a slider.",
                 whereToLook: "Settings, Gestures: choose what each edge controls."),
            Term(name: "Activation", alsoSaid: ["kicking in", "the gesture starting"],
                 meaning: "The moment the app decides a touch is an edge slide and starts changing the level.",
                 whereToLook: "Debug console, Log: \"slide began\"."),
            Term(name: "Activation distance", alsoSaid: ["dead zone", "how far before it starts"],
                 meaning: "How far the finger must travel along the edge before a slide activates.",
                 whereToLook: "Settings, Feel: Activation distance. \(range(Limits.activationMM)) mm, \(n(defaults.activationMM)) by default."),
            Term(name: "Activation window",
                 meaning: "The time limit for covering the activation distance (\(n(engine.activationWindow)) s), so slow creeping never counts.",
                 whereToLook: "Fixed in the engine: EngineConfig.activationWindow."),
            Term(name: "Dominance",
                 meaning: "The rule that movement along the edge must be at least \(n(engine.dominance)) times the movement across it.",
                 whereToLook: "Fixed in the engine: EngineConfig.dominance."),
            Term(name: "Settle time", alsoSaid: ["landing pause"],
                 meaning: "How long a finger must have been down, alone, before its slide can begin (\(n(engine.settleTime)) s). The second finger of a two-finger scroll usually lands inside it, which is how a scroll that starts at the edge is told from a slide.",
                 whereToLook: "Fixed in the engine: EngineConfig.settleTime."),
            Term(name: "Relative slide", alsoSaid: ["grab anywhere", "nudge"],
                 meaning: "A slide where the level moves by how far you slide, starting from wherever it already was.",
                 whereToLook: "Settings, Feel: Slide mode, Relative. The default."),
            Term(name: "Absolute slide", alsoSaid: ["the edge is the bar", "jump to position"],
                 meaning: "A slide where the spot you touch is the level, so the far end of the edge is 100 %.",
                 whereToLook: "Settings, Feel: Slide mode, Absolute."),
            Term(name: "Sensitivity", alsoSaid: ["speed", "gain", "how fast it moves"],
                 meaning: "How much the level changes for a given slide distance in relative mode; at 1 a full-length slide covers the whole range.",
                 whereToLook: "Settings, Feel: Sensitivity. \(range(Limits.sensitivity))."),
            Term(name: "Corner tap", alsoSaid: ["tap in the corner", "double tap"],
                 meaning: "A quick light touch that lands and lifts inside a corner zone without moving (under \(n(engine.tapMaxDuration)) s, under \(n(engine.tapMaxTravelMM)) mm).",
                 whereToLook: "Settings, Gestures: choose what each corner does. Feel: single or double tap."),
            Term(name: "Corner click", alsoSaid: ["pressing the corner", "double click"],
                 meaning: "A physical press of the trackpad by a finger that landed in a corner zone; it counts the same as a corner tap.",
                 whereToLook: "Needs Accessibility access, so the click can be kept from reaching whatever is under the pointer."),
            Term(name: "Trigger", alsoSaid: ["fire", "go off"],
                 meaning: "A corner action running because the required number of taps or clicks arrived in time.",
                 whereToLook: "Debug console, Log: \"hit 2 of 2\", then the action."),
            Term(name: "Armed corner", alsoSaid: ["waiting for the second tap", "half a double tap"],
                 meaning: "A corner that has had the first tap of a double tap. It stays armed for the tap interval, unless the second tap fires it or a tap lands in another corner first. With single taps no corner is ever armed.",
                 whereToLook: "The corner light on the trackpad diagram, while it is faint. Debug console, Log: \"hit 1 of 2\"."),
            Term(name: "Tap interval",
                 meaning: "The longest pause allowed between the two taps of a double tap (\(n(engine.multiTapInterval)) s).",
                 whereToLook: "Fixed in the engine: EngineConfig.multiTapInterval."),
            Term(name: "Cooldown",
                 meaning: "A short pause after a trigger (\(n(engine.triggerCooldown)) s) in which corner taps are ignored, so one gesture cannot fire twice.",
                 whereToLook: "Fixed in the engine: EngineConfig.triggerCooldown."),
            Term(name: "Run Shortcut", alsoSaid: ["automation", "a shortcut from the Shortcuts app"],
                 meaning: "A corner action that runs one of your shortcuts from the Shortcuts app, chosen by name. Not the same as Keyboard Shortcut, which presses keys.",
                 whereToLook: "Settings, Gestures: choose Run Shortcut for a corner, then pick one in the row that appears under it."),
            Term(name: "Mute Sound and Mute Microphone",
                 meaning: "Two corner actions: the first silences what the Mac plays, the second what it hears. The microphone is muted with its own mute switch; one without a switch cannot be muted.",
                 whereToLook: "Settings, Gestures. The toast says \"Microphone muted\" or \"Microphone on\"."),
            Term(name: "Hand fitting", alsoSaid: ["calibration", "fit to my hand", "measure"],
                 meaning: "\(HandFit.strokesNeeded) slides along any edge, measured while gestures are paused. The edge width becomes the deepest landing depth of the last \(HandFit.strokesKept) slides plus \(n(HandFit.edgeMarginMM)) mm, and the palm cut-off \(n(HandFit.palmFactor)) times the widest fingertip.",
                 whereToLook: "The tour's second page. Settings, Feel: Fit to my hand. Undo puts both values back."),
            Term(name: "Measured slide",
                 meaning: "A slide that hand fitting counts: one finger alone, at least \(n(StrokeWatcher.minTravelMM)) mm along an edge, twice as far along as across, starting within \(n(StrokeWatcher.maxLandingMM)) mm of the rim.",
                 whereToLook: "The fit page counts them: \"1 of \(HandFit.strokesNeeded)\"."),
        ])

    private static let scrubbing = Section(
        title: "Scrubbing",
        blurb: "An edge that moves the playback position of a media player, or of a video by its app's own keys. Every distance here is a choice of feel.",
        terms: [
            Term(name: "Scrubbing", alsoSaid: ["seeking", "skipping through", "moving along the track", "playback position"],
                 meaning: "Moving the playhead of a media player with a slide along an edge that is set to the playback position. No edge is until you set one.",
                 whereToLook: "Settings, Gestures: choose Playback Position for an edge."),
            Term(name: "Playhead", alsoSaid: ["where it is in the song", "the position", "the progress bar"],
                 meaning: "Where a player is in its track. Knurl asks for it once, as the slide begins, and works it out from there, so the meter shows where the player was sent and not what it says.",
                 whereToLook: "The level meter while an edge scrubs: how far the track has got, over how long it is."),
            Term(name: "Player", alsoSaid: ["media player", "music app"],
                 meaning: "An app whose playhead Knurl can move: Music, Spotify, TV, QuickTime Player and VLC. A browser is not one: a video there is moved by the seek bar of its page or by seek keys.",
                 whereToLook: "Settings, Gestures, Playback. Players.swift in KnurlCore has a row for each."),
            Term(name: "Which player", alsoSaid: ["automatic", "pinned player"],
                 meaning: "Decided as each slide begins: the player picked in Settings and no other; or, with Automatic, the one in front, playing or paused; or else one that plays behind what is in front. One that is paused behind another app is left alone.",
                 whereToLook: "Settings, Gestures, Playback: Player. Terminal: Knurl --players (dev build) says which one a slide would move."),
            Term(name: "Connect", alsoSaid: ["allow", "the Automation permission"],
                 meaning: "Having macOS ask, once for each player, whether Knurl may control it. Only the Connect button does that. A slide never does: on a player that is not connected it moves nothing, and the overlay says where to connect it.",
                 whereToLook: "Settings, Gestures, Playback. System Settings, Privacy & Security, Automation."),
            Term(name: "Fine and coarse", alsoSaid: ["speed-sensitive", "acceleration", "how far it jumps"],
                 meaning: "How far a slide goes depends on how fast the finger is. At \(n(ScrubFeel.slow)) mm a second or slower each millimetre is worth \(n(ScrubFeel.fine)) s in any track. From \(n(ScrubFeel.fast)) mm a second on, the whole edge is worth the reach. Between the two it passes smoothly from one to the other.",
                 whereToLook: "Settings, Feel: Sensitivity multiplies both.",
                 askFor: "\"Finer when I go slowly\", \"a fast slide should start sooner\"."),
            Term(name: "Reach", alsoSaid: ["how far a fast slide gets"],
                 meaning: "How much of a track one fast slide along the whole edge covers: all of it up to \(n(ScrubFeel.whole)) s, and of a longer one the square root of \(n(ScrubFeel.whole)) times its length, which is \(Playhead.text(ScrubFeel.reach(of: 2400))) of a 40-minute episode and \(Playhead.text(ScrubFeel.reach(of: 7200))) of a two-hour film.",
                 askFor: "\"A fast slide should get me further in a film\"."),
            Term(name: "Finger slack", alsoSaid: ["the music stutters under a resting finger"],
                 meaning: "A finger has to be \(n(ScrubSlide.slackMM)) mm from where it last counted before it counts as having moved. Without it a finger that rests would send the player back and forth."),
            Term(name: "Seek bar", alsoSaid: ["the progress bar", "the scrubber", "video in a browser"],
                 meaning: "The slider that a page's player shows for where its video is. Knurl takes a slider for one if its words tell two times, the time gone and the whole, and its numbers, where it has any, tell the same. It asks the page in front for it through Accessibility, in a browser you have switched on, and where it finds one it moves the video by it and shows the meter as for a track.",
                 whereToLook: "Settings, Gestures, Video in other apps. SeekBar.swift in KnurlCore. Terminal: Knurl --seekbar (dev build) prints what the sliders of the page in front say.",
                 askFor: "\"Scrub a video in the browser like a song\"."),
            Term(name: "Step", alsoSaid: ["increase and decrease", "five seconds at a time"],
                 meaning: "What a screen reader's increase and decrease do to a seek bar, and how Knurl moves a video on a page. The page decides how far one goes: \(n(SteppedSlide.nominal)) s on YouTube, times how fast the video plays. A step that comes by itself is read back: the bar is asked where the video is after it, for \(n(SteppedSlide.follow)) s. The steps of a flick go out in runs of up to \(SteppedSlide.most) and are counted.",
                 whereToLook: "The meter, which shows the video's time and the browser's mark. Debug console, Log: \"the seek bar, 3 steps forward\".",
                 askFor: "\"Finer than a step\" is not to be had from Knurl: the page makes the step."),
            Term(name: "Seek keys", alsoSaid: ["the arrow keys", "video in other apps"],
                 meaning: "The keys with which an app moves its own video, the left and right arrow keys in a browser and in IINA. Knurl presses them in IINA, and in a browser where the page shows no seek bar that it can read, once you have switched that app on.",
                 whereToLook: "Settings, Gestures, Video in other apps: a switch for each app. SeekKeys.swift in KnurlCore has a row for each."),
            Term(name: "Jog", alsoSaid: ["steps", "presses"],
                 meaning: "What a slide does with seek keys: one press for every \(n(Jog.mmPerPress)) mm, at least \(n(Jog.interval)) s apart and \(Jog.most) at most. Nobody says where the video is, so there is nothing to follow and nothing to stop at.",
                 whereToLook: "The label at the screen edge counts: \"3 steps forward\", or \"+15 s\" where a step has a known length.",
                 askFor: "\"A slide should get me further in a video\"."),
            Term(name: "What has the keyboard", alsoSaid: ["focus", "the focused element"],
                 meaning: "The one thing in the app in front that a key would go to. Knurl asks the app what kind of thing it is, through Accessibility, before every seek key, and never what it is called or what stands in it.",
                 whereToLook: "Terminal: Knurl --focus (dev build) prints it for an app with seek keys while you click about in it."),
            Term(name: "Key guard", alsoSaid: ["why nothing was pressed", "click the video first"],
                 meaning: "Everything that has to be right before a seek key is pressed: the Mac unlocked, the app in front and switched on, no secure keyboard entry, no modifier key held, and the keyboard with a player or a page and with nothing that takes text or has a use of its own for the arrow keys. When in doubt no key is pressed.",
                 whereToLook: "The label at the screen edge says what spoke against it, and so does the Debug console, Log."),
        ])

    private static let feedback = Section(
        title: "Feedback",
        blurb: "What you see and feel while it works.",
        terms: [
            Term(name: "Level meter", alsoSaid: ["HUD", "overlay", "the bar", "the pill"],
                 meaning: "The capsule that appears at the screen edge matching the trackpad edge and shows the level while you slide, or the time in the track while you scrub.",
                 whereToLook: "Settings, General: the level indicator switch. Debug console, Controls: HUD."),
            Term(name: "Player's mark", alsoSaid: ["the player's logo", "the round logo", "the app's icon on the meter"],
                 meaning: "The round picture on the level meter while an edge scrubs. It says which player is moved, or in which browser the seek bar of a page is stepped, and stands where the edge's symbol would. It is cut from the icon of the app on this Mac, so Knurl carries no app's picture: a round sign that stands alone on a plain tile is shown by itself, as Spotify's green disc is, and any other icon on a tile keeps its tile, cut round. An icon on no tile, as one could be before macOS 26, is shown as it is. VoiceOver is told the app's name with it. In front of the lock screen the edge's symbol stands there instead, and no name is said.",
                 whereToLook: "RoundMark.swift in KnurlCore finds the circle, and Apps.mark(of:) cuts it out. Terminal: Knurl --snapshot <folder> hud-mark draws the meter with the mark of every player and every such browser on this Mac. A run that names no picture leaves these out: the marks are the apps' own."),
            Term(name: "Stranded overlay", alsoSaid: ["the overlay did not come", "no overlay over full screen"],
                 meaning: "When a full-screen space closes while the overlay's window is hidden, macOS leaves that window on one space only. It still joins spaces made later and never again the ones that were already there, so the level meter and the toasts stopped showing over apps kept in full screen and went on showing on the desktop. Knurl asks macOS, each time the overlay is shown, whether its window is on the space in front, and makes a new one on the spot if it is not. A moment later it asks once more whether the overlay can be seen.",
                 whereToLook: "Debug console, Log, category app: \"overlay window was not on the space in front, made again\". The dev build keeps the same lines in ~/Library/Logs/Knurl/overlay-journal.txt. Terminal: Knurl --selftest --overlay does it for real with two windows of its own."),
            Term(name: "Overlay at the lock screen", alsoSaid: ["lock screen overlay", "the meter on the lock screen"],
                 meaning: "With the Mac locked, the level meter of an edge slide and the labels of mute, play or pause, next and previous track show in front of the lock screen. Any other label stays behind it. They are drawn in a second panel, in a space of Knurl's own that macOS stacks above the lock screen's, and they take no clicks and no keys. They go when the Mac is unlocked, when the display goes dark, when another account takes the screen, when the Mac goes to sleep, and in any case five seconds after they were last shown. Where macOS will not have such a space, the overlay stays behind the lock screen.",
                 whereToLook: "The lines that begin \"lock screen overlay:\" in ~/Library/Logs/Knurl/overlay-journal.txt (dev build). Terminal: Knurl --selftest --quiet tries it against an empty window that stands in for the lock screen."),
            Term(name: "Toast",
                 meaning: "The small label that appears in the matching screen corner when a corner action runs.",
                 whereToLook: "Debug console, Controls: HUD."),
            Term(name: "Trackpad diagram", alsoSaid: ["the drawing", "the pad picture"],
                 meaning: "The drawing of the trackpad in Settings and the tour. An edge is drawn as a lane and a corner as a key. Each is its own piece with a gap around it, and a lane runs between the keys at its two ends, so no two overlap.",
                 whereToLook: "Settings, left side. The tour. Debug console, Live."),
            Term(name: "Corner light", alsoSaid: ["the glow in the corner", "the corner lighting up", "the bloom"],
                 meaning: "The light in a corner of the trackpad diagram when that corner of the trackpad is tapped: faint while the corner is armed, and a bloom that swells and fades when it fires. None of it falls past the trackpad's outline. With Reduce Motion the bloom only fades. A corner with nothing set for it does not light.",
                 whereToLook: "Settings, the tour and the debug console, while you tap a corner. Terminal: Knurl --snapshot <folder> pad-corner (dev build)."),
            Term(name: "Liquid Glass", alsoSaid: ["glass", "the frosted look"],
                 meaning: "Apple's translucent material in macOS 26. Knurl uses the system's own for the level meter, the toast, the Settings toolbar and the tour's buttons. On macOS 14 and 15 a blur stands in.",
                 whereToLook: "Seen on the level meter. Terminal: Knurl --show meter (dev build)."),
            Term(name: "Detent", alsoSaid: ["tick", "notch", "click feel"],
                 meaning: "A light haptic tick each time the level crosses a 10 % step, with \(n(TickGate.slack * 100)) % of slack so a finger resting on a step does not chatter.",
                 whereToLook: "Settings, Feel: Haptic feedback. Debug console, Controls: Haptics."),
            Term(name: "Limit bump", alsoSaid: ["end stop", "hitting the wall"],
                 meaning: "A firmer haptic tick when the level reaches 0 or 100 %, once for each arrival however long you keep pushing.",
                 whereToLook: "Debug console, Controls: Haptics."),
            Term(name: "Rubber band", alsoSaid: ["stretch", "overshoot"],
                 meaning: "The meter stretching slightly when you keep sliding past 0 or 100 %.",
                 whereToLook: "Seen on the level meter at either end."),
            Term(name: "Pointer hold", alsoSaid: ["freeze the cursor", "pin the pointer"],
                 meaning: "Keeping the pointer still while you slide, because macOS would otherwise move it with your finger. It is let go at once when the edge's control is unavailable.",
                 whereToLook: "Settings, Feel: the pointer hold switch."),
            Term(name: "Actuation ID",
                 meaning: "The number that selects which of the trackpad's built-in haptic patterns plays; the right numbers have to be found by feel.",
                 whereToLook: "Debug console, Controls: Haptics."),
        ])

    private static let updates = Section(
        title: "Updates",
        blurb: "How Knurl learns of a newer version, and where it says so.",
        terms: [
            Term(name: "Update check", alsoSaid: ["check for updates", "is there a new version"],
                 meaning: "One question to GitHub: which release of Knurl is the latest. Knurl asks it once every \(n(UpdateCheck.interval / 3600)) hours while the switch is on, and whenever it is told to. Every copy asks in the same words: the question names no version, no Mac and nobody. It is the only thing Knurl uses the network for, and nothing is downloaded or installed.",
                 whereToLook: "Settings, General, Updates. Updater.swift. Dev build: --pretend-update 9.0.0 answers every check with that version and asks nothing of GitHub."),
            Term(name: "Standing", alsoSaid: ["update state"],
                 meaning: "What Knurl knows after a check: a newer release is available, it is up to date, or it does not know. Up to date is said for \(n(UpdateCheck.freshness / 3600)) hours after an answer and no longer. A newer release stays on offer however old the answer.",
                 whereToLook: "UpdateCheck.swift, standing."),
            Term(name: "Update row", alsoSaid: ["the update item", "Up to Date"],
                 meaning: "The row above Quit in the menu bar icon's menu, which is always there. It reads Up to Date with a tick and the running version, Update Available with an orange arrow and the newer version, or Check for Updates when Knurl does not know. A click checks now, or opens the download page when there is an update.",
                 whereToLook: "The menu bar icon's menu. UpdateRow.swift."),
            Term(name: "Update dot",
                 meaning: "The dot on the top right corner of the menu bar icon while a newer version is waiting.",
                 whereToLook: "Menus.swift, icon. Terminal: Knurl --snapshot <folder> menu-bar-icon."),
            Term(name: "Update pill", alsoSaid: ["the update button in Settings"],
                 meaning: "The button under the trackpad drawing in Settings while a newer version is waiting. It opens the download page. Not the level meter, which is also called a pill.",
                 whereToLook: "Settings, left side, on every tab."),
            Term(name: "Pre-release", alsoSaid: ["beta", "release candidate"],
                 meaning: "A version with a hyphen in its name, such as 1.0.0-beta.2. Knurl never offers one as an update.",
                 whereToLook: "UpdateCheck.swift, newer."),
        ])

    private static let problems = Section(
        title: "When it goes wrong",
        blurb: "Words for describing a problem. Say which one you saw, then copy the diagnostic report.",
        terms: [
            Term(name: "False trigger", alsoSaid: ["misfire", "it went off by itself", "accidental"],
                 meaning: "Something happened that you did not ask for, such as the volume changing while you were only moving the pointer.",
                 whereToLook: "Debug console, Log: the \"slide began\" or corner line just before it."),
            Term(name: "Missed gesture", alsoSaid: ["it did not work", "no response", "ignored"],
                 meaning: "You did the gesture and nothing happened.",
                 whereToLook: "Debug console, Log: the line after the touch says why it was ignored."),
            Term(name: "Late start", alsoSaid: ["laggy start", "slow to kick in"],
                 meaning: "The slide activates, but only after more movement than feels right.",
                 whereToLook: "Settings, Feel: lower the activation distance."),
            Term(name: "Jump", alsoSaid: ["it snapped", "sudden change"],
                 meaning: "The level leaps instead of moving smoothly, most likely at the start of an absolute slide.",
                 whereToLook: "Settings, Feel: Slide mode."),
            Term(name: "Twitchy or sluggish", alsoSaid: ["too fast", "too slow"],
                 meaning: "The level moves too far, or not far enough, for the distance you slid.",
                 whereToLook: "Settings, Feel: Sensitivity."),
            Term(name: "Pointer creep", alsoSaid: ["cursor moved", "cursor drift"],
                 meaning: "The pointer moves during a slide even though pointer hold is on.",
                 whereToLook: "Settings, Feel: the pointer hold switch. How it behaves under a real finger has not been measured."),
            Term(name: "Click-through", alsoSaid: ["it clicked what was under the cursor"],
                 meaning: "A corner tap or click also clicked whatever was under the pointer.",
                 whereToLook: "Debug console, Status: Accessibility must be granted and the click tap installed."),
            Term(name: "Dead click", alsoSaid: ["my click did nothing"],
                 meaning: "An ordinary click was swallowed because the app took it for a corner click.",
                 whereToLook: "Debug console, Log: \"click swallowed\"."),
            Term(name: "Double fire",
                 meaning: "One gesture ran its action twice.",
                 whereToLook: "Debug console, Log: two trigger lines close together."),
            Term(name: "Palm", alsoSaid: ["resting hand", "heel of the hand", "thumb"],
                 meaning: "A contact too large to be a fingertip; anything longer than the palm cut-off (\(n(defaults.palmLimitMM)) mm by default) is ignored.",
                 whereToLook: "Debug console, Live: watch the major axis column while resting your palm."),
            Term(name: "Typing guard",
                 meaning: "Slides and corner taps are refused for a moment after a key press, so brushing the pad while typing does nothing.",
                 whereToLook: "Debug console, Log: \"keys were pressed a moment ago\"."),
            Term(name: "Drag guard", alsoSaid: ["click and drag"],
                 meaning: "A slide is refused while a mouse button is held, so dragging a window or a selection along the edge of the pad stays a drag.",
                 whereToLook: "Debug console, Log: \"a mouse button is held\"."),
            Term(name: "Stale touch", alsoSaid: ["finger was already down"],
                 meaning: "A finger that was already on the pad when a setting moved the zones or the trackpads restarted. It did not land in any zone, so it counts for nothing until it lifts.",
                 whereToLook: "Debug console, Log: \"the finger was already on the pad\"."),
            Term(name: "Company", alsoSaid: ["second finger", "two fingers"],
                 meaning: "Another finger on the pad; a slide or tap only counts if its finger was alone the whole time.",
                 whereToLook: "Debug console, Log: \"other fingers on the pad\"."),
            Term(name: "Stuck meter",
                 meaning: "The level meter stays on screen after you lift your finger.",
                 whereToLook: "Debug console, Log: check for a \"slide ended\" line."),
            Term(name: "Unavailable",
                 meaning: "The thing an edge controls cannot be read right now, for example an audio output with no volume control.",
                 whereToLook: "The meter shows a crossed-out state. Debug console, Controls shows \"unavailable\"."),
        ])

    private static let internals = Section(
        title: "Under the hood",
        blurb: "Developer words for the moving parts, in the order a touch passes through them.",
        terms: [
            Term(name: "Contact frame", alsoSaid: ["touch frame", "frame"],
                 meaning: "One report from the trackpad listing every finger it currently sees, sent many times a second.",
                 whereToLook: "Debug console, Live: frame count."),
            Term(name: "Malformed frame",
                 meaning: "A contact frame whose numbers make no sense. It is dropped whole and counted; a count that keeps rising means macOS changed the frame layout.",
                 whereToLook: "Debug console, Live: Malformed."),
            Term(name: "Touch state",
                 meaning: "The trackpad's own stage for each finger: hovering, touching down, touching, lifting, leaving.",
                 whereToLook: "Debug console, Live: state column. Only 3 and 4 count as contact."),
            Term(name: "Major axis",
                 meaning: "The long side of a finger's contact patch in millimetres, which is how palms are told from fingertips.",
                 whereToLook: "Debug console, Live."),
            Term(name: "Touch bridge",
                 meaning: "The part that listens to the trackpad through Apple's private MultitouchSupport framework.",
                 whereToLook: "MultitouchBridge.swift. Debug console, Status: Restart touch bridge."),
            Term(name: "Gesture engine", alsoSaid: ["recognizer"],
                 meaning: "The pure logic that turns contact frames into slide and corner events; it has no side effects, so tests can replay touches through it.",
                 whereToLook: "KnurlCore/GestureEngine.swift and its tests."),
            Term(name: "Candidate",
                 meaning: "A touch that started in an edge zone and may still become a slide.",
                 whereToLook: "Debug console, Live: Recognizer reads \"candidate\"."),
            Term(name: "Flicker",
                 meaning: "A contact that vanishes for a frame or comes back under a new number. A touch that lands in a corner within \(n(engine.minTapGap)) s of one leaving it is taken for the same touch, and neither half counts as a tap.",
                 whereToLook: "Debug console, Log: \"the contact only flickered\". Fixed in the engine: EngineConfig.minTapGap."),
            Term(name: "Event",
                 meaning: "What the engine reports: slide began, slide changed, slide ended, corner triggered.",
                 whereToLook: "Debug console, Log."),
            Term(name: "Router",
                 meaning: "The part that turns engine events into effects: system levels, a player's playhead, seek keys, corner actions, haptics and the meter.",
                 whereToLook: "GestureRouter.swift."),
            Term(name: "Click tap", alsoSaid: ["event tap"],
                 meaning: "A system hook that sees mouse clicks before apps do, used to swallow corner clicks; it needs Accessibility access.",
                 whereToLook: "Debug console, Status."),
            Term(name: "Echo click",
                 meaning: "The click macOS creates from a tap when tap to click is on. One is swallowed after each corner tap so it does not click through; with tap to click off, none is expected.",
                 whereToLook: "Debug console, Log: \"echo of the corner tap\"."),
            Term(name: "Touch recording", alsoSaid: ["trace", "replay"],
                 meaning: "The last few seconds of raw contact frames, saved so a misfire can be played back through the engine exactly as it happened.",
                 whereToLook: "Debug console, Status: Copy diagnostic report includes it. Terminal: Knurl --replay <file>."),
            Term(name: "Listen mode", alsoSaid: ["dry run"],
                 meaning: "Watching the real trackpad and printing what the recognizer would do, without doing any of it. Safe to leave running during ordinary work to count false triggers.",
                 whereToLook: "Terminal: Knurl --listen 60 (dev build)."),
            Term(name: "Simulator script",
                 meaning: "A canned gesture played through the engine as if a finger did it.",
                 whereToLook: "Debug console, Simulate."),
            Term(name: "Self-test",
                 meaning: "An automated run that plays scripts, checks that the real volume, brightness and backlight moved, and puts them back.",
                 whereToLook: "Terminal: Knurl --selftest (dev build)."),
            Term(name: "Snapshot",
                 meaning: "A picture of a window or the meter rendered off screen to a PNG, for reviewing the look without a screenshot. Liquid Glass is only drawn in a real window, so a snapshot shows the older blur in its place.",
                 whereToLook: "Terminal: Knurl --snapshot <folder> (dev build)."),
            Term(name: "DDC/CI", alsoSaid: ["monitor control", "external display brightness"],
                 meaning: "The control channel in a display cable. A monitor that is not Apple's is asked and told its brightness over it; Apple's displays use Apple's own private call instead. Written from the protocol and not yet run against a real monitor.",
                 whereToLook: "DDCMessage.swift for the bytes, SystemLevels.swift for the sending. Brightness goes to the display the pointer is on."),
            Term(name: "Dev build",
                 meaning: "The build that includes this console, the glossary, the simulator and the self-test; the release build has none of them.",
                 whereToLook: "Scripts/build-app.sh --dev."),
        ])

    // MARK: Beside the trackpad

    private static let knock = KnockConfig()
    private static let palm = PalmTapConfig()

    private static let beside = Section(
        title: "Beside the trackpad",
        blurb: "Two taps or three on the case beside the trackpad. The note \"What the motion sensor says\" has the measurements behind every number here.",
        terms: [
            Term(name: "Palm rest", alsoSaid: ["the empty space next to the trackpad", "the metal beside the trackpad"],
                 meaning: "The flat part of the case left and right of the trackpad. Nothing there senses touch, so a tap on it is felt as a jolt of the whole Mac.",
                 whereToLook: "Settings, Gestures, Palm rests."),
            Term(name: "Motion sensor", alsoSaid: ["accelerometer", "gyroscope", "IMU"],
                 meaning: "The chip inside the Mac that measures how the case is pushed (accelerometer, in g) and how it turns (gyroscope, in degrees a second), 800 times a second each. Reading it needs no permission and no password on this Mac.",
                 whereToLook: "Terminal: Knurl --motion 5 (dev build) prints what it says; add --passive to listen without switching it on."),
            Term(name: "Knock",
                 meaning: "One jolt of the case that stands out from what the case was already doing. A tap, a key press and a cup put down are all knocks.",
                 whereToLook: "Debug console, Log, category motion: every knock with its strength."),
            Term(name: "Jolt", alsoSaid: ["strength"],
                 meaning: "How far the acceleration moved in \(knock.span) samples, 5 milliseconds, in g. A knock begins when the jolt passes \(n(knock.threshold)) g divided by the Sensitivity setting, never below \(n(KnockConfig.leastThreshold)) g. The bar is the same for everyone until the slider moves it or it is fitted to somebody's taps.",
                 whereToLook: "Settings, Palm rests, Sensitivity."),
            Term(name: "Ringing",
                 meaning: "The bouncing of the case on its feet after a knock: 40 to 50 times a second, gone in about a tenth of a second. A new knock has to be \(n(knock.overRinging)) times what the case was still doing 10 milliseconds earlier, so the ringing is not heard as more knocks and a second tap on top of it is."),
            Term(name: "Double tap, triple tap", alsoSaid: ["palm tap", "back tap for the Mac", "metal tap", "knock"],
                 meaning: "Two or three knocks in a row, each \(n(palm.minGap)) to \(n(palm.maxGap)) s after the one before, with \(n(palm.quietBefore)) s of quiet before the first, while the Mac lies still and no key, button or trackpad touch explains them. What tells the two gestures apart is the count, which is a matter of when and so is what the sensor reads best. Where on the case the taps land is not used.",
                 whereToLook: "Settings, Gestures, Palm rests."),
            Term(name: "The wait for a third",
                 meaning: "After two knocks Knurl waits for a third: \(n(palm.patience)) times the gap between the first two, never longer than \(n(palm.maxGap)) s. That delay is the price of having a triple tap. With nothing set for a triple tap and unlocking off there is no wait, and a double tap answers \(n(palm.settle)) s after its second knock."),
            Term(name: "Out of step",
                 meaning: "A third knock that follows the second in less than the first gap divided by \(n(palm.haste)). People tap evenly, so slow, slow, quick is not a triple tap. Ignored."),
            Term(name: "Stray",
                 meaning: "A knock with less than \(n(palm.share * 100)) % of the strength of the strongest knock in its tap: a hand shifting, a bump through the desk. Neither counted nor held against the tap."),
            Term(name: "Too soft",
                 meaning: "A knock that was felt but stayed under the bar the Sensitivity setting puts up. It does not count; Settings shows it as a grey bar under the line.",
                 whereToLook: "Settings, Palm rests, Try it."),
            Term(name: "Fit to your taps", alsoSaid: ["calibration", "sensitivity calibration", "fit to my taps"],
                 meaning: "Sensitivity set from taps made the way you normally tap. Once \(TapFit.knocksNeeded) knocks are in (three double taps), the bar is put at \(n(TapFit.share * 100)) % of the softest of the latest \(TapFit.knocksKept), so an ordinary tap clears it with room to spare, and Sensitivity becomes the nearest notch of the slider that gives that bar. A knock under a third of the middle one is left out as a stray. Taps that were too soft to count are fitted to as well, which is the point; knocks ignored for another reason are not. Every further tap refines it.",
                 whereToLook: "The tour's page for taps. Settings, Palm rests: Fit to My Taps. Undo puts Sensitivity back."),
            Term(name: "Trying taps", alsoSaid: ["rehearsal"],
                 meaning: "While the tour's page for taps is the window being worked in, a tap is heard and shown and runs nothing, so trying one mutes no sound and locks no screen. Behind another window, and at the lock screen, a tap does what it is set to do.",
                 whereToLook: "Debug console, Log, category motion: \"shown in the tour and not acted on\". Terminal: Knurl --selftest --tour opens that page and checks it."),
            Term(name: "Try it", alsoSaid: ["the bars"],
                 meaning: "A bar for each knock as it lands, its height how hard the knock was, against a line that marks the least that counts. Under it, what the tap came to: a double tap, a triple tap, or why it was ignored. Knocks that a key press or a trackpad touch explains are not shown.",
                 whereToLook: "Settings, Gestures, Palm rests."),
            Term(name: "Signature",
                 meaning: "Six numbers for a knock: the direction the case was first pushed sideways and the direction it first swung round. The swing is read from the gyroscope's single readings, from the first that stands clear for as long as they keep turning that way, because the case swings back at once and an average points either way. A part is left as zeros when it was too weak to read (under \(n(knock.leastSideways)) g sideways, no reading of \(n(knock.leastSwing)) degrees a second). No longer used to tell left from right: only to refuse knocks that swung the case opposite ways, which one finger on one spot does not do."),
            Term(name: "Snap",
                 meaning: "The sharpest the case turned as a knock landed: the gyroscope's largest single reading, in degrees a second. Set against the knock's strength it says where the knock landed. A tap on the case snaps it round, \(n(87)) degrees a second or more for each g; a knock on the desk comes up through the feet and turns it slowly, mostly under \(n(46)). The line is at \(n(palm.leastSnap)).",
                 whereToLook: "Terminal: Knurl --motion prints it for every knock. The tap journal has it for every tap and every run that was turned down."),
            Term(name: "Through the desk",
                 meaning: "Knocks that did not land on the case: none of them tipped it, or one of them was hard for how little it snapped the case round. A tap on the case does both; a cup put down beside the Mac, or a knock on the desk, lifts all of it at once. Ignored."),
            Term(name: "One gesture, one action", alsoSaid: ["double firing", "the conflict"],
                 meaning: "A corner tap also jolts the case, and a corner and a tap on the case can be set to the same thing. Two guards keep one gesture from running it twice: a finger landing on or leaving the trackpad cancels a tap on the case heard at the same moment, and the same action from another place within half a second is refused.",
                 whereToLook: "Debug console, Log, category action: \"skipped, the same gesture just ran it\"."),
            Term(name: "Unlock with a triple tap", alsoSaid: ["knock to unlock"],
                 meaning: "At the lock screen, three taps make Knurl type your login password, which it keeps in your keychain. Off unless you switch it on and give the password. This Mac is asked about the password before it is kept, and a wrong one is refused there and then. Without a question the keychain gives it only to the copy of Knurl that saved it, and to the keychain every update and every rebuild is another copy. A copy that finds a password it cannot read removes it, switches this off, and says so under the switch until you switch it on again, which asks for the password. While the keychain is locked no copy can read it: Settings then says to unlock the keychain and leave this on, and nothing is removed. Three taps are not a secret: with this on, anyone who can touch the Mac can unlock it. Knurl types only while the lock screen is up, sends the keys to the lock screen's own process first, and after a try that left the Mac locked does not type again until you have unlocked it yourself. On a dark lock screen it wakes the display first and types once the display is lit: see Listening in the dark.",
                 whereToLook: "Settings, Gestures, Palm rests. The tap journal says when a password was removed."),
            Term(name: "At the lock screen",
                 meaning: "With the Mac locked, a corner or a tap on the case runs only what the keyboard's own media keys do there: mute, play or pause, next and previous track. Apps, shortcuts and keys wait until it is unlocked. An edge slide is not held back. Once the display is dark a tap runs nothing at all, except that three taps may still unlock. What shows there is under Overlay at the lock screen."),
            Term(name: "Listening in the dark", alsoSaid: ["dark listening", "the two minutes"],
                 meaning: "A Mac whose display is off is not being tapped, so the motion sensor goes off with the display. The one exception: with unlocking on and the Mac locked, the sensor stays on for \(n(KnurlSettings.darkListening)) s after the display goes dark, because the display goes dark about five seconds after locking and the tap that unlocks comes after that. In that time three taps unlock and no other tap does anything. The limit is the tap's own as well as the sensor's: three taps that come later do nothing, should the sensor still be on. Once Knurl has typed the password and the Mac is still locked there is no exception: nothing more is typed until the Mac has been unlocked by hand, so until then the sensor goes off with the display, and at once if the display is already dark. A Mac that says it is going to sleep stops listening at once, whatever its display says, and starts afresh when its display next wakes. A sleep that was announced and then called off with the display lit all along wakes no display, so the Mac's own word that it woke is taken as well, and the display is asked then: read from the code, not seen. The two minutes run on while it sleeps. A copy of Knurl opened behind a dark display was not there when it went dark, and listens for nothing until the display has been lit. A try that was still waiting when the Mac slept for more than half a second is over: nothing more is typed when it wakes.",
                 whereToLook: "The tap journal: \"motion sensor on for 120 s more of a dark display\", or for as many seconds as are left of the 120, then \"locked and dark, unlocking\" for a tap heard there and \"the display lit up after\" once it is lit. With the password typed and the Mac still locked: \"motion sensor off: the display is dark, and nothing more is typed until the Mac has been unlocked\". The note \"What the motion sensor says\" has what the limit was measured against."),
            Term(name: "Stillness",
                 meaning: "A Mac that is being carried or shifted is not listened to: its acceleration, smoothed over a tenth of a second, may not stray more than \(n(knock.stillness)) g from its one-second average."),
            Term(name: "Pairing", alsoSaid: ["stamp"],
                 meaning: "Matching each accelerometer sample with the gyroscope sample taken at the same moment. The two arrive in separate batches of 8; both carry a stamp that changes every 16 samples at the same instant, and that lines them up exactly. The stamp is not a clock and the same number comes back, so a match that says the sensors have moved apart is believed only when the next one says so too."),
            Term(name: "Open App", alsoSaid: ["quick launcher", "summon"],
                 meaning: "An action for a corner or a tap on the case that brings one app of your choice to the front, and hides it again when it is already in front. What comes forward after hiding is macOS's choice, as after Command-H.",
                 whereToLook: "Settings, Gestures: choose Open App for a corner, then pick the app."),
            Term(name: "Accent",
                 meaning: "The system's own Orange, which Knurl asks for when it starts, for itself alone. Every switch, slider and zone picks it up. The Mac's accent in System Settings is not touched, and nothing is saved.",
                 whereToLook: "Theme.swift, adoptAccent."),
            Term(name: "One Knurl at a time",
                 meaning: "The app and its developer build are two apps to macOS. Opened together, each would act on every gesture, so a mute would be done and undone at once. A copy that is opened asks any other that is running to quit.",
                 whereToLook: "Debug console, Log, category app."),
            Term(name: "Stale Accessibility entry", alsoSaid: ["it still says Grant access"],
                 meaning: "macOS gives Accessibility access to a signature, and an ad-hoc signature is one exact copy's. After an update from such a copy, or to one signed with another certificate, the list in System Settings can still show it switched on while the new copy has none. Grant access clears that entry and asks again.",
                 whereToLook: "Settings, General, Accessibility access."),
        ])

    // MARK: The field's words: taps on the case

    private static let field2 = Section(
        title: "Words from the field: taps on the case, launching, the system look",
        blurb: "For the palm rests, the app corner, the accent and Liquid Glass. Most build-changing first. Every link was opened and checked on 19 December 2026. Teaching, and telling left from right, were dropped later; their words stay here for the record.",
        terms: [
            Term(name: "Back Tap", alsoSaid: ["Quick Tap"],
                 meaning: "Apple's name for a double or triple tap on the back of an iPhone that runs an action; Google's Pixel calls two taps on the back Quick Tap.",
                 seenIn: Reference(title: "Apple Support: Use Back Tap on your iPhone", url: "https://support.apple.com/en-us/111772"),
                 askFor: "\"A Back Tap for the Mac: a double tap on the case runs an action.\" Google's version: https://support.google.com/pixelphone/answer/7443425?hl=en"),
            Term(name: "Tap detection: threshold, duration, latency, window",
                 meaning: "The four settings accelerometer chips use for taps: how hard, how short, how long to wait before a second tap may start, and how long it may take to come.",
                 seenIn: Reference(title: "Linux kernel: ADXL345 driver (tap threshold, duration, latent, window)", url: "https://docs.kernel.org/iio/adxl345.html"),
                 askFor: "\"Shorten the window for the second tap\", \"raise the tap threshold\"."),
            Term(name: "Whack gesture", alsoSaid: ["framing gesture"],
                 meaning: "A firm strike on a device read from its motion sensor. A pair of whacks of similar strength inside a time window marks the input as deliberate.",
                 seenIn: Reference(title: "Hudson, Harrison, Harrison, LaMarca: Whack Gestures (TEI 2010)", url: "https://www.chrisharrison.net/index.php/Research/WhackGestures"),
                 askFor: "\"Require the two knocks to be of similar strength\": the paper's way of cutting false triggers a thousandfold."),
            Term(name: "Retrigger cancel", alsoSaid: ["mask time", "crosstalk cancel"],
                 meaning: "Electronic drum pads use these to stop one hit counting twice while the pad still rings, and to stop a hit on one pad triggering its neighbour.",
                 seenIn: Reference(title: "Roland TD-25 parameter guide (Scan Time, Retrig Cancel, Mask Time, XTalk Cancel)", url: "https://static.roland.com/assets/media/pdf/TD-25_param_e01_W.pdf"),
                 askFor: "\"More retrigger cancel\" if one tap is ever heard as two; \"crosstalk from the keyboard\" if typing triggers it."),
            Term(name: "STA/LTA trigger",
                 meaning: "Seismology's detector: the short-time average of a signal over its long-time average. It fires when the present stands out from the usual, whatever the usual is.",
                 seenIn: Reference(title: "ObsPy tutorial: Trigger/Picker (classic STA/LTA)", url: "https://docs.obspy.org/tutorial/code_snippets/trigger_tutorial.html"),
                 askFor: "\"Raise the ratio over the background\", in place of a fixed threshold."),
            Term(name: "Sudden Motion Sensor", alsoSaid: ["SmackBook"],
                 meaning: "The accelerometer older Mac notebooks carried to park the hard disk when dropped. In 2006 people used it to switch desktops by slapping the side of the Mac.",
                 seenIn: Reference(title: "Apple Support: Mac notebooks, about the Sudden Motion Sensor", url: "https://support.apple.com/en-us/HT201666"),
                 askFor: "Prior art. SmackBook: https://tidbits.com/2006/05/29/sudden-motion-sensor-hacks/"),
            Term(name: "Enrolment", alsoSaid: ["template", "teaching"],
                 meaning: "Recording a person's own examples first and judging later input against them, as fingerprint readers do.",
                 askFor: "\"Enrol more taps\", \"show how well the enrolled taps separate\"."),
            Term(name: "Keystroke vibration side channel",
                 meaning: "Typing shakes a surface differently for each key, and a motion sensor nearby can recover words from it.",
                 seenIn: Reference(title: "Georgia Tech: (sp)iPhone, decoding vibrations from nearby keyboards (CCS 2011)", url: "https://www.eurekalert.org/news-releases/793358"),
                 askFor: "\"Keep no motion samples\", \"sensor off unless listening\"."),
            Term(name: "Accent colour",
                 meaning: "The one colour a Mac uses for selections and controls, chosen by its owner in System Settings. An app's own accent only shows while that setting is Multicolour.",
                 seenIn: Reference(title: "Apple Human Interface Guidelines: Color", url: "https://developer.apple.com/design/human-interface-guidelines/color"),
                 askFor: "\"Follow the system accent\", or \"give the app its own accent for people on Multicolour\"."),
            Term(name: "Liquid Glass, the functional layer",
                 meaning: "Apple's glass material is for controls and navigation that float above content: toolbars, sidebars, buttons, sheets. Apple's guidance says not to use it in the content layer.",
                 seenIn: Reference(title: "Apple Human Interface Guidelines: Materials", url: "https://developer.apple.com/design/human-interface-guidelines/materials"),
                 askFor: "\"Glass on the control layer, system group boxes for content\", which is what the app now does."),
            Term(name: "Summon", alsoSaid: ["launch or toggle", "quick launcher"],
                 meaning: "One trigger that opens an app, brings it forward if it is already open, and hides it if it is already in front.",
                 seenIn: Reference(title: "Apple: NSWorkspace openApplication(at:configuration:completionHandler:)", url: "https://developer.apple.com/documentation/appkit/nsworkspace/openapplication(at:configuration:completionhandler:)"),
                 askFor: "\"Summon Notes from the top-left corner\"; \"open only, never hide\" if the toggle is unwanted."),
        ])

    // MARK: The field's words: counting and unlocking

    private static let field3 = Section(
        title: "Words from the field: counting taps, unlocking, permissions that stick",
        blurb: "For double and triple taps, unlocking with a tap, and Accessibility after a rebuild. No links here: none of these words leans on a page that was opened and checked for it.",
        terms: [
            Term(name: "Multi-tap disambiguation", alsoSaid: ["tap count", "double or triple"],
                 meaning: "Telling one gesture from another by how many taps it has. The same problem as double click against triple click.",
                 askFor: "\"Add a quadruple tap\", or \"make a single tap count\" (it cannot: one knock is what a key press looks like)."),
            Term(name: "Inter-tap timeout", alsoSaid: ["the wait", "double-tap delay"],
                 meaning: "How long a system waits after a tap before deciding no more are coming. Whatever uses a higher count makes every lower count answer later.",
                 askFor: "\"Shorten the inter-tap timeout\", or \"make it follow my tempo more closely\" (it already scales with the gap between your first two taps)."),
            Term(name: "Debounce across sources", alsoSaid: ["one gesture, one action", "double firing"],
                 meaning: "Refusing a second trigger of the same thing that arrives too soon after the first, when two sensors can both report one physical event.",
                 askFor: "\"Widen the debounce window\", or \"debounce different actions too\"."),
            Term(name: "Convenience unlock", alsoSaid: ["not authentication"],
                 meaning: "Unlocking that saves typing and proves nothing about who is there. Authentication needs something you know, have or are; three taps are none of those.",
                 askFor: "\"Make it a real factor\": a rhythm only you know (weak, it can be watched), or a device that has to be near (a different feature)."),
            Term(name: "Synthetic input", alsoSaid: ["posting events", "typing for me"],
                 meaning: "Key presses made by a program. macOS delivers them to whatever has the keyboard unless they are addressed to one process, and needs Accessibility access for either.",
                 askFor: "\"Post to the lock screen's process only\", which is what Knurl tries first."),
            Term(name: "Lockout", alsoSaid: ["rate limiting", "one try"],
                 meaning: "Refusing further attempts after a failed one. Here: after a try that left the Mac locked, nothing is typed again until the owner has unlocked it.",
                 askFor: "\"Allow two tries\", or \"lock it out for an hour\"."),
            Term(name: "TCC", alsoSaid: ["Privacy & Security", "the Accessibility list"],
                 meaning: "The part of macOS that remembers which app was allowed what. It remembers an app by its code signature, not by its name.",
                 askFor: "\"Reset the TCC entry for Accessibility\", which is what Grant access now does before it asks."),
            Term(name: "Ad-hoc signature", alsoSaid: ["unsigned build", "signing identity"],
                 meaning: "A code signature with no certificate behind it, so it names one exact build. Every rebuild is a different app to macOS, and loses what was granted to the last. A certificate, even one you made yourself, gives all builds one identity.",
                 askFor: "\"Sign with my own certificate\": make one named Knurl Signing and the build script picks it up."),
            Term(name: "Release certificate", alsoSaid: ["Knurl Signing", "certificate leaf", "signed release"],
                 meaning: "The one certificate every release from 0.2.0 on is signed with, so that macOS can take an update for the same app as the version before it. A newer test copy signed with it kept Accessibility on one Mac, and nobody has updated from one signed release to the next yet. It is self-signed: not Apple's, and no notarization comes with it. make-dmg.sh knows it by the hash of its public part and packs no release signed with anything else. A certificate of the same name that you make for your own builds is another certificate. SECURITY.md has the test that tells a copy signed with it from any other: codesign --verify with -R and the hash. What codesign -d -r- prints is no test, because whoever signs a copy writes that text.",
                 askFor: "\"Pack an image that is no release\": SIGN_ID=- ./Scripts/make-dmg.sh signs it ad-hoc."),
        ])

    // MARK: The field's words

    private static let field = Section(
        title: "Words from the field",
        blurb: "What people who build input devices call these things, most build-changing first. Each has a real system that uses the word this way, and something you could ask for with it.",
        terms: [
            Term(name: "Palm rejection", alsoSaid: ["palm detection", "exclusion zone"],
                 meaning: "Telling a resting palm or thumb from a deliberate fingertip, so that it triggers nothing.",
                 seenIn: Reference(title: "libinput: Palm detection (exclusion zones on the left, right and top edges, and disable-while-typing)",
                                   url: "https://wayland.freedesktop.org/libinput/doc/latest/palm-detection.html"),
                 askFor: "\"Palm rejection is too loose on the left edge: resting my hand changes the brightness.\""),
            Term(name: "Recognizer states", alsoSaid: ["began", "failed", "state machine"],
                 meaning: "A gesture recognizer follows each touch through states: possible, began, changed, ended, or failed.",
                 seenIn: Reference(title: "Apple: UIGestureRecognizer.State",
                                   url: "https://developer.apple.com/documentation/uikit/uigesturerecognizer/state-swift.enum"),
                 askFor: "\"The edge slide should fail as soon as a second finger lands\", or \"it began too early\"."),
            Term(name: "Touch slop", alsoSaid: ["threshold", "wander", "hysteresis"],
                 meaning: "The distance a touch may wander before it counts as a deliberate move.",
                 seenIn: Reference(title: "Android: ViewConfiguration.getScaledTouchSlop()",
                                   url: "https://developer.android.com/reference/android/view/ViewConfiguration"),
                 askFor: "\"Give corner taps more slop\", or \"lower the slop before a slide starts\"."),
            Term(name: "Absolute and relative mapping",
                 meaning: "Absolute means the position on the device is the value; relative means movement changes the value from wherever it was.",
                 seenIn: Reference(title: "Wikipedia: Pointing device, classification (absolute vs. relative movement)",
                                   url: "https://en.wikipedia.org/wiki/Pointing_device"),
                 askFor: "\"Make volume absolute but keep brightness relative.\""),
            Term(name: "Takeover", alsoSaid: ["pick-up", "soft takeover", "parameter jump"],
                 meaning: "What an absolute control does when its position disagrees with the value it controls: jump to it, wait until you pass it, or scale toward it.",
                 seenIn: Reference(title: "Ableton Live manual: Takeover Mode (None, Pick-Up, Value Scaling)",
                                   url: "https://www.ableton.com/en/manual/midi-and-key-remote-control/"),
                 askFor: "\"In absolute mode use pick-up: do nothing until my finger passes the current level.\""),
            Term(name: "Gain and acceleration", alsoSaid: ["control-display gain", "transfer function"],
                 meaning: "Gain is how far the output moves for a given finger movement; acceleration makes the gain grow with speed.",
                 seenIn: Reference(title: "libinput: Pointer acceleration (adaptive, flat and custom profiles)",
                                   url: "https://wayland.freedesktop.org/libinput/doc/latest/pointer-acceleration.html"),
                 askFor: "\"Add acceleration: a slow slide for fine control, a quick flick to cover the whole range.\""),
            Term(name: "Tap versus click", alsoSaid: ["tap to click"],
                 meaning: "A tap is a light touch that lands and lifts; a click is a physical press; a trackpad can be set to turn taps into clicks.",
                 seenIn: Reference(title: "libinput: Tap-to-click behaviour",
                                   url: "https://wayland.freedesktop.org/libinput/doc/latest/tapping.html"),
                 askFor: "\"Corner taps work but corner clicks do not\", or the other way round."),
            Term(name: "Event tap",
                 meaning: "A hook that lets a program watch and change the stream of mouse and keyboard events before apps receive them.",
                 seenIn: Reference(title: "Apple: Quartz Event Services",
                                   url: "https://developer.apple.com/documentation/coregraphics/quartz-event-services"),
                 askFor: "\"The event tap is not swallowing the corner click.\""),
            Term(name: "Software button areas", alsoSaid: ["soft buttons", "clickpad zones"],
                 meaning: "Regions of a one-piece trackpad where a click means something different, such as a bottom corner for right click.",
                 seenIn: Reference(title: "libinput: Clickpad software button behavior",
                                   url: "https://wayland.freedesktop.org/libinput/doc/latest/clickpad-softbuttons.html"),
                 askFor: "\"Treat the top corners as software button areas with their own actions.\""),
            Term(name: "Edge scrolling",
                 meaning: "A long-standing touchpad feature where sliding one finger along an edge scrolls; the closest ancestor of this app's edge slides.",
                 seenIn: Reference(title: "libinput: Scrolling (edge scrolling along the right and bottom edges)",
                                   url: "https://wayland.freedesktop.org/libinput/doc/latest/scrolling.html"),
                 askFor: "\"Behave like edge scrolling: only a touch that starts inside the edge zone counts.\""),
            Term(name: "Detent (the mechanical idea)",
                 meaning: "A point where a control resists or snaps into place, giving steps you can feel without looking.",
                 seenIn: Reference(title: "Wikipedia: Detent",
                                   url: "https://en.wikipedia.org/wiki/Detent"),
                 askFor: "\"Put a detent every 5 % instead of every 10 %\", or \"the detent tick is too strong\"."),
            Term(name: "Notarization", alsoSaid: ["Developer ID", "Gatekeeper"],
                 meaning: "Apple's automated scan of software distributed outside the Mac App Store; without it macOS warns people before the first launch.",
                 seenIn: Reference(title: "Apple: Notarizing macOS software before distribution",
                                   url: "https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution"),
                 askFor: "\"Sign with a Developer ID and notarize the disk image.\" This needs a paid Apple Developer account."),
        ])

    // MARK: Notes

    private static let firstChecks = Note(title: "First things to check by hand", body: """
        Everything below has been built and passes its automated tests. Real touches were watched once, passively, on 19 December 2026: frames arrive 125 times a second and none was malformed, x runs left to right, y runs from the front (0) to the back (1), and a fingertip reads a major axis of 8 to 11 mm. Ordinary pointing in the middle of the pad triggered nothing. On a Mac that has not run Knurl before, check these by hand, in this order, and note which ones fail.

        - Palm size. A resting palm should read a major axis well over \(n(defaults.palmLimitMM)) mm. Debug console, Live.
        - Hand fitting. On the tour's second page, slide an edge three times the way you would for volume. No level may move while the page is up. Check that the edge width it picks still catches your slides and that Undo puts the old values back. Its rules (the margin, twice the fingertip) are reasoning, not measurement.
        - Run Shortcut, with a shortcut that does nothing you would mind. A shortcut that fails should show a second toast saying it did not run.
        - Mute Microphone, while nothing else is using the microphone. It has only ever been written back as it was.
        - An external monitor, if there is one: slide the brightness edge with the pointer on it. This path has never met a real monitor.
        - Edge slides. Right edge moves the volume, left the display brightness, top the keyboard backlight, and the level meter appears at the matching screen edge.
        - Scrubbing. Set the bottom edge to Playback Position and press Connect beside a player that is open: macOS should ask, and the row should then read Connected. No question and a row that reads Refused would mean that macOS does not honour the entitlement of this build. Play something and slide: slowly, fast, resting in the middle, past both ends. The sound should follow and the meter should agree with the player's own time when you lift. Then with the player behind another app, paused and playing. `Knurl --players` says what each player answers, and `Knurl --nudge` sends one back five seconds and forward again.
        - Seek bar. Switch a browser on under Video in other apps, play a video on YouTube and slide along the edge: the meter should show the video's time beside the browser's mark, the video should follow in steps, a flick should cross minutes, and the meter should agree with the page's own time when you lift. Then with the video paused, at twice the speed, and with the caret in the page's search field: the video must move and the caret must not. Then go to another tab while the steps of a flick still go out: the video in the tab you left should stop within ten steps. And in absolute mode, rest the finger after it has moved: the video should play on and not be pulled back. `Knurl --seekbar` says what the sliders of the page say, and `Knurl --seekbar step` steps the bar once each way. By hand, on one Mac, a video has been scrubbed by the seek bar of its page in Safari, Chrome, Arc and Dia. On which pages, and in which of these cases, is not known.
        - Seek keys. Switch a browser on under Video in other apps, open a video file by itself there, which shows no seek bar that Knurl can read, click the page beside it and slide along the edge: the label should count the steps and the video should jump as often. Then put the caret in a text field on the same page and slide again: the label should say that a text field has the keyboard, and the caret must not move. `Knurl --focus` says what the browser reports while you click about. With a test copy from before the seek bar was read, the keys moved a YouTube video in one browser on one Mac. The cases here have not been confirmed.
        - Pointer hold. The pointer stays put while you slide.
        - Haptics. You can feel the begin, detent and limit ticks. Try other actuation IDs under Controls and note the numbers you prefer.
        - Corner taps, with tap to click switched on and switched off. Then corner clicks. A fast double tap must still count: if it does not, the two taps are being taken for one flickering contact.
        - The corner light. With Settings open, double-tap a corner: a faint light after the first tap, a bloom after the second. Tap once and wait: the faint light should go out by itself. Then double-click a corner, do both on the tour's page for corners, and once more with Reduce Motion switched on.
        - Two-finger scrolling that starts with one finger on an edge, and dragging a window with a finger running along an edge. Neither should start a slide.
        - No click-through once Accessibility access is granted.
        - Play/pause, next and previous track, Mission Control. Lock screen last.
        - Palm rests. Switch them on (Settings, Gestures, Palm rests) and tap the case beside the trackpad with a fingertip, the way you tap a key and not the way you knock on a door: twice, then three times. Watch Try it: a bar for every knock, and under it what the tap came to or why it was ignored. Then: does a double tap ever run the triple tap's action or the other way round, and does typing, clicking or putting a cup down ever set one off? The developer build keeps a line for each in ~/Library/Logs/Knurl/palm-taps-journal.txt.
        - A corner and a tap on the case set to the same action, mute for one. Tap the corner: the sound must change once, not twice.
        - Unlock with a triple tap, last, and only if you want it. Switch it on, type your password, lock with Control-Command-Q, wait a second, tap three times. If the Mac stays locked, unlock it by hand: Knurl will not type again until you have, and Settings says the try failed. Then lock again, let the display go dark, which takes about five seconds, and tap three times: the display should light up and the Mac open two to three seconds later. No automated check can run this one.
        - The overlay at the lock screen. Lock with Control-Command-Q. While the lock screen is lit, slide the edge for the volume: the level meter should show in front of the lock screen and go about a second after the finger lifts. Then a corner or a double tap on the case that is set to Mute: its label should show. See whether the meter of the top edge covers the clock, and whether one at the bottom edge stays clear of the password field. Let the display go dark and slide again: the meter should come as the display lights up. Then unlock and read the lines that begin "lock screen overlay:" in ~/Library/Logs/Knurl/overlay-journal.txt (dev build).
        - Grant access. After a rebuild that is signed ad-hoc, General says access is missing while System Settings shows Knurl switched on. One click on Grant access should clear the old entry, open the list and ask again.
        - The saved password, if unlocking was on before a rebuild. Settings, Gestures, Palm rests: the switch should be off, and the line under it should say that Knurl removed a saved password it could no longer read. Switch it on and type your password: that line should go, and three taps should unlock again.
        - Open App. Give a corner an app; double-tap opens it, and again hides it.
        - Normal use for an hour with the Log open: any false trigger at all.
        """)

    private static let motion = Note(title: "What the motion sensor says", body: """
        Every number in the palm-rest code was measured on one MacBook Air (13-inch, M4), the development machine, lying on a desk, on 19 December 2026, with `Knurl --motion`. It runs no faster than these facts allow.

        - **Reading it.** Two HID devices on Apple's vendor page, usage 3 (accelerometer) and 9 (gyroscope). Each sends a 22-byte report 800 times a second once its driver is given a report interval of 1250 microseconds, in batches of 8 every 10 milliseconds. Opening them asked for no permission and no password. The system registry reads an interval of 0 even while reports flow, so whether the sensor is on is found by listening without switching it on (`--passive`); the self-test does that after stopping.
        - **Pairing.** Bytes 18 to 21 of a report change every 16 samples as a rule, in both sensors at the same sample and to the same value. That lines the two streams up exactly; without it they are right to within a batch.
        - **At rest.** The acceleration moves 0.00065 g in 5 milliseconds as a rule and under 0.002 g ninety-nine times in a hundred. Sideways alone it reaches 0.002 g. The gyroscope, averaged over 10 milliseconds, stayed within 0.29 degrees a second of its resting reading.
        - **What it can hear.** The accelerometer passes little above 50 swings a second: from 80 up, its resting signal has thousands of times less power than below 40, and from 160 up a hundred thousand times less. A knock therefore shows as a swing over several samples, never as a one-sample spike. The gyroscope reaches to 400, losing about three quarters of its power on the way.
        - **A real knock.** Up and down by 0.018 to 0.046 g, ringing 40 to 50 times a second and gone in 60 to 100 milliseconds. Its jolt over 5 milliseconds was 0.024 to 0.058 g. Sideways it reached only 0.003 to 0.004 g, and it turned the case 0.3 to 0.6 degrees a second for a few samples: both close to what the sensor's noise does, which is why left and right are hard to tell apart for a soft tap.
        - **The trackpad's own click is not felt.** Twelve haptic ticks, four kinds, moved the reading 0.0002 to 0.0005 g: nothing. So Knurl's own ticks cannot set it off, and there is no built-in test knock.
        - **Cost.** About 5 % of one processor core while the sensor is on. It is on only while palm taps are switched on, and off while the screen sleeps, but for the two minutes of listening in the dark.
        - **Cost, measured again on 23 December 2026.** Read from outside, from the counters macOS keeps for a copy of Knurl that was listening, in rounds of five seconds. With the display lit: on battery in Low Power Mode, with nobody touching the Mac, 45 rounds had a median of 5.4 % of one core, the middle half between 5.1 and 5.6, which the processor's own count of energy puts at 6.2 milliwatts, 5.8 to 6.9. On the charger, 68 rounds had a median of 5.5 % and 5.9 milliwatts. In 106 of those 113 rounds none of it ran on a performance core. Behind a dark display at the lock screen, on the charger with nobody near: 24 rounds, a median of 5.3 % and 5.7 milliwatts, none of it on a performance core. With the sensor off there, three short rounds read 0.01 % and under a hundredth of a milliwatt. What the sensor chip takes, and the system's own share of passing its reports on, is in neither number and was not measured.
        - **Taps as first taught.** Usual strength 0.027 g. The push of a left tap and of a right tap pointed 28 degrees apart, the turn 67 degrees apart. The first rule for telling sides apart asked for a fixed difference that pushes 28 degrees apart can never reach, and let the noisy turn count as much as the clean push: 10 of 12 knocks told apart, so both sides became one gesture. The rule was then rewritten to count everything in scatters.
        - **Why the first version was finicky.** The lesson also set how hard a tap had to be: 35 % of the strength taught. It asked for a knock as on a door, and the knocks taught were 0.324 g, which put the bar at 0.113 g, and at 0.057 g with Sensitivity at its top. Ordinary taps there were 0.027 g. So most taps were never heard at all, and the ones that were had their side decided by which way the case turned, a reading that a soft tap buries in the sensor's noise. Both were this project's mistakes, not the sensor's.
        - **Ordinary use, nobody tapping.** Three minutes of pointing, scrolling and typing, listened to without acting: 69 knocks of 0.010 to 0.089 g, and three pairs that the rules of the time would have called a double tap. A tap is therefore not told from use by how hard it is. What tells it is that no key, button or trackpad contact came with it, and how many there were.
        - **Left and right, dropped.** Sides were then replaced by counts. Two taps or three is a matter of when the knocks came, which the sensor reads to a millisecond; which side they came from is a matter of a turn of half a degree a second.
        - **Recorded taps and mistakes, 23 December 2026.** The same Mac on the same desk, its owner tapping as they normally do and then making mistakes on purpose, six rounds of 14 to 22 seconds saved with `--motion --csv`: 5 double taps, 10 triple taps, 8 double taps on different spots, knocks on the desk, bumps and nudges, and typing. Everything below comes from replaying those.
        - **Samples were being lost.** The stamp is not a clock: of 1052 changes in 22 seconds, 52 brought back the number from two changes before. Matched against the other sensor's older report, that put the pairing 32 samples out until the next report corrected it, and the eight samples in hand were thrown away: 1360 of 83 933 in the six rounds, 333 in one. The counts are sixteen bits wide and start over every 82 seconds, which lost up to sixteen more each time. A new offset is now believed once two stamp changes in a row have said it, and counts are compared in sixteen bits: none lost in the same six rounds.
        - **What a tap really does to the gyroscope.** One sharp swing of two or three samples, 2.1 to 11.4 degrees a second, then a swing back that is as large or larger, then a little ringing. It comes 12 to 17 milliseconds before the accelerometer, which smooths what it reports, shows the knock. Averaged over 10 milliseconds the two swings nearly cancel, 0.4 to 3.1 degrees a second, and which of them wins changes from knock to knock on one spot. That was "the taps landed in different places": 7 of 10 triple taps and 2 of 8 double taps were refused for it, and in two knocks lost samples had taken the first swing out altogether. Read from the first swing alone, neighbouring knocks of one tap came out 0.90 to 1.00 alike in all 33 pairs, and taps on different spots point different ways.
        - **On the case or through the desk.** The sharpest reading for each g of the knock: 87 to 271 degrees a second in 57 knocks of taps on the case; 19 to 46 in 19 of 21 knocks on the desk, 58 and 85 in the other two. Three pairs of knocks on the desk, 0.11 to 0.45 g, had been taken for double taps. The line is at \(n(palm.leastSnap)), and one knock under it refuses the tap. A resting reading strays up to 0.41 from the average, so a knock on the desk softer than about 0.01 g cannot be told this way; none softer than 0.028 g was recorded.
        - **Before and after, on those recordings.** Taps accepted: 14 of 23 before, 23 of 23 after. Mistakes taken for a tap: 4 before, 1 after. The one left is two knocks on the case itself, 0.079 and 0.073 g, a quarter of a second apart, swinging the same way and snapping like a tap. Nothing the sensor reports sets it apart from a double tap, because it is one.
        - **Seen at a lock screen, 22 December 2026.** The sensor does report there while the display is lit, and taps were heard. The display goes dark about five seconds after locking if nothing touches the Mac, and Knurl switched the sensor off with it, so a tap on a dark lock screen was not heard.
        - **Unlocked at a lock screen, 23 December 2026.** The same Mac on macOS 26.5, its owner tapping, the build with the first swing: a triple tap at the lit lock screen, the password sent straight to the lock screen's process, and macOS let the user in a third of a second after the Return. Its own log says the password was accepted and shows no Touch ID. Twice before that the saved password was wrong: both ways typed it, macOS refused it both times, and nothing more was typed until the Mac had been unlocked by hand. In those two minutes 12 double taps and 8 triple taps were taken, at 0.025 to 0.10 g. The likeness of their knocks was 0.96 to 1.00 in 24 pairs and within 0.03 of nothing in 4, never between: one half of the signature read opposite in those four, and the journal does not say which. Two more tries were refused for their rhythm, and none for where they landed.
        - **How long a dark display stays dark, 16 to 23 December 2026.** From the same Mac's power log (`pmset -g log`), every time its display went dark in seven days: 121 times. Sixteen were the lid closing, with the Mac asleep five seconds later. 101 times the display was lit again with the Mac awake all along: 52 of them within ten seconds, 66 within two minutes, 77 within five, 83 within ten, and 11 only after more than half an hour. With its lid open that Mac did not once fall asleep by itself, because another app kept it awake. So listening in the dark needs a limit of its own: without one the sensor could have been on behind a dark display for as much as 48.6 hours of that week, and with \(n(KnurlSettings.darkListening / 60)) minutes for 92 minutes of it at most. The log does not say when the Mac was locked, so both count every dark display.
        - **A Mac that locks itself, 23 December 2026.** After two minutes untouched on the charger the display went to sleep and the Mac locked with it. The system log has the order: the display began to sleep, the lock screen was asked for 4 milliseconds later ("lock from display dim"), macOS had the Mac down as locked 0.273 seconds after the display began to sleep and said so 2 milliseconds after that. So there the dark display comes first and the lock a quarter of a second after it. Knurl may hear of the dark display before the Mac is locked and switch the sensor off, so it keeps the word that the Mac is locked when that comes, and looks once more a second after the display went dark. When that Mac was next woken by hand, the display was lit 0.21 seconds after it was asked to wake, and the Mac unlocked 1.6 seconds after that, not by Knurl. Seen a second time the same evening by a program with no window, which is told what Knurl is told: of the sleeping display with the Mac still reading as unlocked, and 0.15 seconds later that the Mac was locked.
        - **Asked to light a dark lock screen, 23 December 2026.** The same Mac had locked itself and had not been touched for 286 seconds, and later for 598. Each time a small program apart from Knurl asked the display to wake the way Knurl asks, by saying that somebody is at the Mac, and sent no key. The display said it was lit 0.012 and 0.066 seconds later, the Mac stayed locked, and the asking did not count as a key or a touch. From then on all that Knurl asks before it sends a key was so: the Mac locked, this user's session on the screen, the lock screen's process there and in front. The first time the program left after half a second, and the display was dark again 10.6 seconds after it lit. The second time it stayed for 30 seconds, and the display stayed lit until it left. Knurl stays, so it takes its word back when a try is over. Until 24 December 2026 it did not, and macOS kept that word for as long as the display takes to go to sleep: two minutes there on the charger. How soon the lock screen takes keys after lighting needs the keys: the next note.
        - **A tap on a dark lock screen, 24 December 2026.** The same Mac, its owner tapping, three times within a minute, from the tap journal. Locked by a double tap; the display dark five or six seconds later, with "motion sensor on for 120 s more of a dark display"; three taps two to eight seconds after that; "the display lit up after 0.1 s; typing in 1.5 s"; typed by way of the lock screen's own process; unlocked two to three seconds after the taps. A double tap on the dark lock screen was heard and not acted on. The second and a half is what the lock screen gets after locking, and it was enough each time; less has not been tried. Not tried that day: three taps later than the two minutes, a Mac that locked itself, a Mac on battery.
        - **Why two minutes.** A Mac on battery that nothing keeps awake is set to fall asleep a minute after it was last touched (`pmset`: sleep 1), and a sleeping Mac hears nothing, so on such a Mac a longer limit changes nothing; two minutes is that minute with room. It is not the battery that keeps the limit short: two minutes of listening are 0.74 joules, less than a thousandth of a percent of that Mac's 53.8 watt-hours. It is that for every minute of it, three knocks that pass for taps open the Mac with nobody there, and how often that happens has not been counted. Seen while measuring: the sensor's reports do not count as somebody using the Mac. The system's clock of idle time ran on for 170 seconds while they flowed, and the display goes dark with the sensor on.
        - **Not measured.** Music from the Mac's own speakers (one check: the loudspeakers barely reach the accelerometer), a Mac on a lap or a bed, other Mac models (some are reported to need administrator rights), knocks on the desk softer than 0.028 g, whether a Mac still falls asleep by itself while the sensor reports, and how often a tap is missed or a mistake taken over days of ordinary use. The developer build's tap journal is where those numbers will come from.
        """)

    private static let reporting = Note(title: "How to report a problem", body: """
        - Say what you did, using the words above: "slid up the right edge", "double tapped the top-left corner".
        - Say what you expected and what happened. The section "When it goes wrong" has a word for most cases: false trigger, missed gesture, late start, jump, click-through.
        - Straight after it happens, open Debug console, Status, press **Copy diagnostic report** and paste it into the report. It holds the recent log, with the engine's reason for every decision, and the touch recording that lets the exact moment be replayed.
        - For how something feels (too twitchy, tick too strong), say which setting or haptic number you ended up preferring.
        """)

    // MARK: Export

    static var markdown: String {
        var out = ["# Knurl glossary", "", "Developer notes. Not part of the app people install.", ""]
        for section in sections {
            out += ["## \(section.title)", "", section.blurb, ""]
            for term in section.terms {
                out += ["### \(term.name)", ""]
                if !term.alsoSaid.isEmpty { out += ["*Also said:* \(term.alsoSaid.joined(separator: ", "))", ""] }
                out.append(term.meaning)
                if let text = term.whereToLook { out += ["", "*Where:* \(text)"] }
                if let reference = term.seenIn { out += ["", "*Seen in:* [\(reference.title)](\(reference.url))"] }
                if let text = term.askFor { out += ["", "*Ask for:* \(text)"] }
                out.append("")
            }
        }
        for note in notes {
            out += ["## \(note.title)", "", note.body, ""]
        }
        return out.joined(separator: "\n")
    }
}
#endif
