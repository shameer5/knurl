#if DEBUG
import AppKit
import IOKit.pwr_mgt
import KnurlCore
import os

/// A thing on a page that does not exist. It lives in the self-test's own process, in no window, and the self-test
/// asks this very process about it through Accessibility. So the code that asks is the real one and no other app
/// hears of it.
private final class MadeUpThing: NSAccessibilityElement {
    var isFocused = true
    /// What may be set in something that is being written: its value, as Safari says, or the selection, as Chrome does.
    var settable: Selector?
    var editableAncestor: MadeUpThing?
    /// What the caret of its page stands in, if there is one.
    var caret: MadeUpThing?
    /// How long it takes to say of one thing whether that may be set.
    var delay = 0.0

    init(_ role: String, _ subrole: String? = nil, _ children: [MadeUpThing] = []) {
        super.init()
        setAccessibilityRole(NSAccessibility.Role(rawValue: role))
        if let subrole { setAccessibilitySubrole(NSAccessibility.Subrole(rawValue: subrole)) }
        setAccessibilityChildren(children)
        for child in children { child.setAccessibilityParent(self) }
    }

    /// The first thing of a kind in it.
    func first(_ role: String) -> MadeUpThing? {
        if accessibilityRole()?.rawValue == role { return self }
        return (accessibilityChildren() as? [MadeUpThing] ?? []).lazy.compactMap { $0.first(role) }.first
    }

    override func isAccessibilityFocused() -> Bool { isFocused }
    override func isAccessibilitySelectorAllowed(_ selector: Selector) -> Bool {
        guard [#selector(setAccessibilityValue(_:)), #selector(setAccessibilitySelectedTextRange(_:))].contains(selector) else {
            return super.isAccessibilitySelectorAllowed(selector)
        }
        Thread.sleep(forTimeInterval: delay)
        return selector == settable
    }
    // The old way in, which is the only one for a word that is the browsers' own and not macOS's.
    @available(macOS, deprecated: 10.10)
    override func accessibilityAttributeNames() -> [NSAccessibility.Attribute] {
        super.accessibilityAttributeNames() + (editableAncestor == nil ? [] : [NSAccessibility.Attribute(rawValue: "AXEditableAncestor")])
            + (caret == nil ? [] : [NSAccessibility.Attribute(rawValue: kAXSelectedTextMarkerRangeAttribute)])
    }
    @available(macOS, deprecated: 10.10)
    override func accessibilityAttributeValue(_ attribute: NSAccessibility.Attribute) -> Any? {
        switch attribute.rawValue {
        case "AXEditableAncestor": return editableAncestor
        case kAXSelectedTextMarkerRangeAttribute where caret != nil:
            let marker = AXTextMarkerCreate(nil, [1], 1)
            return AXTextMarkerRangeCreate(nil, marker, marker)
        default: return super.accessibilityAttributeValue(attribute)
        }
    }
    @available(macOS, deprecated: 10.10)
    override func accessibilityParameterizedAttributeNames() -> [NSAccessibility.ParameterizedAttribute] {
        super.accessibilityParameterizedAttributeNames() + (caret == nil ? [] : [.init(rawValue: kAXUIElementForTextMarkerParameterizedAttribute)])
    }
    @available(macOS, deprecated: 10.10)
    override func accessibilityAttributeValue(_ attribute: NSAccessibility.ParameterizedAttribute, forParameter parameter: Any?) -> Any? {
        attribute.rawValue == kAXUIElementForTextMarkerParameterizedAttribute ? caret : super.accessibilityAttributeValue(attribute, forParameter: parameter)
    }
}

