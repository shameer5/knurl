import AppKit
import Combine
import KnurlCore

/// Taps on the case beside the trackpad: two in a row, or three. Listens to the motion sensor only while the
/// feature is on and the display is lit, or for a while after it has gone dark at the lock screen, and hands
/// each tap that survives the checks below to the router.
///
/// Nothing the sensor says is kept: samples go through the detector and are gone.
final class PalmTaps {
    static let shared = PalmTaps()

    /// A tap is not one if a key, a button or a finger on the trackpad moved from this long before its first
    /// knock: typing, clicking and touching the trackpad jolt the case as hard as a tap does.
    static let clearBefore = 0.3

    // Main thread.
    private var settings = KnurlSettings()
    private var observers: [NSObjectProtocol] = []
    private var spending: AnyCancellable?
    /// What has been said of the display: that it went to sleep and when, that it is lit, that the Mac itself
    /// is going to sleep.
    private var display = DarkDisplay()
    /// macOS has said that the Mac is locked, and not yet that it is unlocked. Its word is kept, because what it
    /// answers when asked has not been seen to be there yet in the moment it speaks.
    private var saidLocked = false
    /// Ends the listening once a dark display has been listened past for long enough.
    private var darkLimit: DispatchSourceTimer?
    /// How long the display has been asleep, in seconds, and nil while it is lit: `DarkDisplay` has the rules.
    /// On `Session.clock`, which runs on while the Mac sleeps: a Mac that stirs in the dark hours later, should
    /// it not have said that it was going to sleep, is not one somebody has just locked.
    private var dark: Double? {
        // Asked as well as told: a copy opened behind a dark display was not told that it went dark.
        if Session.displayIsAsleep { display.foundAsleep() }
        return display.dark(at: Session.clock)
    }
    /// When the latest knock that counts began, on the Mac's own clock.
    private var lastKnock = -Double.infinity
    /// Set while the tour is letting somebody try their taps: they are heard and shown, and run nothing.
    var isRehearsing = false

    // Sensor queue.
    private var pairer = MotionPairer()
    private var detector = KnockDetector()
    private var recognizer = PalmTapRecognizer()
    /// Hears what the detector above is set too coarse for, so Settings can say that a tap was too soft.
    private var faint = KnockDetector()

    private static let leftOnKey = "motionSensorLeftOn"

