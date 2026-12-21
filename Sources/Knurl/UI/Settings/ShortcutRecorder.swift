import AppKit
import KnurlCore
import SwiftUI

/// What a key press means while a shortcut is being recorded.
enum ShortcutCapture {
    enum Outcome: Equatable {
        case capture(KeyCombo)
        case cancel
        case clear
        /// Typing, not a shortcut: keep listening.
        case ignore
    }

    /// The modifier bits `Actions` posts back; anything else (caps lock, the number pad bit) is dropped.
    private static let replayed: NSEvent.ModifierFlags = [.control, .option, .shift, .command, .function]

    /// F1…F20 in order. These count as shortcuts on their own.
    private static let functionKeys: [UInt16] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]

    /// Keys whose character is not something to show.
    private static let named: [UInt16: String] = [
        36: "↩", 76: "⌤", 48: "⇥", 49: "Space", 51: "⌫", 117: "⌦", 53: "⎋",
        123: "←", 124: "→", 125: "↓", 126: "↑", 115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
    ]

    /// `character` is what the key types with no modifiers held, on the current keyboard layout.
    static func outcome(keyCode: UInt16, flags: NSEvent.ModifierFlags, character: String?) -> Outcome {
        let flags = flags.intersection(replayed)
        let functionKey = functionKeys.firstIndex(of: keyCode).map { "F\($0 + 1)" }
        guard functionKey != nil || !flags.isDisjoint(with: [.control, .option, .command]) else {
            switch keyCode {
            case 53: return .cancel // Escape
            case 51, 117: return .clear // Delete, Forward Delete
            default: return .ignore
            }
        }
        let special = functionKey ?? named[keyCode]
        var label = ""
        // Function and navigation keys always carry the fn bit, so it only says something on the others.
        if flags.contains(.function), special == nil { label += "fn" }
        if flags.contains(.control) { label += "⌃" }
        if flags.contains(.option) { label += "⌥" }
        if flags.contains(.shift) { label += "⇧" }
        if flags.contains(.command) { label += "⌘" }
        label += special ?? printable(character) ?? "Key \(keyCode)"
        return .capture(KeyCombo(keyCode: keyCode, modifiers: flags.rawValue, label: label))
    }

    static func outcome(for event: NSEvent) -> Outcome {
        outcome(keyCode: event.keyCode, flags: event.modifierFlags, character: event.characters(byApplyingModifiers: []))
    }

    /// Nil for control characters and AppKit's private codes for keys that type nothing.
    private static func printable(_ text: String?) -> String? {
        guard let text, let scalar = text.unicodeScalars.first, scalar.value > 0x20, scalar.value != 0x7F,
              !(0xF700...0xF8FF).contains(scalar.value) else { return nil }
        let upper = text.uppercased()
        return upper.count == text.count ? upper : text // "ß" stays "ß", not "SS"
    }
}

private extension View {
    @ViewBuilder func recording(_ isRecording: Bool) -> some View {
        if isRecording { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
    }
}

/// A button that holds a key combination. Click it, then press the keys.
struct ShortcutRecorder: View {
    var combo: KeyCombo?
    /// Start listening as soon as the field appears, for a shortcut that has no keys yet.
    var startsRecording = false
    /// Called once when a recording ends, with `.capture`, `.clear` or `.cancel`.
    var onEnd: (ShortcutCapture.Outcome) -> Void

    /// Fixed, so the row does not shift between the prompt and the keys.
    static let width: CGFloat = 108

    @State private var monitor: Any?
    /// The click that ended a recording. If it landed on this field, the same click must not start a new one.
    @State private var endingClick: Int?

    private var isRecording: Bool { monitor != nil }

    var body: some View {
        Button(action: toggle) {
            Group {
                if isRecording {
                    Text("Type Shortcut")
                } else if let combo {
                    Text(combo.label).font(Theme.Typeface.readout)
                } else {
                    Text("Record Shortcut")
                }
            }
            .lineLimit(1)
            .frame(width: Self.width)
        }
        // The system's own button: filled with the accent while it listens, as a default button is.
        .recording(isRecording)
        .help("Click, then press the keys. Escape cancels, Delete clears.")
        .accessibilityLabel("Shortcut")
        .accessibilityValue(isRecording ? "Recording" : combo?.label ?? "None")
        .accessibilityHint("Press to record. Escape cancels, Delete clears.")
        .onAppear { if startsRecording { start() } }
        .onDisappear(perform: stop)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in end(.cancel) }
    }

    private func toggle() {
        if isRecording { return end(.cancel) }
        // A click that ended the recording on its way down must not start a new one on its way up.
        if let click = NSApp.currentEvent, click.type == .leftMouseUp, click.eventNumber == endingClick { return }
        start()
    }

    private func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { event in
            if event.type == .leftMouseDown {
                endingClick = event.eventNumber
                end(.cancel)
                return event
            }
            let outcome = ShortcutCapture.outcome(for: event)
            if outcome != .ignore { end(outcome) }
            return nil // while recording, no key reaches a menu or another control
        }
    }

    private func end(_ outcome: ShortcutCapture.Outcome) {
        guard isRecording else { return }
        stop()
        onEnd(outcome)
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

#if DEBUG
extension ShortcutCapture {
    /// The app target has no tests, so the recorder's rules are checked whenever the settings snapshots are built.
    static func selfCheck() {
        func combo(_ keyCode: UInt16, _ flags: NSEvent.ModifierFlags, _ label: String) -> Outcome {
            .capture(KeyCombo(keyCode: keyCode, modifiers: flags.rawValue, label: label))
        }
        assert(outcome(keyCode: 40, flags: [.control, .option, .command, .capsLock], character: "k")
            == combo(40, [.control, .option, .command], "⌃⌥⌘K"))
        assert(outcome(keyCode: 21, flags: [.shift, .command], character: "4") == combo(21, [.shift, .command], "⇧⌘4"))
        assert(outcome(keyCode: 40, flags: [], character: "k") == .ignore)
        assert(outcome(keyCode: 40, flags: .shift, character: "k") == .ignore)
        assert(outcome(keyCode: 123, flags: [.function, .numericPad], character: "\u{F702}") == .ignore)
        assert(outcome(keyCode: 53, flags: [], character: "\u{1B}") == .cancel)
        assert(outcome(keyCode: 51, flags: [], character: "\u{7F}") == .clear)
        assert(outcome(keyCode: 51, flags: .command, character: "\u{7F}") == combo(51, .command, "⌘⌫"))
        assert(outcome(keyCode: 96, flags: .function, character: "\u{F708}") == combo(96, .function, "F5"))
        assert(outcome(keyCode: 124, flags: [.option, .function, .numericPad], character: "\u{F703}")
            == combo(124, [.option, .function], "⌥→"))
        assert(outcome(keyCode: 40, flags: [.command, .function], character: "k") == combo(40, [.command, .function], "fn⌘K"))
        assert(outcome(keyCode: 27, flags: .command, character: "ß") == combo(27, .command, "⌘ß"))
        assert(outcome(keyCode: 10, flags: .control, character: "") == combo(10, .control, "⌃Key 10"))
    }
}
#endif
