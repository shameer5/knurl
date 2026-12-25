import Foundation

public enum PadEdge: String, Codable, CaseIterable, Sendable {
    case left, right, top, bottom
    /// Left and right edges are slid along vertically; top and bottom horizontally.
    public var isVertical: Bool { self == .left || self == .right }
}

public enum PadCorner: String, Codable, CaseIterable, Sendable {
    case topLeft, topRight, bottomLeft, bottomRight
}

public enum PadZone: Hashable, Sendable {
    case edge(PadEdge)
    case corner(PadCorner)
}

/// Something that runs an action when tapped: a corner of the trackpad, or the case beside it, tapped twice or three times.
public enum ActionSlot: Hashable, CaseIterable, Sendable {
    case corner(PadCorner)
    case palm(PalmCount)

    public static var allCases: [ActionSlot] {
        PadCorner.allCases.map(ActionSlot.corner) + PalmCount.allCases.map(ActionSlot.palm)
    }
}

/// What an edge slide controls.
public enum EdgeTarget: String, Codable, CaseIterable, Sendable {
    case off, volume, brightness, keyboard
    /// Where a media player is in its track.
    case playback
}

public enum SlideMode: String, Codable, CaseIterable, Sendable {
    /// Grab anywhere: the level moves by how far the finger travels.
    case relative
    /// The finger's position along the edge is the level.
    case absolute
}

public struct KeyCombo: Codable, Equatable, Sendable {
    public var keyCode: UInt16
    /// `NSEvent.ModifierFlags` raw value, device-independent bits only.
    public var modifiers: UInt
    /// How the combo reads, captured when it was recorded, e.g. "⌘⇧4".
    public var label: String

    public init(keyCode: UInt16, modifiers: UInt, label: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.label = label
    }
}

public enum CornerAction: Codable, Equatable, Sendable {
    case none, mute, micMute, playPause, nextTrack, previousTrack, missionControl, lockScreen, closeWindow
    /// Press these keys.
    case shortcut(KeyCombo)
    /// Run the shortcut of this name from the Shortcuts app.
    case runShortcut(String)
    /// Bring the app with this bundle identifier to the front, or hide it if it is there already.
    case openApp(String)

    /// The choices a picker offers. `shortcut`, `runShortcut` and `openApp` need a detail the user gives afterwards.
    public enum Kind: String, CaseIterable, Identifiable, Sendable {
        case none, mute, micMute, playPause, nextTrack, previousTrack, missionControl, lockScreen, closeWindow
        case shortcut, runShortcut, openApp
        public var id: String { rawValue }

        /// The action for this choice. A choice that needs a detail keeps the one `current` already has;
        /// without one it is nil, and the user has to give the detail first.
        public func action(keeping current: CornerAction = .none) -> CornerAction? {
            switch self {
            case .none: CornerAction.none
            case .mute: .mute
            case .micMute: .micMute
            case .playPause: .playPause
            case .nextTrack: .nextTrack
            case .previousTrack: .previousTrack
            case .missionControl: .missionControl
            case .lockScreen: .lockScreen
            case .closeWindow: .closeWindow
            case .shortcut, .runShortcut, .openApp: current.kind == self ? current : nil
            }
        }
    }

    public var kind: Kind {
        switch self {
        case .none: .none
        case .mute: .mute
        case .micMute: .micMute
        case .playPause: .playPause
        case .nextTrack: .nextTrack
        case .previousTrack: .previousTrack
        case .missionControl: .missionControl
        case .lockScreen: .lockScreen
        case .closeWindow: .closeWindow
        case .shortcut: .shortcut
        case .runShortcut: .runShortcut
        case .openApp: .openApp
        }
    }
}

public struct KnurlSettings: Codable, Equatable, Sendable {
    public var enabled = true