    private init() {
        // A Mac whose screen is off is not being tapped, and the sensor costs a little power while it reports.
        // The lock screen is the one exception, for a while: `KnurlSettings.listensForPalmTaps(dark:locked:spent:)`.
        func watch(_ name: Notification.Name, in center: NotificationCenter = NSWorkspace.shared.notificationCenter,
                   _ change: @escaping (PalmTaps) -> Void) {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                guard let self else { return }
                change(self)
                sync()
            })
        }
        watch(NSWorkspace.screensDidSleepNotification) { taps in
            taps.display.slept(at: Session.clock)
            // A Mac set to lock with its display does so a quarter of a second after the display has begun to
            // sleep, and then says so. One more look a second on does not hang on that word arriving.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak taps] in
                if let taps, !MotionSensor.shared.isRunning { taps.sync() }
            }
        }
        watch(NSWorkspace.screensDidWakeNotification) { $0.display.woke() }
        watch(NSWorkspace.willSleepNotification) { $0.display.macGoingToSleep() }
        // A sleep that is called off leaves the display lit, and no display says that it woke.
        watch(NSWorkspace.didWakeNotification) { $0.display.macWoke(displayAsleep: Session.displayIsAsleep) }
        let distributed = DistributedNotificationCenter.default()
        watch(.init("com.apple.screenIsLocked"), in: distributed) { $0.saidLocked = true }
        watch(.init("com.apple.screenIsUnlocked"), in: distributed) { $0.saidLocked = false }
        // A try can be spent behind a display that has gone dark again, and then nothing above says so. The word comes
        // before the change, so the look waits for the next turn of the run loop.
        spending = Unlocker.shared.$isSpent.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in self?.sync() }
    }

    func apply(_ settings: KnurlSettings) {
        self.settings = settings
        sync()
    }

    /// For quitting.
    func stop() {
        settings.palmTaps = false
        sync()
    }

    private func sync() {
        let sensor = MotionSensor.shared
        let dark = self.dark
        darkLimit?.cancel()
        darkLimit = nil
        // Whether the Mac is locked only matters, and is only asked, once the display is dark.
        guard settings.listensForPalmTaps(dark: dark, locked: dark != nil && (saidLocked || Session.isLocked),
                                          spent: Unlocker.shared.isSpent) else {
            if sensor.isRunning {
                sensor.stop()
                sensor.listen(nil)
                UserDefaults.standard.set(false, forKey: Self.leftOnKey)
                Log.add(.motion, "motion sensor off" + {
                    switch dark {
                    case nil: ""
                    case .infinity?: ": the Mac is going to sleep, or this copy was opened behind a dark display"
                    case let dark? where dark >= KnurlSettings.darkListening: String(format: ": the display has been dark for %.0f s", dark)
                    case _? where Unlocker.shared.isSpent: ": the display is dark, and nothing more is typed until the Mac has been unlocked"
                    case _?: ": the display went to sleep"
                    }
                }())
            } else if UserDefaults.standard.bool(forKey: Self.leftOnKey) {
                // The last run was killed with the sensor on. Nothing else switches it off.
                MotionSensor.switchOff()
                UserDefaults.standard.set(false, forKey: Self.leftOnKey)
            }
            return
        }
        if let dark {
            // A strict timer: one of the ordinary kind is allowed to be a tenth of its wait late. It waits on the
            // Mac's own clock, which stands still in a sleep, so after one it is late. The tap's limit is not.
            let left = KnurlSettings.darkListening - dark
            let limit = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
            limit.schedule(deadline: .now() + left, leeway: .milliseconds(50))
            limit.setEventHandler { [weak self] in self?.sync() }
            limit.resume()
            darkLimit = limit
            Log.add(.motion, String(format: "motion sensor on for %.0f s more of a dark display: the Mac is locked and three taps unlock it", left))
        }
        let config = KnockConfig.fitted(sensitivity: settings.palmSensitivity)
        var taps = PalmTapConfig()
        taps.most = settings.listensForTripleTaps ? 3 : 2
        let starting = !sensor.isRunning
        sensor.perform { [self] in
            if starting {
                pairer = MotionPairer()
                detector = KnockDetector(config: config)
                recognizer = PalmTapRecognizer(config: taps)
                faint = KnockDetector(config: .fitted(sensitivity: .infinity))
            } else {
                detector.config = config
                recognizer.config = taps
            }
        }
        guard starting else { return }
        sensor.listen { [weak self] stream, report in self?.received(stream, report) }
        let opened = sensor.start()
        PalmTapFeed.shared.isDeaf = !opened
        if opened {
            UserDefaults.standard.set(true, forKey: Self.leftOnKey)
            Log.add(.motion, String(format: "motion sensor on; a knock is %.3f g or more", config.threshold))
        } else {
            Log.add(.motion, "the motion sensor would not open")
        }
    }

    // MARK: Samples (sensor queue)

    private func received(_ stream: MotionPairer.Stream, _ report: MotionReport) {
        for pair in pairer.feed(stream, report) {
            let threshold = detector.config.threshold
            // On the clock the rest of the Mac keeps. The newest sample is at most a batch old.
            func uptime(of time: Double) -> Double { ProcessInfo.processInfo.systemUptime - (detector.time - time) }
            if let knock = detector.feed(push: pair.push, turn: pair.turn) {
                recognizer.knock(knock)
                Log.add(.motion, String(format: "knock %.3f g, turn %.2f°/s, snap %.0f a g", knock.strength, knock.turn, knock.snap / knock.strength))
                let (began, moving) = (uptime(of: knock.time), !detector.isStill)
                DispatchQueue.main.async { self.felt(knock.strength / threshold, began: began, moving: moving, bar: threshold) }
            }
            if let soft = faint.feed(push: pair.push, turn: pair.turn), soft.strength < threshold {
                let (began, strength) = (uptime(of: soft.time), soft.strength / threshold)
                // Held back a moment: the same knock may still come from the detector that counts.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    if abs(began - self.lastKnock) > 0.1 { self.felt(strength, began: began, moving: false, bar: threshold) }
                }
            }
            guard let verdict = recognizer.poll(at: detector.time, still: detector.isStill) else { continue }
            switch verdict {
            case let .ignored(reason):
                Log.add(.motion, "knocks ignored: \(reason.explanation)")
                if reason != .alone { Self.journal("ignored: \(reason.explanation)  \(Self.numbers(recognizer.judged, bar: threshold))") }
                DispatchQueue.main.async { PalmTapFeed.shared.refused(reason.explanation, isAlone: reason == .alone) }
            case let .tap(tap):
                let (began, strengths) = (uptime(of: tap.first), tap.knocks.map { $0.strength / threshold })
                let ended = max(began, uptime(of: tap.knocks.last?.time ?? tap.first))
                DispatchQueue.main.async { self.heard(tap, over: began...ended, strengths: strengths, bar: threshold) }
            }
        }
    }

    // MARK: Taps (main thread)

    /// One knock, as many times as hard as a knock has to be, which was `bar` g. Settings shows it unless
    /// something else explains it.
    private func felt(_ strength: Double, began: Double, moving: Bool, bar: Double) {
        if strength >= 1 { lastKnock = began }
        guard Self.disturbance(since: began - Self.clearBefore) == nil else { return }
        PalmTapFeed.shared.knock(strength, moving: moving, bar: bar)
    }

    private func heard(_ tap: PalmTap, over span: ClosedRange<Double>, strengths: [Double], bar: Double) {
        let name = tap.count == .double ? "double tap" : "triple tap"
        let sizes = strengths.map { String(format: "%.1f×", $0) }.joined(separator: " ")
        if let reason = Self.disturbance(since: span.lowerBound - Self.clearBefore) {
            Log.add(.motion, "\(name) ignored: \(reason)")
            Self.journal("\(name) \(sizes) ignored: \(reason)  \(Self.numbers(tap.knocks))")
            PalmTapFeed.shared.settle(strengths, .ignored(reason), bar: bar)
            return
        }
        let locked = Session.isLocked
        // Asked of the clock again, and not of whether the sensor is still on: the tap has its own limit.
        let dark = self.dark
        let effect = settings.effect(of: tap.count, locked: locked, rehearsing: isRehearsing, dark: dark)
        Log.add(.motion, name + (effect != .nothing ? "" : dark != nil ? ", not acted on while the display is dark" : ", shown in the tour and not acted on"))
        let led = switch effect {
        case .unlock: dark != nil ? "locked and dark, unlocking" : "locked, unlocking"
        case .act: locked ? "locked, acted on" : "acted on"
        case .nothing: dark != nil ? "not acted on while the display is dark" : "only shown in the tour"
        }
        Self.journal("\(name) \(sizes)  \(Self.numbers(tap.knocks)), \(led)")
        PalmTapFeed.shared.settle(strengths, .tap(tap.count), bar: bar)
        // A tap heard on an unlocked Mac is word that someone unlocked it, should macOS not have said so.
        if !locked { Unlocker.shared.seenUnlocked() }
        switch effect {
        case .unlock: Unlocker.shared.unlock(dark: dark != nil)
        case .act: GestureRouter.shared.palmTapped(tap.count, over: span)
        case .nothing: break
        }
    }

    /// How the knocks of a run turned the case: each one's snap for a g of its strength, and how alike
    /// neighbours were. With `bar`, their strengths first, as many times as hard as a knock has to be.
    private static func numbers(_ knocks: [Knock], bar: Double? = nil) -> String {
        let sizes = bar.map { bar in knocks.map { String(format: "%.1f×", $0.strength / bar) }.joined(separator: " ") + "  " } ?? ""
        let snaps = knocks.map { String(format: "%.0f", $0.snap / $0.strength) }.joined(separator: " ")
        let alike = zip(knocks, knocks.dropFirst()).map { String(format: "%+.2f", $0.likeness(to: $1)) }.joined(separator: " ")
        return sizes + "snap \(snaps) a g" + (alike.isEmpty ? "" : ", alike \(alike)")
    }

    /// The developer build keeps a line for every tap and for every run of knocks that was turned down, to tune
    /// the rules against, and `Log.add` adds what a tap led to. Words, strengths and how each knock turned the
    /// case: no samples, and no single knocks, which would be a record of every key press. The release build
    /// keeps nothing.
    private static func journal(_ line: @autoclosure () -> String) {
        #if DEBUG
        Log.journal(line(), in: "palm-taps-journal.txt")
        #endif
    }

    /// What else was going on that would explain the knocks, if anything was.
    private static func disturbance(since: Double) -> String? {
        let now = ProcessInfo.processInfo.systemUptime
        func moved(_ types: [CGEventType]) -> Bool {
            types.contains { now - CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) > since }
        }
        if moved([.keyDown, .keyUp, .flagsChanged]) { return "keys were being pressed" }
        if moved([.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp]) {
            return "a button was clicked"
        }
        if MultitouchBridge.shared.contactsChanged > since { return "a finger landed on or left the trackpad" }
        return nil
    }
}

