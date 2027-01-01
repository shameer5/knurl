import Foundation
import Testing
@testable import KnurlCore

private func keys(_ id: String) throws -> SeekKeys { try #require(SeekKeys.all.first { $0.id == id }) }

private func thing(_ role: String, _ subrole: String? = nil) -> Focus.Kind { Focus.Kind(role: role, subrole: subrole) }

/// What stands around a page in Safari, whose tabs and side bar are things of its own window.
private let safari = [thing("AXScrollArea"), thing("AXGroup"), thing("AXTabGroup"), thing("AXSplitGroup"), thing("AXWindow", "AXStandardWindow")]

/// The player on a page after a click on its video: a group with the video and its buttons in it.
private func player(_ role: String = "AXGroup", _ subrole: String? = nil, focused: Bool = true, text: Bool = false,
                    around: [Focus.Kind] = [thing("AXGroup"), thing("AXGroup", "AXLandmarkMain"), thing("AXWebArea")] + safari,
                    inside: [Focus.Kind] = [thing("AXGroup"), thing("AXButton"), thing("AXSlider")]) -> Focus {
    Focus(kind: thing(role, subrole), isFocused: focused, takesText: text, around: around, inside: inside)
}

/// Everything as it has to be for a key: a video in the app in front, switched on, and nothing against it.
private func scene(_ keys: SeekKeys, _ focus: Focus? = player()) -> KeyScene {
    KeyScene(isLocked: false, front: keys.id, allowed: [keys.id], hasAccess: true, secureInput: false, modifierHeld: false, focus: focus)
}

// MARK: The table

@Suite struct TheSeekKeys {
    @Test func eachAppIsInTheTableOnce() {
        #expect(SeekKeys.all.map(\.id) == ["com.apple.Safari", "com.google.Chrome", "company.thebrowser.Browser", "company.thebrowser.dia",
                                           "com.microsoft.edgemac", "com.brave.Browser", "org.mozilla.firefox", "com.colliderli.iina"])
    }

    /// An app that can be asked where it is and told where to go is never sent a key instead.
    @Test func noAppIsAlsoAPlayer() {
        #expect(Set(SeekKeys.all.map(\.id)).isDisjoint(with: Player.all.map(\.id)))
    }

    /// The two arrow keys by themselves. A letter would be typed, and with a modifier key ← goes a page back.
    @Test func eachTakesThePlainArrows() {
        for keys in SeekKeys.all {
            #expect(keys.back.keyCode == 123 && keys.back.modifiers == 0 && keys.back.label == "←")
            #expect(keys.forward.keyCode == 124 && keys.forward.modifiers == 0 && keys.forward.label == "→")
        }
    }

    /// What a press moves in a browser is up to the page, and nobody is told a number that is not known.
    @Test func onlyIINASaysHowFarAPressGoes() {
        #expect(SeekKeys.all.filter { $0.seconds != nil }.map(\.id) == ["com.colliderli.iina"])
        #expect(SeekKeys.all.last?.seconds == 5)
    }

    /// Settings says of an app that nobody has tried it until somebody has. Four were, by hand, on one Mac.
    @Test func fourWereTriedByHand() {
        #expect(SeekKeys.all.filter(\.tried).map(\.id) == ["com.apple.Safari", "com.google.Chrome", "company.thebrowser.Browser", "company.thebrowser.dia"])
    }

    @Test func whatASlideDidIsSaidInSecondsWhereTheyAreKnown() throws {
        let iina = try keys("com.colliderli.iina"), safari = try keys("com.apple.Safari")
        #expect([-2, -1, 0, 1, 12].map(iina.told) == ["−10 s", "−5 s", "0 s", "+5 s", "+60 s"])
        #expect([-2, -1, 0, 1, 12].map(safari.told) == ["2 steps back", "1 step back", "0 steps", "1 step forward", "12 steps forward"])
    }
}

/// While a video plays, a browser keeps the display from going to sleep, and macOS says which app does and why.
@Suite struct TheHoldOnTheDisplay {
    @Test func aVideosHoldIsKnownByItsKindAndItsName() throws {
        let chrome = try keys("com.google.Chrome"), safari = try keys("com.apple.Safari")
        #expect(chrome.isVideo(hold: "NoDisplaySleepAssertion", named: "Video Wake Lock"))
        #expect(safari.isVideo(hold: "PreventUserIdleDisplaySleep", named: "com.apple.WebCore: HTMLMediaElement playback"))
        #expect(try keys("org.mozilla.firefox").isVideo(hold: "NoDisplaySleepAssertion", named: "video-playing"))
        #expect(try keys("com.colliderli.iina").isVideo(hold: "PreventUserIdleDisplaySleep", named: "IINA playback is in progress"))
    }

