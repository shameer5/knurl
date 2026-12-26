import AppKit
import Carbon.HIToolbox
import IOKit.pwr_mgt
import KnurlCore

/// What Knurl does with an app in front that moves its video by keys and says nothing of it to a script: it looks, it
/// steps the seek bar of a page that shows one, and it presses. `KeyScene` in KnurlCore says whether a step or a key
/// may go there. Behind a protocol so that the checks have a made-up one: a real page is stepped and a real key
/// pressed for a finger on the trackpad and for nothing else.
protocol SeekKeyboard {
    /// The process of the app with these keys, if it is in front.
    func process(of keys: SeekKeys) -> pid_t?
    /// Whether it keeps the display from going to sleep, as it does while a video plays in it.
    func showsVideo(_ keys: SeekKeys, in process: pid_t) -> Bool
    /// What speaks for or against moving a video in that process, as far as it can be told without asking the app.
    func glance(_ keys: SeekKeys, in process: pid_t, allowed: Set<String>) -> KeyScene
    /// Everything that speaks for or against a key in that process, as it is at this moment.
    func look(_ keys: SeekKeys, in process: pid_t, allowed: Set<String>) -> KeyScene
    func press(_ key: KeyCombo, in process: pid_t)
    /// The seek bar of the page in front in that process.
    func bar(in process: pid_t) -> PageBar.Sight
}

extension SeekKeys {
    /// The real one, but for the self-test.
    static var keyboard: SeekKeyboard = RealSeekKeyboard()

    /// The apps with seek keys that are on this Mac, in the table's order.
    static var installed: [SeekKeys] { all.filter { Apps.url(of: $0.id) != nil } }

    /// How old what an app said of its keyboard may be when the key goes out, in seconds. In between the router is asked
    /// whether the finger still wants that key, which took it a tenth of a thousandth of a second in the self-test on a
    /// MacBook Air (13-inch, M4). A router that is kept busy takes longer, up to half a second while a monitor does not
    /// say how bright it is, and then the app is asked again. No measurement of a real app: far more than the one and
    /// far less than the other.
    static let lookLasts = 0.05
}

struct RealSeekKeyboard: SeekKeyboard {
    func process(of keys: SeekKeys) -> pid_t? {
        NSWorkspace.shared.frontmostApplication.flatMap { $0.bundleIdentifier == keys.id ? $0.processIdentifier : nil }
    }

    func showsVideo(_ keys: SeekKeys, in process: pid_t) -> Bool {
        Self.holds(of: process).contains { keys.isVideo(hold: $0.kind, named: $0.name) }
    }

    /// With what a process keeps the Mac or its display from going to sleep. macOS says it to anyone, and asks
    /// neither the user nor the app.
    static func holds(of process: pid_t) -> [(kind: String, name: String)] {
        var list: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&list) == kIOReturnSuccess,
              let all = list?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return [] }
        return (all[NSNumber(value: process)] ?? []).compactMap { hold in
            guard let kind = hold[kIOPMAssertionTypeKey] as? String, let name = hold[kIOPMAssertionNameKey] as? String else { return nil }
            return (kind, name)
        }
    }

    func glance(_ keys: SeekKeys, in process: pid_t, allowed: Set<String>) -> KeyScene {
        let front = NSWorkspace.shared.frontmostApplication
        let held = CGEventSource.flagsState(.combinedSessionState).intersection([.maskCommand, .maskShift, .maskAlternate, .maskControl])
        return KeyScene(isLocked: Session.isLocked || !Session.isOnScreen,
                        front: front?.processIdentifier == process ? front?.bundleIdentifier : nil, allowed: allowed,
                        hasAccess: AXIsProcessTrusted(), secureInput: IsSecureEventInputEnabled(), modifierHeld: !held.isEmpty, focus: nil)
    }

    func look(_ keys: SeekKeys, in process: pid_t, allowed: Set<String>) -> KeyScene {
        // The app is asked only once nothing else speaks against a key. That may take it a moment, so the rest is
        // looked at again afterwards.
        let first = glance(keys, in: process, allowed: allowed)
        guard first.refusal(of: keys) == .unknown, let focus = Focus.read(in: process) else { return first }
        var scene = glance(keys, in: process, allowed: allowed)
        scene.focus = focus
        return scene
    }

    func bar(in process: pid_t) -> PageBar.Sight { PageBar.find(in: process) }

    /// Straight to the process that was looked at. A key that went the way of the keyboard's own would go to
    /// whatever has come to the front since.
    func press(_ key: KeyCombo, in process: pid_t) {
        for event in Self.events(for: key) { event.postToPid(process) }
    }

    /// The key going down and coming up again, with its own modifiers and none that somebody holds. macOS marks the
    /// arrow keys by itself.
    static func events(for key: KeyCombo) -> [CGEvent] {
        let source = CGEventSource(stateID: .privateState)
        return [true, false].compactMap { down in
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key.keyCode), keyDown: down)
            event?.flags.subtract([.maskCommand, .maskShift, .maskAlternate, .maskControl, .maskAlphaShift])
            event?.flags.formUnion(Actions.cgFlags(key.modifiers))
            return event
        }
    }
}