private extension PalmTapRecognizer.Reason {
    /// The end of "Ignored: …".
    var explanation: String {
        switch self {
        case .alone: "one tap on its own"
        case .rattle: "they came faster than a finger taps"
        case .tooMany: "too many taps in a row"
        case .outOfStep: "the third tap was out of step with the first two"
        case .unlike: "the taps landed in different places"
        case .throughTheDesk: "a bump on the desk, not a tap on the Mac"
        }
    }
}

/// What the taps beside the trackpad are doing right now, for Settings to show. Main thread only.
final class PalmTapFeed: ObservableObject {
    static let shared = PalmTapFeed()

    enum Outcome: Equatable {
        case tap(PalmCount)
        /// Why not, as the end of "Ignored: …".
        case ignored(String)
        case tooSoft
    }

    /// The motion sensor would not open.
    @Published var isDeaf = false
    /// The knocks of the latest try, each as many times as hard as a knock has to be. Under 1 is too soft to count.
    @Published private(set) var knocks: [Double] = []
    @Published private(set) var outcome: Outcome?
    /// A try, once it is clear what came of it, with its knocks in g: what the tour fits the sensitivity to.
    struct Try {
        var strengths: [Double]
        var outcome: Outcome
    }
    let tries = PassthroughSubject<Try, Never>()
    /// The same knocks as `knocks`, in g.
    private var strengths: [Double] = []
    /// How many knocks have been felt in all, to tell a new try from the one before.
    private var felt = 0