/// An app that does not exist, with a video in it. It notes down the keys it is given, and none is pressed anywhere.
private final class MadeUpKeyboard: SeekKeyboard {
    struct State {
        var isInFront = true, showsVideo = true, isLocked = false, secureInput = false
        /// What has the keyboard, by how often it was asked before.
        var focus: (Int) -> Focus? = { _ in MadeUpKeyboard.player }
        /// How long it takes to say so.
        var delay = 0.0
        /// How often it was asked for a video, and for what has the keyboard.
        var lists = 0, looks = 0
        var keys: [(key: String, time: Double)] = []
        var pressed: String { keys.map(\.key).joined() }
        /// When it last said what has the keyboard, and how long after that each key came.
        var lookedAt = 0.0, sinceLook: [Double] = []
    }
    let state = OSAllocatedUnfairLock(uncheckedState: State())

    /// A player on a page, and a text field in its place.
    static let player = Focus(kind: .init(role: "AXGroup"), isFocused: true, takesText: false,
                              around: [.init(role: "AXWebArea"), .init(role: "AXWindow")], inside: [.init(role: "AXButton")])
    static var text: Focus { var text = player; text.kind = .init(role: "AXTextField"); return text }

    func process(of keys: SeekKeys) -> pid_t? { state.withLock { $0.isInFront ? 1 : nil } }
    func showsVideo(_ keys: SeekKeys, in process: pid_t) -> Bool { state.withLock { $0.lists += 1; return $0.showsVideo } }
    func look(_ keys: SeekKeys, in process: pid_t, allowed: Set<String>) -> KeyScene {
        Thread.sleep(forTimeInterval: state.withLock { $0.delay })
        return state.withLockUnchecked {
            $0.looks += 1
            $0.lookedAt = ProcessInfo.processInfo.systemUptime
            return KeyScene(isLocked: $0.isLocked, front: $0.isInFront ? keys.id : nil, allowed: allowed, hasAccess: true, secureInput: $0.secureInput,
                            modifierHeld: false, focus: $0.focus($0.looks - 1))
        }
    }
    func press(_ key: KeyCombo, in process: pid_t) {
        state.withLock {
            let now = ProcessInfo.processInfo.systemUptime
            $0.keys.append((key.label, now))
            $0.sinceLook.append(now - $0.lookedAt)
        }
    }
}