/// Questions to another app through Accessibility that have one deadline between them, so that an app that hangs
/// costs that long and no longer.
struct Questions {
    private let deadline: Double

    init(within seconds: Double) { deadline = ProcessInfo.processInfo.systemUptime + seconds }

    /// Gives the next question about a thing what is left of the time. False if nothing is.
    func isTime(for thing: AXUIElement) -> Bool {
        let left = deadline - ProcessInfo.processInfo.systemUptime
        guard left > 0 else { return false }
        AXUIElementSetMessagingTimeout(thing, Float(left))
        return true
    }

    /// One answer for each name, nil where the thing has no such thing. No answers at all if it did not say.
    func ask(_ thing: AXUIElement, _ names: [String]) -> [CFTypeRef?]? {
        var answers: CFArray?
        guard isTime(for: thing), AXUIElementCopyMultipleAttributeValues(thing, names as CFArray, [], &answers) == .success,
              let answers = answers as? [CFTypeRef], answers.count == names.count else { return nil }
        return answers
    }

    static func element(_ answer: CFTypeRef?) -> AXUIElement? {
        answer.flatMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil }
    }

    /// Whether an error means that the thing has no such thing, and not that nobody answered.
    static func isNone(_ error: AXError) -> Bool { ![.cannotComplete, .invalidUIElement, .apiDisabled, .failure].contains(error) }

    static func point(_ answer: CFTypeRef?) -> CGPoint? {
        guard let answer, CFGetTypeID(answer) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(answer as! AXValue, .cgPoint, &point) ? point : nil
    }

    static func size(_ answer: CFTypeRef?) -> CGSize? {
        guard let answer, CFGetTypeID(answer) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(answer as! AXValue, .cgSize, &size) ? size : nil
    }
}

extension Focus {
    /// How long an app gets to say what has the keyboard in it, in seconds and for all the questions together. A
    /// choice of feel, as for a player.
    private static let toAnswer = 0.5
    /// How far out it is followed. Pages say nothing of the many boxes that are there for looks alone.
    private static let deepest = 100