    init(knocks: [Double] = [], outcome: Outcome? = nil) {
        self.knocks = knocks
        self.outcome = outcome
    }

    /// `bar` is how hard a knock had to be when this one was felt, in g.
    func knock(_ strength: Double, moving: Bool, bar: Double) {
        if outcome != nil { (knocks, strengths, outcome) = ([], [], nil) }
        knocks.append(strength)
        strengths.append(strength * bar)
        felt += 1
        if moving {
            decide(.ignored("the Mac was being moved"))
        } else if strength < 1 {
            // A tap that is too soft never reaches the recognizer, so no verdict follows. Say so once it has gone quiet.
            let mine = felt
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                guard let self, felt == mine, outcome == nil else { return }
                decide(.tooSoft)
            }
        }
    }

    /// A whole tap, with what became of it.
    func settle(_ knocks: [Double], _ outcome: Outcome, bar: Double) {
        (self.knocks, strengths) = (knocks, knocks.map { $0 * bar })
        decide(outcome)
    }

    private func decide(_ outcome: Outcome) {
        self.outcome = outcome
        tries.send(Try(strengths: strengths, outcome: outcome))
    }

    /// What the latest try came to, in words.
    var summary: String {
        if isDeaf { return "The motion sensor did not answer. Switch taps off and on again." }
        switch outcome {
        case .tap(.double): return "Double tap heard"
        case .tap(.triple): return "Triple tap heard"
        case let .ignored(why): return "Ignored: \(why)"
        case .tooSoft: return "Felt, and too soft to count yet"
        case nil: return knocks.isEmpty ? "Tap the case twice or three times with a fingertip" : "…"
        }
    }

    /// The recognizer turned the knocks down. Only said about knocks that are showing: the rest were explained
    /// away already, by a key or a finger.
    func refused(_ why: String, isAlone: Bool) {
        guard !knocks.isEmpty, outcome == nil else { return }
        decide(isAlone && knocks.contains(where: { $0 < 1 }) ? .tooSoft : .ignored(why))
    }
}