    public var leftEdge: EdgeTarget = .brightness
    public var rightEdge: EdgeTarget = .volume
    public var topEdge: EdgeTarget = .keyboard
    public var bottomEdge: EdgeTarget = .off
    /// The bundle identifier of the player that an edge set to `playback` moves. nil goes by what is in front and what plays.
    public var playbackPlayer: String?
    /// The apps in front in which such an edge may press the seek keys, by bundle identifier. None unless the user
    /// switches one on.
    public var seekKeyApps: Set<String> = []

    public var topLeftCorner: CornerAction = .playPause
    public var topRightCorner: CornerAction = .mute
    public var bottomLeftCorner: CornerAction = .none
    public var bottomRightCorner: CornerAction = .none

    /// Taps on the case beside the trackpad, heard through the motion sensor.
    public var palmTaps = false {
        // The switch for unlocking is only shown with the taps on. It does not stay on out of sight.
        didSet { if !palmTaps { palmUnlock = false } }
    }
    public var doublePalm: CornerAction = .missionControl
    public var triplePalm: CornerAction = .none
    /// Above 1, softer taps count; below 1, only harder ones.
    public var palmSensitivity = 1.0
    /// A triple tap at the lock screen types the login password. Off unless the user turns it on and gives the password.
    public var palmUnlock = false

    /// Width of the strip along each edge that starts a slide.
    public var edgeWidthMM = 8.0
    /// Side length of the square corner zones.
    public var cornerSizeMM = 13.0
    /// A touch wider than this is a palm and is ignored.
    public var palmLimitMM = 22.0
    /// 1.0 means sliding the whole edge covers the whole range.
    public var sensitivity = 1.0
    /// How far a finger must travel along the edge before the slide takes over.
    public var activationMM = 3.0
    public var slideMode: SlideMode = .relative
    /// 1 = single tap/click, 2 = double.
    public var cornerTapsRequired = 2
    public var haptics = true
    public var showHUD = true
    /// Hold the pointer still while an edge slide is in progress.
    public var freezePointer = true
    public var hasOnboarded = false
    /// Once a day Knurl asks GitHub for the newest version. Off means it asks only when told to.
    public var checksForUpdates = true

    public init() {}

