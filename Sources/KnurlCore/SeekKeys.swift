import Foundation

/// How a slide turns into presses. A press goes out blind: nobody says where the video is, so there is nothing to
/// follow, and the slide is a jog. All three are choices of feel. They have been used on a video by hand, and none
/// of them was measured.
public enum Jog {
    /// Finger for one press, in millimetres. A nudge of 5 mm is one, the ordinary slide of 32 mm in the touches
    /// saved on 19 December 2026 is four, and the whole bottom edge of a MacBook Air (13-inch, M4) is thirteen.
    public static let mmPerPress = 8.0
    /// The least time between two presses, in seconds. A held key repeats every 90 ms as macOS is set out of the
    /// box, so every player is used to about as many.
    public static let interval = 0.1
    /// The most presses that one slide makes. The whole edge and half as much again: whatever goes wrong, it ends.
    public static let most = 20
}

/// The keys with which an app moves its own video, for an app that has no scripting dictionary to ask where the video
/// is. Another app is another row in `all`.
public struct SeekKeys: Equatable, Sendable, Identifiable {
    /// What has the keyboard while the video can be moved with it.
    public enum Place: Equatable, Sendable { case page, window }

    /// The app's bundle identifier.
    public let id: String
    public let back: KeyCombo
    public let forward: KeyCombo
    /// How far one press moves the video. nil where that is up to the page: YouTube and Netflix say 5 and 10 seconds.
    public let seconds: Int?
    public let place: Place
    /// Whether a video in the app has been scrubbed by hand. Settings says of every other that nobody has tried it.
    public let tried: Bool
    /// The name under which the app keeps the display from going to sleep while a video plays, and only then.
    private let hold: String

    /// The plain arrow keys, which move the video in all of them. Never a letter, which would be typed if the guard
    /// were wrong, and never with ⌘, which goes a page back.
    private init(_ id: String, seconds: Int? = nil, place: Place = .page, tried: Bool = false, hold: String) {
        self.id = id
        self.tried = tried
        back = KeyCombo(keyCode: 123, modifiers: 0, label: "←")
        forward = KeyCombo(keyCode: 124, modifiers: 0, label: "→")
        self.seconds = seconds
        self.place = place
        self.hold = hold
    }

    /// Read from the sources of WebKit, Chromium, Firefox and IINA in December 2026, and from none of the apps.
    /// IINA's seconds are what it comes with: its user can give its keys another meaning. In the four marked as
    /// tried, a video was scrubbed by hand, by the seek bar of its page, on one MacBook Air (13-inch, M4) with
    /// macOS 26.5.2, by 1 January 2027.
    public static let all = [
        SeekKeys("com.apple.Safari", tried: true, hold: "com.apple.WebCore: HTMLMediaElement playback"),
        SeekKeys("com.google.Chrome", tried: true, hold: "Video Wake Lock"),
        SeekKeys("company.thebrowser.Browser", tried: true, hold: "Video Wake Lock"),
        SeekKeys("company.thebrowser.dia", tried: true, hold: "Video Wake Lock"),
        SeekKeys("com.microsoft.edgemac", hold: "Video Wake Lock"),
        SeekKeys("com.brave.Browser", hold: "Video Wake Lock"),
        SeekKeys("org.mozilla.firefox", hold: "video-playing"),
        SeekKeys("com.colliderli.iina", seconds: 5, place: .window, hold: "IINA playback is in progress"),
    ]

    /// Whether what macOS lists for the app is its hold on the display while a video plays, by kind and name.
    public func isVideo(hold kind: String, named name: String) -> Bool {
        ["NoDisplaySleepAssertion", "PreventUserIdleDisplaySleep"].contains(kind) && name == hold
    }

    /// What so many presses came to, forward ones less those back.
    public func told(_ net: Int) -> String {
        if let seconds { return (net > 0 ? "+" : net < 0 ? "−" : "") + "\(abs(net) * seconds) s" }
        return "\(abs(net)) step\(abs(net) == 1 ? "" : "s")" + (net > 0 ? " forward" : net < 0 ? " back" : "")
    }
}

/// Whether a video plays in an app. A jump interrupts the picture, and an app may let go of the display until the
/// picture moves again, so a video that was moved a moment ago is taken to be there still.
public struct VideoMemory: Sendable {
    /// In seconds. A choice: long enough for a stream to go on after a jump.
    static let kept = 3.0
    private var last: (process: Int32, time: Double)?

    public init() {}

    public mutating func pressed(in process: Int32, at time: Double) { last = (process, time) }

