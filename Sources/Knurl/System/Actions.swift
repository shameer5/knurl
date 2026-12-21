import AppKit
import KnurlCore

/// What a corner can do.
enum Actions {
    struct Outcome {
        let ok: Bool
        /// Shown in the corner toast.
        let label: String
        let symbol: String
    }

    /// `late` hears on the main thread about an outcome that only shows after a while: a shortcut that did not run.
    static func perform(_ action: CornerAction, late: @escaping (Outcome) -> Void = { _ in }) -> Outcome {
        switch action {
        case .none:
            return Outcome(ok: false, label: "No action", symbol: "circle.slash")
        case .mute:
            guard let muted = Audio.isMuted, Audio.setMuted(!muted) else {
                return Outcome(ok: false, label: "This output can't be muted", symbol: "speaker.slash")
            }
            return Outcome(ok: true, label: muted ? "Unmuted" : "Muted",
                           symbol: muted ? "speaker.wave.2.fill" : "speaker.slash.fill")
        case .micMute:
            guard let muted = Audio.isMicMuted, Audio.setMicMuted(!muted) else {
                return Outcome(ok: false, label: "This microphone can't be muted", symbol: "mic.slash")
            }
            return Outcome(ok: true, label: muted ? "Microphone on" : "Microphone muted",
                           symbol: muted ? "mic.fill" : "mic.slash.fill")
        case .playPause:
            return posting(action) { postMediaKey(16) }
        case .nextTrack:
            return posting(action) { postMediaKey(17) }
        case .previousTrack:
            return posting(action) { postMediaKey(18) }
        case .missionControl:
            let ok = NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mission Control.app"))
            return Outcome(ok: ok, label: action.title, symbol: action.symbol)
        case .lockScreen:
            if let lock = lockScreen {
                return Outcome(ok: lock() == 0, label: action.title, symbol: action.symbol)
            }
            return posting(action) { postKey(12 /* Q */, [.maskCommand, .maskControl]) }
        case .closeWindow:
            return posting(action) { postKey(13 /* W */, .maskCommand) }
        case let .shortcut(combo):
            return posting(action) { postKey(CGKeyCode(combo.keyCode), cgFlags(combo.modifiers)) }
        case let .runShortcut(name):
            let started = ShortcutsApp.run(name) { ran in
                if !ran { late(Outcome(ok: false, label: "\(name) didn't run", symbol: "exclamationmark.triangle.fill")) }
            }
            return Outcome(ok: started, label: started ? name : "Shortcuts isn't available", symbol: action.symbol)
        case let .openApp(id):
            guard let url = Apps.url(of: id) else {
                return Outcome(ok: false, label: "App not found", symbol: "questionmark.app")
            }
            let name = Apps.name(of: id) ?? "App"
            // One gesture to look and the same one to put away: an app that is already in front is hidden.
            if let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier == id {
                // What `hide` returns is not to be trusted: it said no for an app that had just opened, and hid it.
                front.hide()
                return Outcome(ok: true, label: "\(name) hidden", symbol: "eye.slash")
            }
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
                guard error != nil else { return }
                DispatchQueue.main.async {
                    late(Outcome(ok: false, label: "\(name) didn't open", symbol: "exclamationmark.triangle.fill"))
                }
            }
            return Outcome(ok: true, label: name, symbol: action.symbol)
        }
    }

    private static let lockScreen: (@convention(c) () -> Int32)? =
        DynamicLibrary("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login")
            .symbol("SACLockScreenImmediate")

    /// Synthetic key events are silently dropped unless the app has Accessibility access.
    private static func posting(_ action: CornerAction, _ post: () -> Void) -> Outcome {
        guard AXIsProcessTrusted() else {
            return Outcome(ok: false, label: "Needs Accessibility access", symbol: "lock.fill")
        }
        post()
        return Outcome(ok: true, label: action.title, symbol: action.symbol)
    }

    /// Media keys travel as system-defined events, the same ones the keyboard's F7–F9 send.
    private static func postMediaKey(_ key: Int32) {
        for down in [true, false] {
            let state: Int32 = down ? 0xA : 0xB
            NSEvent.otherEvent(with: .systemDefined, location: .zero,
                               modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state) << 8),
                               timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                               data1: Int((key << 16) | (state << 8)), data2: -1)?
                .cgEvent?.post(tap: .cghidEventTap)
        }
    }

    private static func postKey(_ code: CGKeyCode, _ flags: CGEventFlags) {
        let source = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }

    private static func cgFlags(_ raw: UInt) -> CGEventFlags {
        let modifiers = NSEvent.ModifierFlags(rawValue: raw)
        var flags: CGEventFlags = []
        if modifiers.contains(.command) { flags.insert(.maskCommand) }
        if modifiers.contains(.shift) { flags.insert(.maskShift) }
        if modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if modifiers.contains(.control) { flags.insert(.maskControl) }
        if modifiers.contains(.function) { flags.insert(.maskSecondaryFn) }
        return flags
    }
}