extension SelfTest {
    /// Whole slides over a video, from the recognizer's events to the keys, with a made-up app and a made-up keyboard.
    static func seekKeySlideChecks(_ check: (String, Bool, String) -> Void) {
        guard let safari = SeekKeys.all.first else { return }
        let real = (SeekKeys.keyboard, Players.look, Players.front)
        var settings = KnurlSettings()
        (settings.showHUD, settings.haptics, settings.bottomEdge, settings.seekKeyApps) = (false, false, .playback, [safari.id])
        Players.front = { safari.id }
        Players.look = { pinned, front in ScrubScene(pinned: pinned, front: front, running: [], sounding: []) }
        defer {
            GestureRouter.shared.apply(KnurlSettings())
            (SeekKeys.keyboard, Players.look, Players.front) = real
        }
        let mm = 1 / (MultitouchBridge.shared.slideGeometry.widthMM * EngineConfig().usableSpan)

        /// A slide that goes so many millimetres in each frame, and what came of it: the keys, how often the app was
        /// asked, and what the overlay would have said if there was no key.
        func slide(_ frames: [Double], every pause: Double = 0.01, over state: MadeUpKeyboard.State = .init(), rightAfterAnother: Bool = false,
                   midway: ((MadeUpKeyboard) -> Void)? = nil) -> (state: MadeUpKeyboard.State, note: String?) {
            let keyboard = MadeUpKeyboard()
            keyboard.state.withLockUnchecked { $0 = state }
            SeekKeys.keyboard = keyboard
            if !rightAfterAnother { Players.queue.sync { Players.video = VideoMemory() } }
            GestureRouter.shared.apply(settings)
            let line = Log.store.lines.last?.id ?? -1
            GestureRouter.shared.handle([.slideBegan(.bottom, position: 0.2)])
            for (frame, move) in frames.enumerated() {
                Thread.sleep(forTimeInterval: pause)
                if frame == frames.count / 2 { midway?(keyboard) }
                GestureRouter.shared.handle([.slideChanged(.bottom, delta: move * mm, position: 0.2)])
            }
            GestureRouter.shared.handle([.slideEnded(.bottom)])
            GestureRouter.shared.flush()
            Players.queue.sync {}
            GestureRouter.shared.flush()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            let why = "slide → playback position: "
            let note = Log.store.lines.last { $0.id > line && $0.message.contains(why) }?.message.components(separatedBy: why).last
            return (keyboard.state.withLockUnchecked { $0 }, note)
        }
        func gaps(_ state: MadeUpKeyboard.State) -> [Double] { zip(state.keys.dropFirst(), state.keys).map { $0.time - $1.time } }

        let quiet = Log.store.lines.last?.id ?? -1
        let there = Array(repeating: 0.5, count: 40), back = Array(repeating: -0.5, count: 40)
        let toAndFro = slide(there + back).state
        check("a slide over a video in the app in front presses that app's own keys, one for every 8 mm, there and back",
              toAndFro.pressed == "→→←←", toAndFro.pressed)
        let flick = slide([32]).state
        check("a flick presses what it owes after the finger has gone, never faster than ten a second",
              flick.pressed == "→→→→" && gaps(flick).allSatisfy { $0 >= Jog.interval - 0.001 }, "\(flick.pressed), " + gaps(flick).map { String(format: "%.0f ms", $0 * 1000) }.joined(separator: ", "))
        check("the app is asked what has the keyboard as the slide begins, and again for every key", flick.looks == 5 && slide([0]).state.looks == 1, "\(flick.looks) times")

        var state = MadeUpKeyboard.State()
        var wrongly: [String] = []
        /// Behind a lock screen the overlay says no more than that there is nothing.
        func said(_ note: String) -> String { Session.isLocked ? "Nothing to scrub" : note }
        func expect(_ what: String, _ keys: String, _ note: String?, _ got: (state: MadeUpKeyboard.State, note: String?)) {
            if got.state.pressed != keys || got.note != note.map(said) { wrongly.append("\(what): \(got.state.pressed) \(got.note ?? "")") }
        }
        state.focus = { _ in MadeUpKeyboard.text }
        expect("a text field", "", "A text field has the keyboard", slide([32], over: state))
        state.focus = { $0 == 2 ? MadeUpKeyboard.text : MadeUpKeyboard.player }
        expect("a text field after the first key", "→", "A text field has the keyboard", slide([32], over: state))
        state.focus = { $0 < 3 ? nil : MadeUpKeyboard.player }
        expect("one that needs a moment to say", "→→→→", nil, slide([32], over: state))
        state.focus = { _ in nil }
        expect("one that never says", "", "Can't tell what has the keyboard", slide([32], over: state))
        state = .init(isLocked: true)
        expect("a locked Mac", "", "Nothing to scrub", slide([32], over: state))
        state = .init(secureInput: true)
        expect("secure input", "", "Secure keyboard entry is on", slide([32], over: state))
        expect("another app in front midway", "→", "the app is not in front any more", slide(there, every: 0.02) { $0.state.withLock { $0.isInFront = false } })
        expect("switched off midway", "→", "Nothing to scrub", slide(there, every: 0.02) { _ in
            var off = settings
            off.seekKeyApps = []
            GestureRouter.shared.apply(off)
        })
        expect("Knurl switched off midway", "→", "Nothing to scrub", slide(there, every: 0.02) { _ in
            var off = settings
            off.enabled = false
            GestureRouter.shared.apply(off)
        })
        for (what, change) in [("the edge given another job under the finger", { $0.bottomEdge = .volume }),
                               ("a player picked under the finger", { $0.playbackPlayer = Player.all[0].id })] as [(String, (inout KnurlSettings) -> Void)] {
            expect(what, "→", "Nothing to scrub", slide(there, every: 0.02) { _ in
                var other = settings
                change(&other)
                GestureRouter.shared.apply(other)
            })
        }
        state = .init(delay: 0.4)
        expect("a finger that turned back while the app was asked", "", nil, slide([6, -6], every: 0.3, over: state))
        // The first answer comes after 0.4 s and the one for the first key after 0.8 s. The switch goes off in between.
        expect("switched off while the app was asked", "", "Nothing to scrub", slide([32, 0, 0], every: 0.3, over: state) { _ in
            var off = settings
            off.seekKeyApps = []
            GestureRouter.shared.apply(off)
        })
        state = .init(isInFront: false)
        expect("another app in front by the time it is asked", "", "Nothing to scrub", slide([32], over: state))
        check("no key where it does not belong, and the overlay says why", wrongly.isEmpty, wrongly.joined(separator: "; "))

        // Between the look at the app and its key the router is asked whether the finger still wants that key. A monitor
        // that is slow to say how bright it is keeps the router busy for a while, and what happens in that while counts.
        var late: [String] = []
        for (what, change) in [("the Mac was locked", { $0.isLocked = true }), ("another app came to the front", { $0.isInFront = false })]
            as [(String, (inout MadeUpKeyboard.State) -> Void)] {
            // The answer for the first key comes after 0.4 s. The router is busy from 0.3 s to 0.6 s, and then it has happened.
            let held = slide([32, 0, 0], every: 0.15, over: .init(delay: 0.2)) { keyboard in
                GestureRouter.shared.hold(for: 0.3) { keyboard.state.withLockUnchecked(change) }
            }
            if !held.state.pressed.isEmpty { late.append("\(what), and then: \(held.state.pressed)") }
        }
        let ordinary = (toAndFro.sinceLook + flick.sinceLook).max() ?? 0
        check("a key goes out on what its app has just said, and never on what it said before the router was kept busy",
              late.isEmpty && ordinary < SeekKeys.lookLasts, (late + [String(format: "ordinarily within %.2f ms of the look", ordinary * 1000)]).joined(separator: "; "))

        state = .init(showsVideo: false)
        let still = slide([32], over: state)
        check("with no video playing the app is not asked what has the keyboard", still.state.pressed.isEmpty && still.state.looks == 0 && still.note == said("No playing video found"),
              still.note ?? "")
        _ = slide([6])
        let jumping = slide([6], over: state, rightAfterAnother: true)
        check("a video that was moved a moment ago is taken to be playing still", jumping.state.pressed == "→", jumping.note ?? "")
        settings.sensitivity = 2
        let sensitive = slide(there).state.pressed
        settings.sensitivity = 1
        check("sensitivity makes a slide press more often", sensitive == "→→→→→", sensitive)
        settings.seekKeyApps = Set(SeekKeys.all.map(\.id)).subtracting([safari.id])
        let off = slide([32])
        settings.seekKeyApps = [safari.id]
        settings.playbackPlayer = Player.all[0].id
        let pinned = slide([32])
        check("one that is not switched on is not even looked at, and none is while a player is pinned",
              [off, pinned].allSatisfy { $0.state.pressed.isEmpty && $0.state.looks + $0.state.lists == 0 } && off.note == "Nothing to scrub", "\(off.note ?? ""), \(pinned.note ?? "")")
        // Settings shows Automatic for a pinned player that has left this Mac, and so does the look at the players.
        let look = Players.look
        Players.look = { _, front in look(nil, front) }
        let gone = slide([32]).state.pressed
        Players.look = look
        check("a pinned player that has left this Mac does not keep the keys from the app in front", gone == "→→→→", gone)
        let telling = Log.store.lines.filter { line in line.id > quiet && [safari.id, Apps.name(of: safari.id) ?? safari.id].contains(where: line.message.contains) }
        check("the log says what a slide pressed, and not in which app", telling.isEmpty && Log.store.lines.contains { $0.id > quiet && $0.message.contains("→, ") },
              telling.first?.message ?? "")
    }