    // Missing keys fall back to defaults, so settings saved by an older build still load.
    // Numbers are pulled inside `Limits`, so a hand-edited or damaged file cannot invert or break a gesture.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = KnurlSettings()
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        enabled = value(.enabled, d.enabled)
        leftEdge = value(.leftEdge, d.leftEdge)
        rightEdge = value(.rightEdge, d.rightEdge)
        topEdge = value(.topEdge, d.topEdge)
        bottomEdge = value(.bottomEdge, d.bottomEdge)
        playbackPlayer = value(.playbackPlayer, d.playbackPlayer)
        seekKeyApps = value(.seekKeyApps, d.seekKeyApps)
        topLeftCorner = value(.topLeftCorner, d.topLeftCorner)
        topRightCorner = value(.topRightCorner, d.topRightCorner)
        bottomLeftCorner = value(.bottomLeftCorner, d.bottomLeftCorner)
        bottomRightCorner = value(.bottomRightCorner, d.bottomRightCorner)
        palmTaps = value(.palmTaps, d.palmTaps)
        // Builds that told the sides of the trackpad apart saved an action for each side. The left one becomes
        // the double tap's and the right one the triple tap's.
        let sides = try? decoder.container(keyedBy: SideKeys.self)
        func side(_ key: SideKeys, _ fallback: CornerAction) -> CornerAction {
            (try? sides?.decodeIfPresent(CornerAction.self, forKey: key)) ?? fallback
        }
        doublePalm = value(.doublePalm, side(.leftPalm, d.doublePalm))
        triplePalm = value(.triplePalm, side(.rightPalm, d.triplePalm))
        palmUnlock = palmTaps && value(.palmUnlock, d.palmUnlock)
        palmSensitivity = value(.palmSensitivity, d.palmSensitivity).clamped(to: Limits.palmSensitivity)
        edgeWidthMM = value(.edgeWidthMM, d.edgeWidthMM).clamped(to: Limits.edgeWidthMM)
        cornerSizeMM = value(.cornerSizeMM, d.cornerSizeMM).clamped(to: Limits.cornerSizeMM)
        palmLimitMM = value(.palmLimitMM, d.palmLimitMM).clamped(to: Limits.palmLimitMM)
        sensitivity = value(.sensitivity, d.sensitivity).clamped(to: Limits.sensitivity)
        activationMM = value(.activationMM, d.activationMM).clamped(to: Limits.activationMM)
        slideMode = value(.slideMode, d.slideMode)
        cornerTapsRequired = value(.cornerTapsRequired, d.cornerTapsRequired) <= 1 ? 1 : 2
        haptics = value(.haptics, d.haptics)
        showHUD = value(.showHUD, d.showHUD)
        freezePointer = value(.freezePointer, d.freezePointer)
        hasOnboarded = value(.hasOnboarded, d.hasOnboarded)
        checksForUpdates = value(.checksForUpdates, d.checksForUpdates)
    }

    private enum SideKeys: String, CodingKey {
        case leftPalm, rightPalm
    }

    public subscript(edge: PadEdge) -> EdgeTarget {
        get {
            switch edge {
            case .left: leftEdge
            case .right: rightEdge
            case .top: topEdge
            case .bottom: bottomEdge
            }
        }
        set {
            switch edge {
            case .left: leftEdge = newValue
            case .right: rightEdge = newValue
            case .top: topEdge = newValue
            case .bottom: bottomEdge = newValue
            }
        }
    }

    public subscript(corner: PadCorner) -> CornerAction {
        get {
            switch corner {
            case .topLeft: topLeftCorner
            case .topRight: topRightCorner
            case .bottomLeft: bottomLeftCorner
            case .bottomRight: bottomRightCorner
            }
        }
        set {
            switch corner {
            case .topLeft: topLeftCorner = newValue
            case .topRight: topRightCorner = newValue
            case .bottomLeft: bottomLeftCorner = newValue
            case .bottomRight: bottomRightCorner = newValue
            }
        }
    }

    public subscript(count: PalmCount) -> CornerAction {
        get { count == .double ? doublePalm : triplePalm }
        set { if count == .double { doublePalm = newValue } else { triplePalm = newValue } }
    }

    public subscript(slot: ActionSlot) -> CornerAction {
        get {
            switch slot {
            case let .corner(corner): self[corner]
            case let .palm(count): self[count]
            }
        }
        set {
            switch slot {
            case let .corner(corner): self[corner] = newValue
            case let .palm(count): self[count] = newValue
            }
        }
    }

    /// Whether taps on the case are wanted at all.
    public var listensForPalmTaps: Bool { enabled && palmTaps }

    /// How long the motion sensor goes on listening once the display has gone dark at the lock screen, in seconds.
    /// A Mac on battery that nothing keeps awake is set to fall asleep a minute after it was last touched, and
    /// hears nothing from then on: this covers that minute. What it is there to stop is a Mac that something
    /// else keeps awake, which would otherwise be listened to for hours with nobody near it.
    public static let darkListening = 120.0

    /// Whether the motion sensor should be listening, with the display as it is. A Mac whose display is off is
    /// not being tapped, with one exception: the display goes dark a few seconds after the Mac is locked, and
    /// the tap that unlocks it comes after that.
    /// - Parameter dark: how long the display has been asleep, in seconds. nil while it is lit.
    /// - Parameter spent: a try typed the password and left the Mac locked, so nothing more is typed until it has been
    ///   unlocked by hand. There is no tap to wait for in the dark then.
    public func listensForPalmTaps(dark: Double?, locked: Bool, spent: Bool = false) -> Bool {
        guard listensForPalmTaps else { return false }
        guard let dark else { return true }
        return palmUnlock && locked && !spent && dark < Self.darkListening
    }
    /// Whether a third knock means anything. If not, a double tap need not wait for one.
    public var listensForTripleTaps: Bool { triplePalm != .none || palmUnlock }

    /// What a tap on the case that was heard does.
    public enum PalmTapEffect: Equatable, Sendable {
        /// Runs what that many taps are set to.
        case act
        case unlock
        /// It was only being tried, or the display was dark.
        case nothing
    }

    /// - Parameter rehearsing: the tour is having taps tried, in the window being worked in.
    /// - Parameter dark: how long the display has been asleep, in seconds. nil while it is lit.
    public func effect(of count: PalmCount, locked: Bool, rehearsing: Bool, dark: Double? = nil) -> PalmTapEffect {
        // A dark display is listened past for the tap that unlocks and for nothing else, and only for so long.
        // The limit holds for the tap as it does for the sensor, which a late timer may leave on a little longer.
        if let dark { return count == .triple && listensForPalmTaps(dark: dark, locked: locked) ? .unlock : .nothing }
        if count == .triple, palmUnlock, locked { return .unlock }
        // The tour cannot be seen at the lock screen, so nothing is being tried there.
        return rehearsing && !locked ? .nothing : .act
    }

    /// Allowed ranges for the tunable numbers; the UI sliders and the engine both use these.
    public enum Limits {
        public static let edgeWidthMM = 4.0...20.0
        public static let cornerSizeMM = 8.0...25.0
        public static let palmLimitMM = 14.0...34.0
        public static let sensitivity = 0.25...3.0
        public static let activationMM = 1.0...8.0
        /// Up to where it still changes something: past 1.5 the bar would be under what the resting sensor does by itself.
        public static let palmSensitivity = 0.5...1.5
        /// What one notch of that slider is.
        public static let palmSensitivityStep = 0.05
    }

    /// The recognizer's view of these settings for one trackpad.
    public func engineConfig(geometry: PadGeometry) -> EngineConfig {
        var config = EngineConfig()
        config.geometry = geometry
        config.edgeWidthMM = edgeWidthMM.clamped(to: Limits.edgeWidthMM)
        config.cornerSizeMM = cornerSizeMM.clamped(to: Limits.cornerSizeMM)
        config.maxFingerMajorAxisMM = palmLimitMM.clamped(to: Limits.palmLimitMM)
        config.activationMM = activationMM.clamped(to: Limits.activationMM)
        config.cornerTapsRequired = cornerTapsRequired <= 1 ? 1 : 2
        if enabled {
            config.activeEdges = Set(PadEdge.allCases.filter { self[$0] != .off })
            config.activeCorners = Set(PadCorner.allCases.filter { self[$0] != .none })
        }
        return config
    }
}