    /// Asks an app through Accessibility what has the keyboard in it. nil if it does not say, or not in time.
    ///
    /// The questions are what kind of thing it is and whether text can be put into it, what kinds of things are around
    /// it, what kind the first few things in it are, and the same of what the caret stands in. No name, no text, no value
    /// and no address is asked for.
    static func read(in process: pid_t) -> Focus? {
        let questions = Questions(within: toAnswer)
        func isTime(for thing: AXUIElement) -> Bool { questions.isTime(for: thing) }
        func ask(_ thing: AXUIElement, _ names: String...) -> [CFTypeRef?]? { questions.ask(thing, names) }
        func element(_ answer: CFTypeRef?) -> AXUIElement? { Questions.element(answer) }
        func kind(_ answers: [CFTypeRef?]?) -> Kind? {
            (answers?[0] as? String).map { Kind(role: $0, subrole: answers?[1] as? String) }
        }

        let app = AXUIElementCreateApplication(process)
        guard let first = ask(app, kAXRoleAttribute, kAXFocusedUIElementAttribute) else { return nil }
        guard let thing = element(first[1]) else {
            // Chromium describes no page until something that reads the screen has asked. Being asked for the app's own
            // role is enough for some versions. The others wait until the page itself is, and what is in the middle of
            // the window leads to it. The answer comes a moment later, so the next look finds it.
            if let window = element(ask(app, kAXFocusedWindowAttribute)?[0]), let place = ask(window, kAXPositionAttribute, kAXSizeAttribute),
               let corner = Questions.point(place[0]), let size = Questions.size(place[1]), isTime(for: app) {
                var middle: AXUIElement?
                AXUIElementCopyElementAtPosition(app, Float(corner.x + size.width / 2), Float(corner.y + size.height / 2), &middle)
                if let middle { _ = ask(middle, kAXRoleAttribute) }
            }
            return nil
        }
        let answers = ask(thing, kAXRoleAttribute, kAXSubroleAttribute, kAXParentAttribute, "AXEditableAncestor")
        guard let answers, let own = kind(answers) else { return nil }

        var around: [Kind] = [], next = element(answers[2])
        while let outer = next, (around.last ?? own).role != kAXWindowRole, around.count < deepest {
            let answers = ask(outer, kAXRoleAttribute, kAXSubroleAttribute, kAXParentAttribute)
            guard let answers, let kind = kind(answers) else { return nil }
            around.append(kind)
            next = element(answers[2])
        }

        func isNone(_ error: AXError) -> Bool { Questions.isNone(error) }
        var children: CFArray?
        guard isTime(for: thing) else { return nil }
        let error = AXUIElementCopyAttributeValues(thing, kAXChildrenAttribute as CFString, 0, 8, &children)
        guard error == .success || isNone(error) else { return nil }
        var inside: [Kind] = []
        for child in children as? [AXUIElement] ?? [] {
            guard let kind = kind(ask(child, kAXRoleAttribute, kAXSubroleAttribute)) else { return nil }
            inside.append(kind)
        }

        /// Whether something could be typed into a thing. nil if nobody answered. Safari says that the value of whatever
        /// is being written may be set, Chrome that the selection in it may be, and both name what it is a part of. The
        /// value of a slider may be set as well, and in Safari that of a switch.
        func isWritten(_ thing: AXUIElement, _ kind: Kind, in editable: CFTypeRef?) -> Bool? {
            var isWritten = element(editable) != nil || KeyScene.text.contains(kind.role)
            for name in [kAXValueAttribute, kAXSelectedTextRangeAttribute] where name != kAXValueAttribute || !["AXSlider", "AXCheckBox"].contains(kind.role) {
                var mayBeSet: DarwinBoolean = false
                guard isTime(for: thing) else { return nil }
                let error = AXUIElementIsAttributeSettable(thing, name as CFString, &mayBeSet)
                guard error == .success || isNone(error) else { return nil }
                isWritten = isWritten || error == .success && mayBeSet.boolValue
            }
            return isWritten
        }
        guard var takesText = isWritten(thing, own, in: answers[3]) else { return nil }
        // While a field shows suggestions, Chrome and Firefox say that the one marked has the keyboard. The caret stays in
        // the field, and that is what an arrow key would move.
        var caret: CFTypeRef?
        guard isTime(for: thing) else { return nil }
        let found = AXUIElementCopyAttributeValue(thing, kAXSelectedTextMarkerRangeAttribute as CFString, &caret)
        guard found == .success || isNone(found) else { return nil }
        if let caret, CFGetTypeID(caret) == AXTextMarkerRangeGetTypeID() {
            var place: CFTypeRef?
            guard isTime(for: thing) else { return nil }
            AXUIElementCopyParameterizedAttributeValue(thing, kAXUIElementForTextMarkerParameterizedAttribute as CFString,
                                                       AXTextMarkerRangeCopyStartMarker(caret as! AXTextMarkerRange), &place)
            guard let place = element(place), let answers = ask(place, kAXRoleAttribute, kAXSubroleAttribute, "AXEditableAncestor"),
                  let kind = kind(answers), let isInText = isWritten(place, kind, in: answers[2]) else { return nil }
            takesText = takesText || isInText
        }
        // Last, since the keyboard may have gone elsewhere while all this was asked.
        guard let focused = ask(thing, kAXFocusedAttribute) else { return nil }
        return Focus(kind: own, isFocused: focused[0] as? Bool ?? false, takesText: takesText, around: around, inside: inside)
    }
}