    /// - Parameter holds: whether the app holds the display now, as an app does while a video plays.
    public func plays(holds: Bool, in process: Int32, at time: Double) -> Bool {
        holds || last.map { $0.process == process && time - $0.time < Self.kept } ?? false
    }
}

/// What has the keyboard in the app in front, as Accessibility tells it. Kinds of things and nothing else: what
/// they are called, what is written in them and which page they are on is never asked.
public struct Focus: Equatable, Sendable {
    public struct Kind: Equatable, Sendable {
        public let role: String
        public let subrole: String?

        public init(role: String, subrole: String? = nil) {
            self.role = role
            self.subrole = subrole
        }
    }

    public var kind: Kind
    /// Whether it says itself that it has the keyboard.
    public var isFocused: Bool
    /// Whether something could be typed into it, whatever it calls itself, or into what the caret stands in.
    public var takesText: Bool
    /// What it is in, from the nearest thing out to the window.
    public var around: [Kind]
    /// The first few things directly in it.
    public var inside: [Kind]

    public init(kind: Kind, isFocused: Bool, takesText: Bool, around: [Kind], inside: [Kind]) {
        self.kind = kind
        self.isFocused = isFocused
        self.takesText = takesText
        self.around = around
        self.inside = inside
    }
}

/// The guard. Everything that has to be right before a key is pressed in an app that Knurl cannot ask. It is looked
/// up afresh for every single press, and when in doubt there is none: a key in the wrong place moves the caret in
/// what somebody is writing.
public struct KeyScene: Equatable, Sendable {
    /// Why no key is pressed.
    public enum Refusal: Equatable, Sendable {
        case locked, notInFront, notSwitchedOn, noAccess, secureInput, modifierHeld
        /// It is not known what has the keyboard. It may be a moment later, when a browser has read its page.
        case unknown
        /// Something is being written, or could be.
        case text
        /// The page keeps its keys to itself and does not say what for: a spreadsheet, a game, a drawing. Some
        /// players do it too, and go without.
        case application
        /// Something else has the keyboard, which has its own use for the arrow keys or may have one.
        case elsewhere
    }

    /// The lock screen is up, or another user has the screen. Keys there go to the field for the password.
    public var isLocked: Bool
    /// The app in front, by its bundle identifier.
    public var front: String?
    /// The apps that are switched on in Settings.
    public var allowed: Set<String>
    /// Whether macOS lets Knurl use Accessibility.
    public var hasAccess: Bool
    /// Some app has asked macOS to keep the keyboard private, as a field for a password does.
    public var secureInput: Bool
    /// ⌘, ⇧, ⌥ or ⌃ is down. An arrow key means something else with each of them.
    public var modifierHeld: Bool
    /// nil when nothing or nobody answered.
    public var focus: Focus?

    public init(isLocked: Bool, front: String?, allowed: Set<String>, hasAccess: Bool, secureInput: Bool, modifierHeld: Bool, focus: Focus?) {
        self.isLocked = isLocked
        self.front = front
        self.allowed = allowed
        self.hasAccess = hasAccess
        self.secureInput = secureInput
        self.modifierHeld = modifierHeld
        self.focus = focus
    }

    /// nil if one of `keys` may be pressed now.
    public func refusal(of keys: SeekKeys) -> Refusal? {
        if let why = refusal(ofAStepIn: keys) { return why }
        if secureInput { return .secureInput }
        if modifierHeld { return .modifierHeld }
        return focus.map { Self.refusal(of: $0, in: keys.place) } ?? .unknown
    }

    /// nil if the seek bar of the page in front in that app may be stepped now. A step goes to the bar itself and not
    /// to whatever has the keyboard, and no key goes out. So what has the keyboard does not count here, nor a
    /// modifier that is held: only where the Mac is and what is switched on.
    public func refusal(ofAStepIn keys: SeekKeys) -> Refusal? {
        if isLocked { return .locked }
        if front != keys.id { return .notInFront }
        if !allowed.contains(keys.id) { return .notSwitchedOn }
        return hasAccess ? nil : .noAccess
    }

    /// The kinds that something is typed into.
    public static let text: Set = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField", "AXSecureTextField", "AXDateField", "AXTimeField"]
    /// The kinds that get a key. A player on a page is a group, the page itself has the keyboard when nothing on it
    /// was clicked, and the rest are what a click on a player's own controls leaves it with. No other kind does.
    private static let taking: Set = ["AXGroup", "AXWebArea", "AXButton", "AXCheckBox", "AXLink"]