    /// The seek keys, without an app and without a key.
    static func seekKeyChecks(_ check: (String, Bool, String) -> Void) {
        // macOS answers about an app only once that has finished launching.
        NSApplication.shared.finishLaunching()
        let me = ProcessInfo.processInfo.processIdentifier
        let before = NSApp.accessibilityApplicationFocusedUIElement()
        defer { NSApp.setAccessibilityApplicationFocusedUIElement(before) }
        guard let safari = SeekKeys.all.first else { return }
        // Behind a lock screen every app says that it has no such thing. Seen on macOS 26.5.2.
        let canAsk = AXIsProcessTrusted() && !Session.isLocked

        /// What the guard makes of a window of Safari's in which `focused` has the keyboard.
        func verdict(_ focused: (MadeUpThing) -> MadeUpThing?, on page: MadeUpThing...) -> String {
            let window = MadeUpThing("AXWindow", "AXStandardWindow", [MadeUpThing("AXSplitGroup", nil, [MadeUpThing("AXTabGroup", nil, page)])])
            window.setAccessibilityParent(NSApp)
            NSApp.setAccessibilityApplicationFocusedUIElement(focused(window))
            let scene = KeyScene(isLocked: false, front: safari.id, allowed: [safari.id], hasAccess: true, secureInput: false, modifierHeld: false,
                                 focus: Focus.read(in: me))
            return scene.refusal(of: safari).map { "\($0)" } ?? "a key"
        }
        func thing(_ role: String, _ subrole: String? = nil, _ inside: MadeUpThing...) -> MadeUpThing { MadeUpThing(role, subrole, inside) }
        func video() -> MadeUpThing { thing("AXGroup", nil, thing("AXGroup"), thing("AXButton"), thing("AXSlider")) }
        func editable(_ thing: MadeUpThing, by settable: Selector = #selector(NSAccessibilityElement.setAccessibilityValue(_:))) -> MadeUpThing {
            thing.settable = settable
            return thing
        }
        func hidden(_ thing: MadeUpThing) -> MadeUpThing { thing.isFocused = false; return thing }
        /// The nth thing directly on the page.
        func child(_ n: Int) -> (MadeUpThing) -> MadeUpThing? { { ($0.first("AXWebArea")?.accessibilityChildren() as? [MadeUpThing])?[n] } }

        var odd: [String] = []
        func expect(_ wanted: String, _ what: String, _ got: @autoclosure () -> String) {
            guard canAsk else { return }
            let got = got()
            if got != wanted { odd.append("\(what): \(got), not \(wanted)") }
        }
        expect("a key", "a player", verdict(child(0), on: thing("AXWebArea", nil, video())))
        expect("a key", "a player's button", verdict({ $0.first("AXButton") }, on: thing("AXWebArea", nil, video())))
        expect("elsewhere", "a player's slider", verdict({ $0.first("AXSlider") }, on: thing("AXWebArea", nil, video())))
        expect("a key", "the page", verdict({ $0.first("AXWebArea") }, on: thing("AXWebArea", nil, video(), thing("AXTextField"))))
        expect("a key", "a bare video", verdict(child(0), on: thing("AXWebArea", nil, thing("AXGroup", "AXVideo"))))
        expect("a key", "a player in a frame", verdict({ $0.first("AXScrollArea")?.first("AXGroup") },
                                                       on: thing("AXWebArea", nil, thing("AXScrollArea", nil, thing("AXWebArea", nil, video())))))
        expect("unknown", "a frame's page", verdict({ $0.first("AXScrollArea")?.first("AXWebArea") },
                                                    on: thing("AXWebArea", nil, thing("AXScrollArea", nil, thing("AXWebArea", nil, video())))))
        expect("unknown", "a frame that is not read yet", verdict(child(0), on: thing("AXWebArea", nil, thing("AXGroup"))))
        expect("text", "a text field", verdict({ $0.first("AXTextField") }, on: thing("AXWebArea", nil, thing("AXTextField"), video())))
        expect("text", "the address", verdict({ $0.first("AXTextField") }, on: thing("AXToolbar", nil, thing("AXTextField")), thing("AXWebArea", nil, video())))
        expect("elsewhere", "a button of the browser's", verdict({ $0.first("AXToolbar")?.first("AXButton") },
                                                                 on: thing("AXToolbar", nil, thing("AXButton")), thing("AXWebArea", nil, video())))
        expect("text", "a page that is being written", verdict({ $0.first("AXWebArea") }, on: editable(thing("AXWebArea", nil, thing("AXGroup")))))
        expect("text", "a group that is being written", verdict(child(0), on: thing("AXWebArea", nil, editable(video()))))
        expect("text", "one of which only the selection may be set",
               verdict(child(0), on: thing("AXWebArea", nil, editable(video(), by: #selector(NSAccessibilityElement.setAccessibilitySelectedTextRange(_:))))))
        let written = thing("AXGroup"), button = thing("AXButton")
        button.editableAncestor = written
        expect("text", "a button in what is being written", verdict(child(1), on: thing("AXWebArea", nil, written, button)))
        // Chrome and Firefox say that the suggestion marked in a list has the keyboard. The caret is in the field above.
        func withCaret(in place: MadeUpThing, _ thing: MadeUpThing) -> MadeUpThing { thing.caret = place; return thing }
        let words = thing("AXStaticText"), comment = thing("AXStaticText"), nameless = thing("AXGroup")
        comment.editableAncestor = written
        nameless.setAccessibilityRole(nil)
        for (what, place, wanted) in [("a field", thing("AXTextArea"), "text"), ("a comment", comment, "text"), ("words on the page", words, "a key"),
                                      ("something that does not say what it is", nameless, "unknown")] {
            expect(wanted, "a group with the caret in \(what)", verdict(child(1), on: thing("AXWebArea", nil, place, withCaret(in: place, video()))))
        }
        expect("elsewhere", "a slider whose value may be set", verdict(child(0), on: thing("AXWebArea", nil, editable(thing("AXSlider")))))
        expect("a key", "a switch whose value may be set", verdict(child(0), on: thing("AXWebArea", nil, editable(thing("AXCheckBox", "AXSwitch")))))
        expect("unknown", "what stands in for a thing that is hidden", verdict(child(0), on: thing("AXWebArea", nil, hidden(video()))))
        expect("application", "an application", verdict(child(0), on: thing("AXWebArea", nil, thing("AXGroup", "AXWebApplication", video()))))
        expect("application", "one with an application eighth in it", verdict(child(0), on: thing("AXWebArea", nil,
            MadeUpThing("AXGroup", nil, (1...7).map { _ in thing("AXButton") } + [thing("AXGroup", "AXWebApplication")]))))
        expect("elsewhere", "a cell of a table", verdict({ $0.first("AXCell")?.first("AXGroup") },
                                                         on: thing("AXWebArea", nil, thing("AXTable", nil, thing("AXRow", nil, thing("AXCell", nil, video()))))))
        expect("unknown", "nothing", verdict({ _ in nil }, on: thing("AXWebArea", nil, video())))
        var deep = video()
        for _ in 0..<150 { deep = thing("AXGroup", nil, deep) }
        expect("unknown", "a thing with no end around it", verdict({ window in
            var at = window.first("AXWebArea")
            while let next = (at?.accessibilityChildren() as? [MadeUpThing])?.first(where: { $0.accessibilityRole() == .group }) { at = next }
            return at?.accessibilityParent() as? MadeUpThing
        }, on: thing("AXWebArea", nil, deep)))
        if canAsk {
            check("what has the keyboard is read from a page as macOS tells it, and only a player and the page itself get a key", odd.isEmpty, odd.joined(separator: "; "))
            // Four questions of 0.24 s: two about what has the keyboard, two about what the caret stands in.
            let slow = video(), below = thing("AXStaticText"), asked = ProcessInfo.processInfo.systemUptime
            (slow.delay, below.delay) = (0.24, 0.24)
            let said = verdict(child(1), on: thing("AXWebArea", nil, below, withCaret(in: below, slow)))
            let took = ProcessInfo.processInfo.systemUptime - asked
            check("an app has half a second for all the questions about its keyboard together", said == "unknown" && took < 0.85, "\(said) after \(took) s")
        } else {
            print("SKIP  what has the keyboard on a page: " + (Session.isLocked ? "with the Mac locked no app says it" : "no Accessibility access"))
        }

        // From an empty list, as for the players: an app that came to this Mac while Knurl was running has to turn up.
        let list = PlayerList([])
        list.refresh()
        let patience = Date().addingTimeInterval(3)
        while list.takingKeys.isEmpty, Date() < patience { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        check("Settings lists the apps on this Mac that take seek keys, each once and none switched on",
              list.takingKeys.contains(safari) && list.takingKeys == SeekKeys.all.filter { Apps.url(of: $0.id) != nil } && KnurlSettings().seekKeyApps.isEmpty,
              "\(list.takingKeys.count)")

        // The self-test is behind whatever app is in front. With this page in it a key would be right, were it in front.
        NSApp.setAccessibilityApplicationFocusedUIElement(MadeUpThing("AXWindow", nil, [thing("AXWebArea", nil, video())]).first("AXGroup"))
        let behind = RealSeekKeyboard().look(safari, in: me, allowed: [safari.id])
        check("an app that is not in front is asked nothing and gets no key", behind.focus == nil && behind.front == nil && [.notInFront, .locked].contains(behind.refusal(of: safari)),
              "\(behind)")

        // The events are made and looked at. Nothing here sends one.
        func isPlain(_ events: [CGEvent], _ key: Int64, holding: CGEventFlags) -> Bool {
            events.map(\.type) == [.keyDown, .keyUp] && events.allSatisfy {
                $0.getIntegerValueField(.keyboardEventKeycode) == key && $0.getIntegerValueField(.keyboardEventAutorepeat) == 0
                    && $0.flags.intersection([.maskCommand, .maskShift, .maskAlternate, .maskControl, .maskAlphaShift]) == holding
            }
        }
        let shifted = KeyCombo(keyCode: 124, modifiers: NSEvent.ModifierFlags([.command, .shift]).rawValue, label: "⇧⌘→")
        check("a seek key goes down once and comes up again, with its own modifiers and nobody else's",
              SeekKeys.all.allSatisfy { isPlain(RealSeekKeyboard.events(for: $0.back), 123, holding: []) && isPlain(RealSeekKeyboard.events(for: $0.forward), 124, holding: []) }
                  && isPlain(RealSeekKeyboard.events(for: shifted), 124, holding: [.maskCommand, .maskShift]), "")

        // A hold that keeps the Mac from falling asleep for as long as this takes, and has nothing to do with its display.
        let name = "com.shameer.knurl.selftest \(UInt32.random(in: 0...UInt32.max))"
        var hold = IOPMAssertionID(0)
        let made = IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleSystemSleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), name as CFString, &hold)
        let held = RealSeekKeyboard.holds(of: me), others = RealSeekKeyboard.holds(of: getppid())
        if made == kIOReturnSuccess { IOPMAssertionRelease(hold) }
        check("macOS says what keeps the Mac or its display from going to sleep, and for whom",
              made == kIOReturnSuccess && held.contains { $0.kind == kIOPMAssertPreventUserIdleSystemSleep && $0.name == name }
                  && !others.contains { $0.name == name } && !RealSeekKeyboard.holds(of: me).contains { $0.name == name } && !RealSeekKeyboard().showsVideo(safari, in: me),
              "\(held.count) held")
    }
}
#endif