    /// A call, a page that asked for the light to stay on, a video behind another tab that only keeps the Mac awake.
    @Test func anyOtherHoldIsNoVideo() throws {
        let chrome = try keys("com.google.Chrome"), safari = try keys("com.apple.Safari")
        #expect(!chrome.isVideo(hold: "NoIdleSleepAssertion", named: "WebRTC has active PeerConnections"))
        #expect(!chrome.isVideo(hold: "NoDisplaySleepAssertion", named: "Screen Wake Lock"))
        #expect(!chrome.isVideo(hold: "NoIdleSleepAssertion", named: "Video Wake Lock"))
        #expect(!safari.isVideo(hold: "PreventUserIdleSystemSleep", named: "com.apple.WebCore: HTMLMediaElement playback"))
        #expect(!safari.isVideo(hold: "PreventUserIdleDisplaySleep", named: "Video Wake Lock"))
        #expect(!safari.isVideo(hold: "", named: ""))
    }

    /// A jump interrupts the picture, and a browser may let go of the display until it moves again.
    @Test func aVideoThatWasJustSentAlongIsStillThere() {
        var memory = VideoMemory()
        #expect(!memory.plays(holds: false, in: 7, at: 100))
        #expect(memory.plays(holds: true, in: 7, at: 100))
        // It was seen, but nothing was pressed: a video that has been paused since is paused.
        #expect(!memory.plays(holds: false, in: 7, at: 100.1))
        memory.pressed(in: 7, at: 101)
        #expect(memory.plays(holds: false, in: 7, at: 101.1))
        #expect(memory.plays(holds: false, in: 7, at: 103.9))
        #expect(!memory.plays(holds: false, in: 8, at: 101.1))
        #expect(!memory.plays(holds: false, in: 7, at: 104.1))
    }
}

// MARK: Where a key may go