    private static func refusal(of focus: Focus, in place: SeekKeys.Place) -> Refusal? {
        if focus.takesText || ([focus.kind] + focus.around).contains(where: { text.contains($0.role) }) { return .text }
        guard focus.isFocused, (focus.around.last ?? focus.kind).role == "AXWindow" else { return .unknown }
        switch place {
        case .window: return focus.kind.role == "AXWindow" ? nil : .elsewhere
        case .page: break
        }
        guard taking.contains(focus.kind.role) else { return .elsewhere }
        // Out to its page and no further: what is around a frame never hears of a key pressed in it.
        let page = focus.around.firstIndex { $0.role == "AXWebArea" }
        let between = focus.around[..<(page ?? 0)]
        if ([focus.kind] + between + focus.inside).contains(where: \.isApplication) { return .application }
        // Mail and document sites keep what is being written in a frame, and its bare page has the keyboard then.
        if focus.kind.role == "AXWebArea" { return page == nil ? nil : .unknown }
        // Whatever it is in may take the arrow keys to go from one thing to the next. A group or a plain list does not.
        guard page != nil, between.allSatisfy({ $0.role == "AXGroup" || $0.isPlainList }) else { return .elsewhere }
        // A frame that has not been read yet is a group with nothing in it, or with a page that did not say what in
        // it has the keyboard. Safari's own word for a video needs nothing in it.
        if focus.kind.role == "AXGroup", focus.kind.subrole != "AXVideo",
           focus.inside.isEmpty || focus.inside.contains(where: { ["AXWebArea", "AXScrollArea"].contains($0.role) }) { return .unknown }
        return nil
    }
}

extension Focus.Kind {
    /// What a page calls an application. The second is Firefox's word for it.
    fileprivate var isApplication: Bool { subrole == "AXWebApplication" || subrole == "AXLandmarkApplication" }
    /// Items one under the other, and not a list to choose from, in which the arrow keys go from one to the next.
    fileprivate var isPlainList: Bool { role == "AXList" && subrole == "AXContentList" }
}

/// One slide along an edge set to the playback position, over an app that takes seek keys. Pure like the recognizers:
/// it says when to press, and is told when a key was pressed.
public struct JogSlide: Sendable {
    public enum Step: Equatable, Sendable {
        case press(forward: Bool)
        /// Nothing for now. Ask again after so many seconds, or, with nil, once the finger has moved or lifted.
        case wait(Double?)
        case over
    }

    private let edgeMM: Double
    private let mmPerPress: Double
    private var along = 0.0
    /// Presses that the finger asks for, forward ones less those back. Turning back takes back what is not pressed yet.
    private var wanted = 0
    /// The same of what was pressed.
    public private(set) var net = 0
    private var made = 0
    private var last = -Double.infinity
    private var liftedAt: Double?

    /// `edgeMM` is the part of the edge that a finger can use.
    public init(edgeMM: Double, sensitivity: Double) {
        self.edgeMM = edgeMM
        mmPerPress = Jog.mmPerPress / sensitivity
    }

    /// The finger moved by a share of the edge, as the recognizer reports it.
    public mutating func moved(by share: Double) {
        along += share * edgeMM
        // A press counts halfway to it, and a finger that rests on the line does not go to and fro over it.
        while along > (Double(wanted) + 0.5) * mmPerPress + ScrubSlide.slackMM { wanted += 1 }
        while along < (Double(wanted) - 0.5) * mmPerPress - ScrubSlide.slackMM { wanted -= 1 }
    }

    public mutating func lifted(at time: Double) { liftedAt = time }

    /// Something else has moved the video as far as the finger has asked so far: the seek bar of a page, which is
    /// no use from here on. What the finger does now is what counts, and what the keys have done stays done.
    public mutating func countFromHere() {
        along = Double(net) * mmPerPress
        wanted = net
    }

    /// Whether the finger has been gone for so long that nobody would know any more what moved the video.
    public func isTooLate(at time: Double) -> Bool { liftedAt.map { time - $0 > ScrubSlide.patience } ?? false }

    /// What to do now. Nothing changes until `pressed` says that a key was.
    public func step(at time: Double) -> Step {
        if made >= Jog.most || isTooLate(at: time) { return .over }
        guard wanted != net else { return liftedAt == nil ? .wait(nil) : .over }
        let wait = last + Jog.interval - time
        return wait > 0 ? .wait(wait) : .press(forward: wanted > net)
    }

    /// The tick is `limit` for the last press that the slide can make.
    public mutating func pressed(forward: Bool, at time: Double) -> TickGate.Tick {
        net += forward ? 1 : -1
        made += 1
        last = time
        return made < Jog.most ? .detent : .limit
    }
}
