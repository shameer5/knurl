#if DEBUG
import AppKit
import IOKit.pwr_mgt
import KnurlCore

/// A thing on a page that does not exist. It lives in the self-test's own process, in no window, and the self-test
/// asks this very process about it through Accessibility. So the code that asks is the real one and no other app
/// hears of it.
private final class MadeUpThing: NSAccessibilityElement {
    var isFocused = true
    var isEditable = false
    var editableAncestor: MadeUpThing?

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
        selector == #selector(NSAccessibilityElement.setAccessibilityValue(_:)) ? isEditable : super.isAccessibilitySelectorAllowed(selector)
    }
    // The old way in, which is the only one for a word that is the browsers' own and not macOS's.
    @available(macOS, deprecated: 10.10)
    override func accessibilityAttributeNames() -> [NSAccessibility.Attribute] {
        super.accessibilityAttributeNames() + (editableAncestor == nil ? [] : [NSAccessibility.Attribute(rawValue: "AXEditableAncestor")])
    }
    @available(macOS, deprecated: 10.10)
    override func accessibilityAttributeValue(_ attribute: NSAccessibility.Attribute) -> Any? {
        attribute.rawValue == "AXEditableAncestor" ? editableAncestor : super.accessibilityAttributeValue(attribute)
    }
}

extension SelfTest {
    /// The seek keys, without an app and without a key.
    static func seekKeyChecks(_ check: (String, Bool, String) -> Void) {
        // macOS answers about an app only once that has finished launching.
        NSApplication.shared.finishLaunching()
        let me = ProcessInfo.processInfo.processIdentifier
        let before = NSApp.accessibilityApplicationFocusedUIElement()
        defer { NSApp.setAccessibilityApplicationFocusedUIElement(before) }
        guard let safari = SeekKeys.all.first else { return }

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
        func editable(_ thing: MadeUpThing) -> MadeUpThing { thing.isEditable = true; return thing }
        func hidden(_ thing: MadeUpThing) -> MadeUpThing { thing.isFocused = false; return thing }
        /// The nth thing directly on the page.
        func child(_ n: Int) -> (MadeUpThing) -> MadeUpThing? { { ($0.first("AXWebArea")?.accessibilityChildren() as? [MadeUpThing])?[n] } }

        var odd: [String] = []
        func expect(_ wanted: String, _ what: String, _ got: String) { if got != wanted { odd.append("\(what): \(got), not \(wanted)") } }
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
        let written = thing("AXGroup"), button = thing("AXButton")
        button.editableAncestor = written
        expect("text", "a button in what is being written", verdict(child(1), on: thing("AXWebArea", nil, written, button)))
        expect("unknown", "what stands in for a thing that is hidden", verdict(child(0), on: thing("AXWebArea", nil, hidden(video()))))
        expect("application", "an application", verdict(child(0), on: thing("AXWebArea", nil, thing("AXGroup", "AXWebApplication", video()))))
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
        check("what has the keyboard is read from a page as macOS tells it, and only a player and the page itself get a key", odd.isEmpty, odd.joined(separator: "; "))

        // The self-test is behind whatever app is in front. With this page in it a key would be right, were it in front.
        NSApp.setAccessibilityApplicationFocusedUIElement(MadeUpThing("AXWindow", nil, [thing("AXWebArea", nil, video())]).first("AXGroup"))
        let behind = RealSeekKeyboard().look(safari, in: me, allowed: [safari.id])
        check("an app that is not in front is asked nothing and gets no key", behind.focus == nil && [.notInFront, .locked].contains(behind.refusal(of: safari)),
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
        let held = RealSeekKeyboard.holds(of: me)
        if made == kIOReturnSuccess { IOPMAssertionRelease(hold) }
        check("macOS says what keeps the Mac or its display from going to sleep, and for whom",
              made == kIOReturnSuccess && held.contains { $0.kind == kIOPMAssertPreventUserIdleSystemSleep && $0.name == name }
                  && !RealSeekKeyboard.holds(of: me).contains { $0.name == name } && !RealSeekKeyboard().showsVideo(safari, in: me),
              "\(held.count) held")
    }
}
#endif
