import KnurlCore

// Names and SF Symbols for everything the user can see or pick. One place, so every screen agrees.

extension PadEdge {
    var title: String {
        switch self {
        case .left: "Left edge"
        case .right: "Right edge"
        case .top: "Top edge"
        case .bottom: "Bottom edge"
        }
    }
}

extension PadCorner {
    var title: String {
        switch self {
        case .topLeft: "Top-left corner"
        case .topRight: "Top-right corner"
        case .bottomLeft: "Bottom-left corner"
        case .bottomRight: "Bottom-right corner"
        }
    }
}

extension PalmCount {
    var title: String {
        switch self {
        case .double: "Double tap"
        case .triple: "Triple tap"
        }
    }
}

extension ActionSlot {
    var title: String {
        switch self {
        case let .corner(corner): corner.title
        case let .palm(count): count.title + " beside the trackpad"
        }
    }
}

extension PadZone {
    var title: String {
        switch self {
        case let .edge(edge): edge.title
        case let .corner(corner): corner.title
        }
    }
}

extension EdgeTarget {
    var title: String {
        switch self {
        case .off: "Off"
        case .volume: "Volume"
        case .brightness: "Display Brightness"
        case .keyboard: "Keyboard Backlight"
        case .playback: "Playback Position"
        }
    }

    var symbol: String {
        switch self {
        case .off: "circle.slash"
        case .volume: "speaker.wave.2.fill"
        case .brightness: "sun.max.fill"
        case .keyboard: "light.max"
        // A playhead that goes both ways.
        case .playback: "arrowtriangle.left.and.line.vertical.and.arrowtriangle.right.fill"
        }
    }
}

extension KnurlSettings {
    /// Whether any edge moves a player's playhead.
    var scrubs: Bool { PadEdge.allCases.contains { self[$0] == .playback } }
}

extension KeyScene.Refusal {
    /// What the overlay says when a slide presses no key in an app.
    func note(in app: String) -> String {
        switch self {
        case .locked, .notSwitchedOn: "Nothing to scrub"
        case .notInFront: "\(app) is not in front any more"
        case .noAccess: "Needs Accessibility access"
        case .secureInput: "Secure keyboard entry is on"
        case .modifierHeld: "Let go of the modifier key"
        case .unknown: "Can't tell what has the keyboard"
        case .text: "A text field has the keyboard"
        case .application: "This page keeps the arrow keys"
        case .elsewhere: "Click the video first"
        }
    }
}

extension SlideMode {
    var title: String {
        switch self {
        case .relative: "Relative"
        case .absolute: "Absolute"
        }
    }

    var blurb: String {
        switch self {
        case .relative: "Grab anywhere. The level moves by how far you slide."
        case .absolute: "Where you touch is the level. The top of the edge is 100 %."
        }
    }
}

extension CornerAction.Kind {
    var title: String {
        switch self {
        case .none: "Nothing"
        case .mute: "Mute Sound"
        case .micMute: "Mute Microphone"
        case .playPause: "Play / Pause"
        case .nextTrack: "Next Track"
        case .previousTrack: "Previous Track"
        case .missionControl: "Mission Control"
        case .lockScreen: "Lock Screen"
        case .closeWindow: "Close Window"
        case .shortcut: "Keyboard Shortcut"
        case .runShortcut: "Run Shortcut"
        case .openApp: "Open App"
        }
    }

    var symbol: String {
        switch self {
        case .none: "circle.slash"
        case .mute: "speaker.slash.fill"
        case .micMute: "mic.slash.fill"
        case .playPause: "playpause.fill"
        case .nextTrack: "forward.end.fill"
        case .previousTrack: "backward.end.fill"
        case .missionControl: "rectangle.3.group"
        case .lockScreen: "lock.fill"
        case .closeWindow: "xmark.rectangle"
        case .shortcut: "command"
        case .runShortcut: "square.2.layers.3d"
        case .openApp: "arrow.up.forward.app"
        }
    }

    /// What may run at the lock screen, where anyone can reach the trackpad: only what the keyboard's own
    /// media keys do there. Not opening apps, running shortcuts or sending keys.
    var worksWhileLocked: Bool {
        switch self {
        case .mute, .playPause, .nextTrack, .previousTrack: true
        case .none, .micMute, .missionControl, .lockScreen, .closeWindow, .shortcut, .runShortcut, .openApp: false
        }
    }

    /// Sending keys or media keys to other apps only works with Accessibility access.
    var needsAccessibility: Bool {
        switch self {
        case .playPause, .nextTrack, .previousTrack, .closeWindow, .shortcut: true
        case .none, .mute, .micMute, .missionControl, .lockScreen, .runShortcut, .openApp: false
        }
    }
}

extension CornerAction {
    /// What the corner is set to, in a few words: the keys or the shortcut's name where it has one.
    var title: String {
        switch self {
        case let .shortcut(combo): combo.label
        case let .runShortcut(name): name
        case let .openApp(id): Apps.name(of: id) ?? kind.title
        default: kind.title
        }
    }

    var symbol: String { kind.symbol }
}