/// What Knurl has been told about the display, and from it how long the display has been dark. Every time is
/// in seconds on a clock that runs on while the Mac sleeps, so that hours asleep are hours of a dark display.
public struct DarkDisplay: Equatable, Sendable {
    private enum Told: Equatable, Sendable {
        case nothing, lit
        /// Minus infinity for a display that has been dark for good, or for nobody knows how long.
        case dark(since: Double)
    }

    private var told = Told.nothing

    public init() {}

    /// The display has gone to sleep. Said twice, the first time counts.
    public mutating func slept(at time: Double) {
        if case .dark = told { return }
        told = .dark(since: time)
    }

    /// The display is lit.
    public mutating func woke() { told = .lit }

    /// The Mac itself is going to sleep. Its motion sensor then reports nothing, and a Mac that stirs in its
    /// sleep does not light its display: it is dark for good, until the display says that it is lit.
    public mutating func macGoingToSleep() { told = .dark(since: -.infinity) }

    /// The Mac has woken. A sleep that was called off wakes no display, because none went to sleep, so nobody
    /// says that the display is lit: it is asked. One that is still asleep changes nothing, since a Mac stirs in
    /// its sleep behind a dark display.
    public mutating func macWoke(displayAsleep: Bool) {
        if !displayAsleep { told = .lit }
    }