@Suite struct WhereAKeyMayGo {
    @Test func theVideoInFrontGetsTheKey() throws {
        for keys in SeekKeys.all where keys.place == .page {
            #expect(scene(keys).refusal(of: keys) == nil)
            // Nothing on the page was clicked: the page itself has the keyboard.
            #expect(scene(keys, player("AXWebArea", around: safari, inside: [])).refusal(of: keys) == nil)
            // A button of the player's own, which keeps the keyboard after a click on it.
            for role in ["AXButton", "AXCheckBox", "AXLink"] { #expect(scene(keys, player(role, inside: [])).refusal(of: keys) == nil) }
        }
        let iina = try keys("com.colliderli.iina")
        #expect(scene(iina, player("AXWindow", "AXStandardWindow", around: [], inside: [])).refusal(of: iina) == nil)
    }

    /// Each fact by itself is enough to hold the key back.
    @Test func oneThingAgainstItIsEnough() throws {
        for keys in SeekKeys.all {
            let good = scene(keys, keys.place == .page ? player() : player("AXWindow", around: [], inside: []))
            #expect(good.refusal(of: keys) == nil)
            func refusal(_ change: (inout KeyScene) -> Void) -> KeyScene.Refusal? {
                var scene = good
                change(&scene)
                return scene.refusal(of: keys)
            }
            #expect(refusal { $0.isLocked = true } == .locked)
            #expect(refusal { $0.front = "com.apple.Notes" } == .notInFront)
            #expect(refusal { $0.front = nil } == .notInFront)
            #expect(refusal { $0.allowed = [] } == .notSwitchedOn)
            #expect(refusal { $0.allowed = Set(SeekKeys.all.map(\.id)).subtracting([keys.id]) } == .notSwitchedOn)
            #expect(refusal { $0.hasAccess = false } == .noAccess)
            #expect(refusal { $0.secureInput = true } == .secureInput)
            #expect(refusal { $0.modifierHeld = true } == .modifierHeld)
            #expect(refusal { $0.focus = nil } == .unknown)
            #expect(refusal { $0.focus?.takesText = true } == .text)
        }
    }

    /// At the lock screen nothing else is worth finding out, and nothing else is said.
    @Test func theLockScreenComesBeforeEverything() throws {
        let safari = try keys("com.apple.Safari")
        let scene = KeyScene(isLocked: true, front: nil, allowed: [], hasAccess: false, secureInput: true, modifierHeld: true, focus: nil)
        #expect(scene.refusal(of: safari) == .locked)
    }

    /// Every kind of thing that AppKit, Safari, Chrome and Firefox tell VoiceOver about, one that nobody has heard
    /// of, and none. Five get a key. The rest take the arrows themselves, take text, or say nothing that helps.
    @Test func onlyFiveKindsOfThingOnAPageGetAKey() throws {
        let roles = ["AXApplication", "AXBrowser", "AXBusyIndicator", "AXButton", "AXCell", "AXCheckBox", "AXColorWell", "AXColumn", "AXComboBox",
                     "AXDateField", "AXDateTimeArea", "AXDisclosureTriangle", "AXDrawer", "AXGrid", "AXGroup", "AXGrowArea", "AXHandle", "AXHeading",
                     "AXHelpTag", "AXImage", "AXImageMap", "AXIncrementor", "AXLayoutArea", "AXLayoutItem", "AXLevelIndicator", "AXLink", "AXList",
                     "AXListMarker", "AXMatte", "AXMenu", "AXMenuBar", "AXMenuBarItem", "AXMenuButton", "AXMenuItem", "AXOutline", "AXPage",
                     "AXPopUpButton", "AXPopover", "AXProgressIndicator", "AXRadioButton", "AXRadioGroup", "AXRelevanceIndicator", "AXRow", "AXRuler",
                     "AXRulerMarker", "AXScrollArea", "AXScrollBar", "AXSearchField", "AXSecureTextField", "AXSheet", "AXSlider", "AXSplitGroup",
                     "AXSplitter", "AXStaticText", "AXSystemWide", "AXTabGroup", "AXTable", "AXTextArea", "AXTextField", "AXTimeField", "AXToolbar",
                     "AXUnknown", "AXValueIndicator", "AXWebArea", "AXWindow", "AXSomethingNew", ""]
        for keys in SeekKeys.all where keys.place == .page {
            let taking = roles.filter { role in
                scene(keys, player(role, around: role == "AXWebArea" ? safari : player().around)).refusal(of: keys) == nil
            }
            #expect(taking == ["AXButton", "AXCheckBox", "AXGroup", "AXLink", "AXWebArea"])
        }
        let iina = try keys("com.colliderli.iina")
        #expect(roles.filter { scene(iina, player($0, around: [thing("AXWindow")])).refusal(of: iina) == nil } == ["AXWindow"])
    }

    /// It is told apart from the rest because there is something to do about it: click somewhere else.
    @Test func aPlaceForTextIsCalledThat() throws {
        for keys in SeekKeys.all {
            for role in ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField", "AXSecureTextField", "AXDateField", "AXTimeField"] {
                #expect(scene(keys, player(role)).refusal(of: keys) == .text)
                // A button in a text that is being written: the text has the keyboard as well.
                #expect(scene(keys, player("AXButton", around: [thing("AXGroup"), thing(role)] + player().around)).refusal(of: keys) == .text)
            }
        }
        // The address at the top of a browser's window is in no page.
        let safari = try keys("com.apple.Safari")
        #expect(scene(safari, player("AXTextField", around: [thing("AXGroup"), thing("AXToolbar"), thing("AXWindow")])).refusal(of: safari) == .text)
    }

    /// A mail that is being written, a document: whatever it calls itself, something can be typed into it.
    @Test func aThingThatTakesTextGetsNoKeyWhateverItIsCalled() throws {
        let chrome = try keys("com.google.Chrome")
        for role in ["AXButton", "AXCheckBox", "AXGroup", "AXLink", "AXWebArea"] {
            #expect(scene(chrome, player(role, text: true, around: role == "AXWebArea" ? safari : player().around)).refusal(of: chrome) == .text)
        }
    }

    /// In a row of buttons, a menu, a set of tabs or a table the arrow keys go from one to the next.
    @Test func aThingInsideOneThatTakesTheArrowsGetsNone() throws {
        let chrome = try keys("com.google.Chrome")
        for role in ["AXToolbar", "AXMenu", "AXMenuBar", "AXMenuItem", "AXTabGroup", "AXRadioGroup", "AXList", "AXOutline", "AXTable", "AXRow",
                     "AXCell", "AXGrid", "AXSlider", "AXPopUpButton", "AXSplitter", "AXUnknown", "AXSomethingNew"] {
            for focused in ["AXButton", "AXCheckBox", "AXGroup", "AXLink"] {
                let focus = player(focused, around: [thing("AXGroup"), thing(role), thing("AXGroup"), thing("AXWebArea")] + safari)
                #expect(scene(chrome, focus).refusal(of: chrome) == .elsewhere)
            }
        }
    }

