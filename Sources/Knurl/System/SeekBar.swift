import AppKit
import KnurlCore

/// The seek bar of the page in front in a browser, found through Accessibility: something to ask where the video is,
/// and to step. `SeekBar` in KnurlCore says which slider is one and what its words mean, and `SteppedSlide` what to
/// do with it.
struct PageBar {
    /// What an app shows of a seek bar.
    enum Sight {
        /// And what it said when it was found.
        case bar(PageBar, SeekBar.Said)
        /// Its page shows no slider that says two times.
        case nothing
        /// It does not say what is on its page, or not yet: some browsers describe a page only once they are asked.
        case unread
    }

    /// What the bar says of itself now. nil if it is gone or does not answer in time: `isLate` tells which.
    let said: () -> SeekBar.Said?
    /// One step forward or back, as a screen reader asks for it. False if the browser did not take it, or not in
    /// time, and then it may still arrive.
    let step: (_ forward: Bool) -> Bool
    /// Whether the page that it was found on is still the one in front: no other tab, and no other window of the
    /// same app. False too if the app does not say so in time.
    let isInFront: () -> Bool
}

extension PageBar {
    /// How long an app gets to say what sliders its page shows, in seconds and for all the questions together, as for
    /// what has the keyboard. And how long a bar that was found gets for one answer or one step.
    private static let toAnswer = 0.5, toSay = 0.25
    /// How long a browser that has not described its page yet is asked again, in seconds. After that the keys do it.
    static let patience = 0.5

    /// Whether a question or a step that came to nothing was asked so long ago that its time ran out. A bar that is
    /// gone says so at once, and a browser that is busy says nothing for as long as it gets.
    static func isLate(since asked: Double) -> Bool { ProcessInfo.processInfo.systemUptime - asked >= toSay * 0.9 }
    /// How far out a page is looked for around a thing.
    private static let deepest = 100
    /// The most controls that a page is asked for. YouTube's showed 28.
    /// ponytail: a seek bar behind more visible controls than this is not found, and the keys do it. Ask for more if
    /// such a page turns up.
    private static let most = 96

    /// Asks an app through Accessibility for the seek bar of the page in front.
    ///
    /// The questions are what kind of thing the app is, what kind has the keyboard in it and what kinds are around
    /// that, out to its page. Where that leads to no page, the same of what is in the middle of the window. Then the
    /// page is asked for the controls that can be seen on it, each of them for its kind, and each slider among them
    /// for where it stands, between what ends, how wide it is, and its own words for where it stands. Of those words
    /// only the digits are read. No name, no title, no address and nothing that is written on the page is asked for.
    /// Nothing of it is written down or logged.
    ///
    /// The bar that comes of it can say whether its page is still the one in front, by the first of these questions
    /// asked again.
    static func find(in process: pid_t) -> Sight {
        let questions = Questions(within: toAnswer)
        guard let page = page(in: process, asking: questions) else { return .unread }
        return bar(on: page, asking: questions) { self.page(in: process, asking: Questions(within: toSay)).map { CFEqual($0, page) } ?? false }
    }

    #if DEBUG
    /// What every slider that can be seen on the page in front says of itself. nil if the app does not say what is on
    /// its page. For the developer tool that prints it.
    static func sliders(in process: pid_t) -> [SeekBar.Said]? {
        let questions = Questions(within: toAnswer)
        return page(in: process, asking: questions).flatMap { sliders(on: $0, asking: questions) }?.map(\.said)
    }
    #endif

    /// What an app shows at a place on the screen. The self-test puts a thing of its own there, since nothing that it
    /// makes up is on any screen.
    static var thingAt: (AXUIElement, Float, Float) -> AXUIElement? = { app, x, y in
        var thing: AXUIElement?
        AXUIElementCopyElementAtPosition(app, x, y, &thing)
        return thing
    }