    /// The display was asked, and says that it is asleep. Believed only by a copy of Knurl that has been told
    /// nothing yet: one opened behind a dark display was not there when it went dark, so for it the display has
    /// been dark for nobody knows how long. Once Knurl has been told, what it was told counts: the word that a
    /// display went to sleep comes at once, and has the moment with it.
    public mutating func foundAsleep() {
        if told == .nothing { told = .dark(since: -.infinity) }
    }

    /// How long the display has been dark, in seconds, and nil while it is lit.
    public func dark(at time: Double) -> Double? {
        if case let .dark(since) = told { return time - since }
        return nil
    }
}

extension Comparable {
    public func clamped(to range: ClosedRange<Self>) -> Self {
        min(range.upperBound, max(range.lowerBound, self))
    }
}

extension String {
    /// This text as UTF-16, in pieces of `limit` units at most: what one key event can carry. A character is
    /// never cut in two, so one that is longer than `limit` by itself makes a longer piece.
    public func typingChunks(atMost limit: Int) -> [[UInt16]] {
        reduce(into: [[UInt16]]()) { chunks, character in
            let units = Array(String(character).utf16)
            if let last = chunks.last, last.count + units.count <= limit { chunks[chunks.count - 1] += units } else { chunks.append(units) }
        }
    }
}

/// The program that draws the lock screen and takes the login password: macOS's own.
public enum LockScreen {
    public static let identifier = "com.apple.loginwindow"
    /// Where macOS keeps it. The system's folder is sealed, so nothing else can be put in that place.
    public static let executable = "/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow"

    /// Whether a running program is the lock screen. Its name is not enough: any app may call itself by that
    /// name, and the password is typed to the program this says yes to. One whose place cannot be read is not it.
    public static func isReal(identifier: String?, executable: String?) -> Bool {
        identifier == Self.identifier && executable == Self.executable
    }

    /// Whether an overlay may be drawn above the lock screen, where whoever stands in front of the Mac sees it.
    /// Only one that is `fit` for that: a level, or the label of an action that runs there. And only above a lock
    /// screen that is there to be seen, on a lit display, for the account whose session it is. Asked in this order,
    /// and nothing more once one of them says no.
    public static func mayCarryOverlay(fit: Bool, locked: @autoclosure () -> Bool, accountOnScreen: @autoclosure () -> Bool,
                                       displayLit: @autoclosure () -> Bool) -> Bool {
        fit && locked() && accountOnScreen() && displayLit()
    }
}

/// The unlock password in the keychain, as far as the keychain's answer tells whose it is.
public enum SavedPassword {
    /// `errSecAuthFailed`: what an unlocked keychain answers a copy of Knurl that asks for a password another copy
    /// saved. Measured on a MacBook Air 13-inch (M4), macOS 26.5.2, with made-up items and questions switched off.
    public static let refused: Int32 = -25293

    /// Whether another copy of Knurl saved it, so that this one can never read it. Only then is it removed.
    ///
    /// The number alone does not say so. By Apple's published source a locked keychain that may not ask gives the
    /// same one for every password in it, and this copy's own would be thrown away. So the keychain has to be known
    /// to be unlocked: nil is one that would not say, and counts as locked.
    public static func isAnotherCopys(status: Int32, keychainUnlocked: Bool?) -> Bool {
        status == refused && keychainUnlocked == true
    }

    /// `errSecItemNotFound`: there is none.
    private static let notFound: Int32 = -25300

    /// What keeps this copy of Knurl from reading the password. Settings has words for each.
    public enum Obstacle: Sendable {
        /// None is saved.
        case missing
        /// The keychain is unlocked and does not give it. The way out is to enter it again.
        case unreadable
        /// The keychain is locked. The password may well be good, so nobody is told to enter it again.
        case locked
    }

    /// - Parameter keychainUnlocked: nil if the keychain would not say, which counts as locked here as well.
    public static func obstacle(status: Int32, keychainUnlocked: Bool?) -> Obstacle {
        if status == notFound { return .missing }
        return keychainUnlocked == true ? .unreadable : .locked
    }
}