    /// A button in the browser's own bar, a side bar, a tab. No page has the keyboard, so no video has it.
    @Test func whatIsInNoPageGetsNone() throws {
        let safari = try keys("com.apple.Safari")
        for role in ["AXButton", "AXCheckBox", "AXGroup", "AXLink"] {
            #expect(scene(safari, player(role, around: [thing("AXToolbar"), thing("AXWindow")])).refusal(of: safari) == .elsewhere)
            #expect(scene(safari, player(role, around: [thing("AXGroup"), thing("AXWindow")])).refusal(of: safari) == .elsewhere)
        }
    }

    /// A video from another site stands in a page of its own inside the page. If that page has the keyboard and
    /// nothing on it, there is no telling: mail and document sites keep what is being written in just such a page.
    @Test func aPlayerInAFrameGetsTheKeyAndABareFrameDoesNot() throws {
        for keys in SeekKeys.all where keys.place == .page {
            let frame = [thing("AXWebArea"), thing("AXScrollArea"), thing("AXGroup"), thing("AXWebArea")] + safari
            #expect(scene(keys, player(around: frame)).refusal(of: keys) == nil)
            #expect(scene(keys, player("AXButton", around: frame)).refusal(of: keys) == nil)
            #expect(scene(keys, player("AXWebArea", around: Array(frame.dropFirst()))).refusal(of: keys) == .unknown)
        }
    }

    /// A key in a frame is told to the page in the frame and to nothing around it: a table there, a row of tabs.
    @Test func whatIsAroundAFrameHasNoPartInIt() throws {
        for keys in SeekKeys.all where keys.place == .page {
            for role in ["AXTable", "AXTabGroup", "AXList", "AXToolbar", "AXOutline"] {
                let frame = [thing("AXGroup"), thing("AXWebArea"), thing("AXScrollArea"), thing(role), thing("AXWebArea")] + safari
                #expect(scene(keys, player(around: frame)).refusal(of: keys) == nil)
            }
            // Unless the frame itself stands in something that is being written.
            let written = [thing("AXGroup"), thing("AXWebArea"), thing("AXGroup"), thing("AXTextArea"), thing("AXWebArea")] + safari
            #expect(scene(keys, player(around: written)).refusal(of: keys) == .text)
        }
    }

    /// A browser that has not read a frame yet can only say that the frame has the keyboard. What in it does, a
    /// text field perhaps, is not known, and may be a moment later.
    @Test func aFrameThatHasNotSaidWhatIsInItGetsNone() throws {
        let chrome = try keys("com.google.Chrome")
        for inside in [[], [thing("AXWebArea")], [thing("AXScrollArea")], [thing("AXGroup"), thing("AXWebArea")]] {
            #expect(scene(chrome, player(inside: inside)).refusal(of: chrome) == .unknown)
        }
        // Safari says of a bare video that it is one, and there is nothing in it to be read.
        let safari = try keys("com.apple.Safari")
        #expect(scene(safari, player("AXGroup", "AXVideo", inside: [])).refusal(of: safari) == nil)
    }

    /// A page that calls a part of itself an application takes the keys there for itself, whatever it is: a
    /// spreadsheet, a game, a drawing. Some players do too, and they go without. Firefox has a word of its own for it.
    @Test func anApplicationInAPageKeepsItsKeys() throws {
        for (id, subrole) in [("com.apple.Safari", "AXWebApplication"), ("com.google.Chrome", "AXWebApplication"),
                              ("org.mozilla.firefox", "AXLandmarkApplication")] {
            let browser = try keys(id), application = thing("AXGroup", subrole)
            #expect(scene(browser, player("AXGroup", subrole)).refusal(of: browser) == .application)
            for role in ["AXButton", "AXGroup"] {
                let focus = player(role, around: [thing("AXGroup"), application, thing("AXWebArea")] + safari)
                #expect(scene(browser, focus).refusal(of: browser) == .application)
            }
            // The whole page may be one. The page has the keyboard then, and the application is what is in it.
            #expect(scene(browser, player("AXWebArea", around: safari, inside: [application])).refusal(of: browser) == .application)
            // One that is around a frame hears nothing of a key pressed in it.
            let frame = [thing("AXGroup"), thing("AXWebArea"), thing("AXScrollArea"), application, thing("AXWebArea")] + safari
            #expect(scene(browser, player(around: frame)).refusal(of: browser) == nil)
        }
    }

    /// Items one under the other, as in any text. A list to choose from is another thing, and is in the test above.
    @Test func aPlainListTakesNoArrows() throws {
        for keys in SeekKeys.all where keys.place == .page {
            let focus = player(around: [thing("AXGroup"), thing("AXList", "AXContentList"), thing("AXWebArea")] + safari)
            #expect(scene(keys, focus).refusal(of: keys) == nil)
            #expect(scene(keys, player("AXList", "AXContentList")).refusal(of: keys) == .elsewhere)
        }
    }