    /// The page in front in an app, if it says which that is.
    private static func page(in process: pid_t, asking questions: Questions) -> AXUIElement? {
        let app = AXUIElementCreateApplication(process)
        // Chromium describes no page until something that reads the screen has asked. In some versions what does it is
        // the app being asked what kind of thing it is, which the look before a key asks first. The page is looked for
        // before that look, and a paused video gets no key at all, so the app is asked here too.
        guard let first = questions.ask(app, [kAXRoleAttribute, kAXFocusedUIElementAttribute, kAXFocusedWindowAttribute]) else { return nil }
        /// The outermost page that a thing is in or is. A player in a frame has a page of its own, and a search of the
        /// page around it finds what is in the frame too.
        func page(around thing: AXUIElement) -> AXUIElement? {
            var page: AXUIElement?, next: AXUIElement? = thing
            for _ in 0..<deepest {
                guard let at = next, let answers = questions.ask(at, [kAXRoleAttribute, kAXParentAttribute]), let kind = answers[0] as? String,
                      kind != kAXWindowRole, kind != kAXApplicationRole else { break }
                if kind == "AXWebArea" { page = at }
                next = Questions.element(answers[1])
            }
            return page
        }
        if let page = Questions.element(first[1]).flatMap(page(around:)) { return page }
        // The address field may have the keyboard, or nothing may say that it does. What is in the middle of the window
        // leads to its page then. And a browser that describes no page until it is asked has been asked by this.
        guard let window = Questions.element(first[2]), let place = questions.ask(window, [kAXPositionAttribute, kAXSizeAttribute]),
              let corner = Questions.point(place[0]), let size = Questions.size(place[1]), questions.isTime(for: app) else { return nil }
        return thingAt(app, Float(corner.x + size.width / 2), Float(corner.y + size.height / 2)).flatMap(page(around:))
    }

    /// The seek bar among the controls that can be seen on a page. `isInFront` says whether that page still is.
    private static func bar(on page: AXUIElement, asking questions: Questions, isInFront: @escaping () -> Bool) -> Sight {
        guard let sliders = sliders(on: page, asking: questions) else { return .unread }
        guard let chosen = SeekBar.choose(among: sliders.map(\.said)) else { return .nothing }
        let slider = sliders[chosen].thing
        return .bar(PageBar(said: { said(by: slider, asking: Questions(within: toSay)) }, step: { forward in
            AXUIElementSetMessagingTimeout(slider, Float(toSay))
            return AXUIElementPerformAction(slider, (forward ? kAXIncrementAction : kAXDecrementAction) as CFString) == .success
        }, isInFront: isInFront), sliders[chosen].said)
    }

    /// The sliders among the controls that can be seen on a page, and what each says of itself. nil if the page does
    /// not say what is on it.
    private static func sliders(on page: AXUIElement, asking questions: Questions) -> [(thing: AXUIElement, said: SeekBar.Said)]? {
        // The browsers' own way to ask a page for things of a kind, which is what a screen reader's list of controls uses.
        let wanted: [String: Any] = ["AXSearchKey": ["AXControlSearchKey"], "AXDirection": "AXDirectionNext", "AXResultsLimit": most,
                                     "AXVisibleOnly": true, "AXImmediateDescendantsOnly": false]
        var answer: CFTypeRef?
        guard questions.isTime(for: page),
              AXUIElementCopyParameterizedAttributeValue(page, "AXUIElementsForSearchPredicate" as CFString, wanted as CFDictionary, &answer) == .success,
              let controls = answer as? [AXUIElement] else { return nil }
        var sliders: [(thing: AXUIElement, said: SeekBar.Said)] = []
        for control in controls {
            guard let kind = questions.ask(control, [kAXRoleAttribute]) else { return nil }
            if kind[0] as? String == kAXSliderRole, let said = said(by: control, asking: questions) { sliders.append((control, said)) }
        }
        return sliders
    }

    private static func said(by slider: AXUIElement, asking questions: Questions) -> SeekBar.Said? {
        let names = [kAXValueAttribute, kAXMinValueAttribute, kAXMaxValueAttribute, kAXValueDescriptionAttribute, kAXSizeAttribute]
        guard let answers = questions.ask(slider, names) else { return nil }
        func number(_ answer: CFTypeRef?) -> Double? { (answer as? NSNumber)?.doubleValue ?? (answer as? String).flatMap(Double.init) }
        // A browser that gives a slider no numbers may put its words where the number belongs.
        let says = answers[3] as? String ?? (number(answers[0]) == nil ? answers[0] as? String : nil) ?? ""
        return SeekBar.Said(value: number(answers[0]) ?? .nan, least: number(answers[1]) ?? 0, most: number(answers[2]) ?? 0, says: says,
                            width: Questions.size(answers[4]).map { Double($0.width) } ?? 0)
    }
}