    /// Safari names the next thing around when the one with the keyboard is hidden from VoiceOver, and that one
    /// does not claim to have it.
    @Test func whatDoesNotClaimTheKeyboardGetsNone() throws {
        let safari = try keys("com.apple.Safari")
        for role in ["AXButton", "AXCheckBox", "AXGroup", "AXLink", "AXWebArea"] {
            #expect(scene(safari, player(role, focused: false)).refusal(of: safari) == .unknown)
        }
    }

    /// The way out to the window is broken off: what else is around it is not known.
    @Test func aThingThatIsNotKnownOutToItsWindowGetsNone() throws {
        let chrome = try keys("com.google.Chrome")
        #expect(scene(chrome, player(around: [])).refusal(of: chrome) == .unknown)
        #expect(scene(chrome, player(around: [thing("AXGroup"), thing("AXWebArea")])).refusal(of: chrome) == .unknown)
        #expect(scene(chrome, player("AXWebArea", around: [])).refusal(of: chrome) == .unknown)
    }

    /// A window by itself says nothing about a page, and a page is nothing that IINA has.
    @Test func eachAppHasItsVideoInItsOwnPlace() throws {
        let safari = try keys("com.apple.Safari"), iina = try keys("com.colliderli.iina")
        #expect(scene(safari, player("AXWindow", around: [], inside: [])).refusal(of: safari) == .elsewhere)
        for role in ["AXWebArea", "AXGroup", "AXButton", "AXTable", "AXSlider"] {
            #expect(scene(iina, player(role, around: [thing("AXWindow")])).refusal(of: iina) == .elsewhere)
        }
    }

    /// The scene is asked for the app that the slide began in. Another one in front is another matter, whatever is
    /// switched on for it.
    @Test func aSlideStaysWithTheAppItBeganIn() throws {
        let safari = try keys("com.apple.Safari"), chrome = try keys("com.google.Chrome")
        var both = scene(safari)
        both.allowed = [safari.id, chrome.id]
        #expect(both.refusal(of: safari) == nil)
        #expect(both.refusal(of: chrome) == .notInFront)
    }
}

// MARK: How many presses

/// A finger on an edge and somebody who presses as soon as the slide says so.
private struct Thumb {
    var jog: JogSlide
    var time = 100.0
    var presses: [(forward: Bool, time: Double)] = []
    var ticks: [TickGate.Tick] = []
    let edge: Double

    init(edge: Double = 103.6, sensitivity: Double = 1) {
        self.edge = edge
        jog = JogSlide(edgeMM: edge, sensitivity: sensitivity)
    }

    mutating func press() {
        guard case let .press(forward) = jog.step(at: time) else { return }
        ticks.append(jog.pressed(forward: forward, at: time))
        presses.append((forward, time))
    }

    /// Starts and stops gently, in frames 8.2 ms apart, which is what a MacBook Air M4 sends.
    mutating func slide(_ mm: Double, in seconds: Double) {
        let frames = max(2, Int((seconds / 0.0082).rounded()))
        var before = 0.0
        for frame in 1...frames {
            let u = Double(frame) / Double(frames)
            let along = mm * (10 * pow(u, 3) - 15 * pow(u, 4) + 6 * pow(u, 5))
            time += 0.0082
            jog.moved(by: (along - before) / edge)
            before = along
            press()
        }
    }

    /// The finger does not move, or has gone.
    mutating func wait(_ seconds: Double) {
        let end = time + seconds
        while time < end {
            time += 0.002
            press()
        }
    }

    mutating func lift() { jog.lifted(at: time) }
    var net: Int { presses.reduce(0) { $0 + ($1.forward ? 1 : -1) } }
}

@Suite struct HowOftenASlidePresses {
    /// The table in docs/how-it-works.md, on the usable part of the bottom and the right edge of a MacBook Air
    /// (13-inch, M4).
    @Test func theTableOnTheRulesPage() {
        for (mm, seconds, edge, presses) in [(5, 0.4, 103.6, 1), (20, 1, 103.6, 2), (32, 0.31, 103.6, 4), (103.6, 4, 103.6, 13), (63, 2, 63, 8)] {
            for way in [1.0, -1] {
                var thumb = Thumb(edge: edge)
                thumb.slide(mm * way, in: seconds)
                thumb.wait(1.5)
                #expect(thumb.net == Int(way) * presses, "\(mm) mm in \(seconds) s")
                #expect(thumb.presses.count == presses)
            }
        }
    }

    /// In the touches saved on 19 December 2026 a resting finger wandered 0.51 mm at most. Nearly twice as much is
    /// tried as well.
    @Test func aFingerThatRestsPressesNothing() {
        for wander in [0.51, 0.95] {
            for start in stride(from: 0.0, through: 24, by: 0.25) {
                var thumb = Thumb()
                thumb.slide(start, in: 0.5)
                thumb.wait(1)
                let before = thumb.presses.count
                for _ in 0..<20 {
                    thumb.slide(wander, in: 0.1)
                    thumb.wait(0.15)
                    thumb.slide(-wander, in: 0.1)
                    thumb.wait(0.15)
                }
                // The wandering itself may take it over one line, once.
                #expect(thumb.presses.count - before <= 1, "\(wander) mm from \(start) mm")
            }
        }
    }

    @Test func twoPressesAreNeverCloserThanTheInterval() {
        var thumb = Thumb()
        thumb.slide(103.6, in: 0.3)
        thumb.lift()
        thumb.wait(1.5)
        #expect(thumb.presses.count > 5)
        for (one, next) in zip(thumb.presses, thumb.presses.dropFirst()) { #expect(next.time - one.time >= Jog.interval - 1e-9) }
        // No faster than a key that is held down, as macOS is set out of the box.
        #expect(Jog.interval >= 0.09)
        // Whoever presses is told when to come back.
        var jog = JogSlide(edgeMM: 100, sensitivity: 1)
        jog.moved(by: 0.5)
        #expect(jog.step(at: 10) == .press(forward: true))
        _ = jog.pressed(forward: true, at: 10)
        guard case let .wait(seconds?) = jog.step(at: 10.04) else { return #expect(Bool(false), "\(jog.step(at: 10.04))") }
        #expect(abs(seconds - (Jog.interval - 0.04)) < 1e-9)
    }

    /// The finger has gone back before the app was sent all the way: what is owed the one way is not pressed first.
    @Test func turningBackTakesBackWhatIsNotPressedYet() {
        var thumb = Thumb()
        thumb.slide(80, in: 0.12)
        thumb.slide(-80, in: 0.12)
        thumb.wait(1.5)
        #expect(thumb.net == 0)
        #expect(thumb.presses.count <= 4)
    }

    @Test func aFingerThatComesBackBringsTheVideoBack() {
        var thumb = Thumb()
        thumb.slide(32, in: 0.5)
        thumb.wait(0.5)
        #expect(thumb.net == 4)
        thumb.slide(-32, in: 0.5)
        thumb.wait(0.5)
        #expect(thumb.net == 0)
        #expect(thumb.presses.count == 8)
        thumb.slide(-20, in: 0.5)
        thumb.wait(0.5)
        #expect(thumb.net == -2)
    }

    /// A flick is over before the keys are. They follow for a second, and then the video has jumped by itself.
    @Test func whatIsOwedAfterTheFingerHasLiftedIsPressedForASecond() {
        var flick = Thumb()
        flick.slide(32, in: 0.1)
        flick.lift()
        flick.wait(2)
        #expect(flick.net == 4)
        #expect(flick.jog.step(at: flick.time) == .over)

        var late = Thumb()
        late.jog.moved(by: 0.5)
        late.lift()
        late.time += ScrubSlide.patience + 0.01
        late.wait(1)
        #expect(late.presses.isEmpty)
        #expect(late.jog.step(at: late.time) == .over)
    }

    /// The seek bar of a page has taken the video part of the way, and then it is no use. The keys do what the
    /// finger asks for from there on, and not all of it again.
    @Test func whatSomethingElseHasDoneIsNotPressedAgain() {
        var thumb = Thumb()
        thumb.jog.moved(by: 28 / thumb.edge)
        #expect(thumb.jog.step(at: thumb.time) == .press(forward: true))
        thumb.jog.countFromHere()
        thumb.wait(1)
        #expect(thumb.presses.isEmpty)
        thumb.slide(16, in: 0.5)
        thumb.wait(0.5)
        #expect(thumb.net == 2)
        thumb.slide(-32, in: 0.5)
        thumb.lift()
        thumb.wait(1.5)
        #expect(thumb.net == -2)
        // Where keys have been pressed already, what they did stays done.
        var pressed = Thumb()
        pressed.slide(16, in: 0.5)
        pressed.wait(0.5)
        pressed.jog.moved(by: 28 / pressed.edge)
        pressed.jog.countFromHere()
        pressed.wait(1)
        #expect(pressed.net == 2)
        pressed.slide(-8, in: 0.5)
        pressed.wait(0.5)
        #expect(pressed.net == 1)
    }

    @Test func aSlideThatNeverGotAnywhereIsOverWhenTheFingerLifts() {
        var thumb = Thumb()
        thumb.slide(3, in: 0.3)
        #expect(thumb.jog.step(at: thumb.time) == .wait(nil))
        thumb.lift()
        #expect(thumb.jog.step(at: thumb.time) == .over)
        #expect(thumb.presses.isEmpty)
    }

    /// Whatever goes wrong, a slide has an end.
    @Test func oneSlideHasACap() {
        var thumb = Thumb()
        for _ in 0..<6 {
            thumb.slide(100, in: 1)
            thumb.wait(1)
            thumb.slide(-100, in: 1)
            thumb.wait(1)
        }
        #expect(thumb.presses.count == Jog.most)
        #expect(thumb.jog.step(at: thumb.time) == .over)
        #expect(thumb.ticks.dropLast().allSatisfy { $0 == .detent })
        #expect(thumb.ticks.last == .limit)
        // The whole of either edge, one way, is never cut short.
        #expect(Jog.most > Int(103.6 / Jog.mmPerPress) + 1)
    }

    @Test func sensitivityMultipliesIt() {
        for (sensitivity, presses) in [(0.25, 1), (0.5, 2), (1, 4), (2, 8), (3, 12)] {
            var thumb = Thumb(sensitivity: sensitivity)
            thumb.slide(32, in: 1)
            thumb.wait(2)
            #expect(thumb.net == presses, "at \(sensitivity)")
        }
        // Even at the highest a finger that rests does not chatter.
        var thumb = Thumb(sensitivity: 3)
        thumb.slide(10, in: 0.5)
        thumb.wait(1)
        let before = thumb.presses.count
        for _ in 0..<20 {
            thumb.slide(0.51, in: 0.1)
            thumb.wait(0.15)
            thumb.slide(-0.51, in: 0.1)
            thumb.wait(0.15)
        }
        #expect(thumb.presses.count - before <= 1)
    }

    /// Fingers at random, and somebody who presses late.
    @Test func everySlideEndsWhereTheFingerLeftItUnlessItRanIntoTheCap() {
        var faults: [String] = [], pressed = 0
        for seed in 1...3000 {
            var random = RandomTouches.Generator(state: UInt64(seed) &* 104_729)
            let sensitivity = Double.random(in: KnurlSettings.Limits.sensitivity, using: &random)
            let lifts = Double.random(in: 0.1...3, using: &random)
            var jog = JogSlide(edgeMM: 103.6, sensitivity: sensitivity)
            var time = 0.0, along = 0.0, speed = 0.0, net = 0, made = 0, last = -Double.infinity
            var isLifted = false, isOver = false
            func fault(_ what: String) { faults.append("seed \(seed) at \(time): \(what)") }
            while !isOver, time < 6 {
                time += .random(in: 0.002...0.02, using: &random)
                if !isLifted {
                    if Int.random(in: 0..<20, using: &random) == 0 { speed = .random(in: -300...300, using: &random) * .random(in: 0...1, using: &random) }
                    along += speed * 0.01
                    jog.moved(by: speed * 0.01 / 103.6)
                    if time >= lifts {
                        isLifted = true
                        jog.lifted(at: time)
                    }
                }
                switch jog.step(at: time) {
                case let .press(forward):
                    if time < last + Jog.interval - 1e-9 { fault("pressed \(time - last) s after the last") }
                    if isLifted, time > lifts + 0.02 + ScrubSlide.patience { fault("pressed long after the finger had gone") }
                    last = time
                    made += 1
                    net += forward ? 1 : -1
                    _ = jog.pressed(forward: forward, at: time)
                    if jog.net != net { fault("says \(jog.net) and pressed \(net)") }
                case .wait: break
                case .over: isOver = true
                }
            }
            pressed += made
            if !isOver { fault("not over") }
            if made > Jog.most { fault("\(made) presses") }
            // What the finger asked for, give or take the slack at the line it rests on.
            let asked = along / (Jog.mmPerPress / sensitivity)
            if made < Jog.most, time < lifts + ScrubSlide.patience, abs(Double(net) - asked) > 0.5 + 0.51 / (Jog.mmPerPress / sensitivity) {
                fault("asked for \(asked), pressed \(net)")
            }
        }
        #expect(faults.isEmpty, "\(faults.count), such as \(faults.prefix(3))")
        #expect(pressed > 3000)
    }
}

// MARK: What a slide does

@Suite struct WhatASlideDoesInAnAppThatTakesSeekKeys {
    private let music: Player, safari: SeekKeys
    private let playing: PlayerReading

    init() throws {
        music = try #require(Player.all.first)
        safari = try keys("com.apple.Safari")
        playing = try #require(PlayerReading(position: 10, length: 100, isPlaying: true))
    }

    private func choose(front: String? = "com.apple.Safari", pinned: Player? = nil, allowed: Set<String> = ["com.apple.Safari"], video: Bool = true,
                        music answer: PlayerAnswer? = nil, heard: Bool = true) -> (choice: ScrubChoice, asked: Int) {
        var scene = ScrubScene(pinned: pinned?.id, front: front, running: answer == nil ? [] : [music.id], sounding: heard ? [music.id] : [])
        scene.pressable = allowed
        scene.showsVideo = video
        var asked = 0
        let choice = scene.choose { _ in
            asked += 1
            return answer ?? .silent
        }
        return (choice, asked)
    }

    /// The video is what the user looks at, and no player is asked anything for it.
    @Test func aVideoInFrontComesBeforeTheMusicBehindIt() {
        let (choice, asked) = choose(music: .reading(playing))
        #expect(choice == .press(safari))
        #expect(asked == 0)
    }

    @Test func anAppThatIsNotSwitchedOnIsLikeAnyOther() {
        #expect(choose(allowed: [], music: .reading(playing)).choice == .scrub(music, playing))
        #expect(choose(allowed: ["com.google.Chrome"], music: .reading(playing)).choice == .scrub(music, playing))
        #expect(choose(allowed: []).choice == .nothing)
    }

    /// Reading in a browser with music on: the slide is for the music.
    @Test func withNoVideoThereItIsForThePlayersBehind() {
        #expect(choose(video: false, music: .reading(playing)).choice == .scrub(music, playing))
        #expect(choose(video: false, music: .notAllowed).choice == .notConnected(music))
        #expect(choose(video: false).choice == .noVideo(safari))
        #expect(choose(video: false, music: .nothingLoaded).choice == .noVideo(safari))
    }

    @Test func aPinnedPlayerIsTheOnlyOneThatMoves() {
        #expect(choose(pinned: music, music: .reading(playing)).choice == .scrub(music, playing))
        #expect(choose(pinned: music).choice == .notOpen(music))
        #expect(choose(pinned: music, music: .silent).choice == .nothing)
    }

    @Test func onlyTheAppInFrontIsPressedIn() {
        #expect(choose(front: "com.apple.Notes").choice == .nothing)
        #expect(choose(front: nil).choice == .nothing)
        // An app that is not in the table has no keys, whatever a damaged settings file switches on.
        #expect(choose(front: "com.apple.Notes", allowed: ["com.apple.Notes"]).choice == .nothing)
    }

    /// Whoever asks without a word about seek keys gets what they always got.
    @Test func aSceneKnowsOfNoneUnlessItIsTold() {
        let scene = ScrubScene(front: "com.apple.Safari", running: [], sounding: [])
        #expect(scene.pressable.isEmpty && !scene.showsVideo)
        #expect(scene.choose { _ in .silent } == .nothing)
    }
}

// MARK: Settings

@Suite struct SeekKeySettings {
    @Test func noAppIsSwitchedOnToBeginWith() throws {
        #expect(KnurlSettings().seekKeyApps.isEmpty)
        let old = try JSONDecoder().decode(KnurlSettings.self, from: Data(#"{"bottomEdge":"playback"}"#.utf8))
        #expect(old.seekKeyApps.isEmpty)
    }

    @Test func theAppsThatAreSwitchedOnAreKept() throws {
        var settings = KnurlSettings()
        settings.seekKeyApps = ["com.apple.Safari", "company.thebrowser.dia"]
        #expect(try JSONDecoder().decode(KnurlSettings.self, from: JSONEncoder().encode(settings)) == settings)
    }

    /// A file that is damaged switches nothing on.
    @Test func damagedSettingsSwitchNothingOn() throws {
        for damaged in [#""com.apple.Safari""#, "7", "true", "null", #"[1,2]"#, #"["com.apple.Safari",7]"#, #"{"com.apple.Safari":true}"#] {
            let settings = try JSONDecoder().decode(KnurlSettings.self, from: Data(#"{"rightEdge":"playback","seekKeyApps":\#(damaged)}"#.utf8))
            #expect(settings.rightEdge == .playback)
            #expect(settings.seekKeyApps.isEmpty)
        }
    }
}
