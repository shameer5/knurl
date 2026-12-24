import Foundation

// Taps on the case beside the trackpad, heard through the Mac's motion sensor.
//
// The sensor gives acceleration and rotation 800 times a second. A tap on the case is a short jolt in both.
// `MotionPairer` lines the two up, `KnockDetector` finds the jolts, and `PalmTapRecognizer` counts them: two in
// a row are a double tap, three a triple tap. Counting is what the sensor does well, because it is a matter of
// when. Where on the case a tap landed shows only in which way the case first swings. That is used to refuse
// knocks that swung it opposite ways, and not to tell one gesture from another.

/// Three numbers along the sensor's axes.
public struct Vec3: Equatable, Sendable {
    public var x, y, z: Double

    public init(_ x: Double, _ y: Double, _ z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    public static let zero = Vec3(0, 0, 0)
    public static func + (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x + b.x, a.y + b.y, a.z + b.z) }
    public static func - (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x - b.x, a.y - b.y, a.z - b.z) }
    public static func * (a: Vec3, k: Double) -> Vec3 { Vec3(a.x * k, a.y * k, a.z * k) }
    public func dot(_ other: Vec3) -> Double { x * other.x + y * other.y + z * other.z }
    public var length: Double { dot(self).squareRoot() }
    /// The same direction, one long. Nothing stays nothing.
    public var unit: Vec3 { length > 0 ? self * (1 / length) : .zero }
}

/// One report from the motion sensor, as it comes off the wire: g from the accelerometer,
/// degrees per second from the gyroscope.
public struct MotionReport: Equatable, Sendable {
    public static let length = 22

    /// Goes up by one with every sample. Each sensor counts from its own start, and starts over after 65 535.
    public var count: UInt32
    public var value: Vec3
    /// A number the sensor hub puts on both sensors' reports. It changes every sixteen samples,
    /// for both at the same sample, which is what lets `MotionPairer` line the two up. It is not a clock:
    /// the same number comes back, sometimes only two changes later.
    public var stamp: UInt32

    public init(count: UInt32, value: Vec3, stamp: UInt32) {
        self.count = count
        self.value = value
        self.stamp = stamp
    }

    /// How far this report's count is ahead of the other's, in the sixteen bits the sensors count in. The next report
    /// of a sensor is one ahead of the one before it, also where the count starts over.
    public func lead(over other: MotionReport) -> UInt16 { UInt16(truncatingIfNeeded: count &- other.count) }

    /// 22 bytes: the count, two spare, three little-endian 16.16 fixed-point numbers, then the stamp.
    public init?<Bytes: RandomAccessCollection>(_ bytes: Bytes) where Bytes.Element == UInt8 {
        guard bytes.count == Self.length else { return nil }
        func word(_ offset: Int) -> UInt32 {
            (0..<4).reduce(UInt32(0)) { word, index in
                word | UInt32(bytes[bytes.index(bytes.startIndex, offsetBy: offset + index)]) << UInt32(8 * index)
            }
        }
        func axis(_ offset: Int) -> Double { Double(Int32(bitPattern: word(offset))) / 65536 }
        count = word(0)
        value = Vec3(axis(6), axis(10), axis(14))
        stamp = word(18)
    }
}

/// Lines up the two sensors. Their reports come eight at a time, each sensor in its own batch, so the order they
/// arrive in says little about which were taken together; the stamp they share says it exactly.
public struct MotionPairer: Sendable {
    public enum Stream: Int, CaseIterable, Sendable {
        case accelerometer, gyroscope
    }

    /// Acceleration and rotation at the same moment.
    public struct Pair: Equatable, Sendable {
        public var push: Vec3
        public var turn: Vec3
    }

    /// Reports waiting for their partner, oldest first, for each sensor.
    private var waiting: [[MotionReport]] = [[], []]
    private var lastStamp: [UInt32?] = [nil, nil]
    /// Where each sensor's stamp last changed.
    private var edges: [[MotionReport]] = [[], []]
    private var sinceEdge = [0, 0]
    /// How far the accelerometer's count runs ahead of the gyroscope's for the same moment. The sensors count
    /// in sixteen bits, so this is kept in sixteen.
    private var offset: UInt16?
    /// An offset that one change of stamp has said and the next has not yet said again.
    private var doubted: UInt16?
    private var byArrival = false

    /// A sensor that has gone this many reports without its stamp changing does not have one.
    static let patience = 200
    private static let longestWait = 64

    public init() {}

    /// Returns the pairs this report completes, oldest first.
    public mutating func feed(_ stream: Stream, _ report: MotionReport) -> [Pair] {
        let me = stream.rawValue, other = 1 - me
        sinceEdge[me] += 1
        if let last = lastStamp[me], last != report.stamp {
            sinceEdge[me] = 0
            edges[me] = Array((edges[me] + [report]).suffix(2))
            // The other sensor's stamp changed to the same number at the same moment.
            if let match = edges[other].last(where: { $0.stamp == report.stamp }) {
                let said = me == 0 ? report.lead(over: match) : match.lead(over: report)
                // One change in twenty brings back the number from two changes before, and then the match is
                // with the other sensor's older report, 32 samples out. Acting on that threw away the eight
                // samples in hand, 333 of them in 22 seconds, the start of a tap among them. The sensors do
                // not drift apart, so a new offset is believed once two changes in a row have said it.
                if offset == nil || said == offset || said == doubted {
                    (offset, doubted) = (said, nil)
                } else {
                    doubted = said
                }
                byArrival = false
            }
        }
        lastStamp[me] = report.stamp
        waiting[me].append(report)
        if waiting[me].count > Self.longestWait { waiting[me].removeFirst() }

        if offset == nil, !byArrival, sinceEdge[0] >= Self.patience {
            // ponytail: no stamp to go by, so the newest of each are taken to belong together.
            // That is right to within a batch, ten milliseconds.
            byArrival = true
            waiting = [[], []]
        }

        var pairs: [Pair] = []
        while let push = waiting[0].first, let turn = waiting[1].first {
            // Above zero: the accelerometer's report is newer than the one that belongs to this turn.
            let lead = offset.map { Int16(bitPattern: push.lead(over: turn) &- $0) } ?? 0
            guard offset != nil || byArrival else { break }
            if lead <= 0 { waiting[0].removeFirst() }
            if lead >= 0 { waiting[1].removeFirst() }
            if lead == 0 { pairs.append(Pair(push: push.value, turn: turn.value)) }
        }
        return pairs
    }
}

/// One jolt of the case.
public struct Knock: Equatable, Sendable {
    /// When it began, in seconds of samples.
    public var time: Double
    /// The furthest acceleration moved within five milliseconds, in g.
    public var strength: Double
    /// The fastest the case turned, in degrees per second. Zero if it did not turn enough to tell.
    public var turn: Double
    /// Which way the case first moved: three numbers for the push sideways, three for the turn, each a direction
    /// one long. A part is all zeros if there was too little of it to tell.
    public var signature: [Double]
    /// The sharpest the case turned as the knock landed: the gyroscope's largest single reading, in degrees per
    /// second. A tap on the case snaps it round; a knock that comes up through the desk turns it slowly.
    /// A knock nobody measured is held to nothing.
    public var snap: Double

    public init(time: Double, strength: Double, turn: Double, signature: [Double], snap: Double = .infinity) {
        self.time = time
        self.strength = strength
        self.turn = turn
        self.signature = signature
        self.snap = snap
    }
}

public extension Knock {
    /// How alike two knocks moved the case, from −1 (opposite ways) to 1 (the same way).
    func likeness(to other: Knock) -> Double { Signature.likeness(signature, other.signature) }
}

/// Every number here was measured on a MacBook Air lying on a desk. The note "What the motion sensor says" in
/// `Sources/Knurl/Dev/Glossary.swift` says how.
public struct KnockConfig: Equatable, Sendable {
    /// Samples a second.
    public var sampleRate = 800.0
    /// A jolt is how far acceleration moved over this many samples. The accelerometer smooths away anything faster
    /// than about fifty times a second, so a knock shows as a swing that takes a few samples: over four of them,
    /// five milliseconds, a real knock moved 0.024 g and the resting sensor 0.002 g at most ninety-nine times in a hundred.
    public var span = 4
    /// The least jolt that starts a knock, in g. Five times what the resting sensor does, and under half of the knock that was measured.
    public var threshold = 0.010
    /// A knock must also stand this many times above the jolts the case makes when nothing is tapping it:
    /// on a train or beside a loudspeaker the bar rises by itself.
    public var floorFactor = 8.0
    /// And this many times above what the case was still doing ten milliseconds earlier. A knock leaves the case
    /// bouncing on its feet for a tenth of a second, and that bouncing is not a new knock; a second tap on top of it is.
    public var overRinging = 2.0
    /// How long a knock is listened to, in seconds: its strength is the largest jolt in here.
    public var length = 0.030
    /// Nothing is heard this soon after the sensor starts.
    public var warmUp = 0.5
    /// A turn slower than this, in degrees per second averaged over ten milliseconds, is not told apart from the
    /// gyroscope's noise, which reached 0.29 in twelve seconds of rest.
    public var leastTurn = 0.35
    /// One reading of the gyroscope smaller than this, in degrees per second, is not told apart from its noise
    /// either: in the quietest second of four recordings a resting reading strayed 0.30 to 0.41 from the average.
    public var leastSwing = 0.5
    /// The gyroscope shows a knock before the accelerometer does, which smooths what it reports: its swing began
    /// 12 to 17 milliseconds before the knock in every tap that was recorded. It is looked for from this long before.
    public var lead = 0.030
    /// A push sideways smaller than this, in g, says nothing either: the resting sensor reaches 0.002.
    public var leastSideways = 0.003
    /// A Mac that is being carried is not listened to: its acceleration, smoothed over a tenth of a second, may
    /// not stray from its own one-second average by more than this, in g. At rest it strays by 0.001.
    public var stillness = 0.02

    /// The threshold never goes below this, whatever the sensitivity: three times the resting sensor's jolts.
    public static let leastThreshold = 0.006

    public init() {}

    /// The detector's settings at a sensitivity: above 1 softer taps count, below 1 only harder ones.
    public static func fitted(sensitivity: Double) -> KnockConfig {
        var config = KnockConfig()
        config.threshold = max(leastThreshold, config.threshold / max(sensitivity, 0.01))
        return config
    }
}

/// How hard a knock has to be, set from the taps somebody actually makes.
///
/// The bar goes well under the softest of them, so that an ordinary tap clears it with room to spare, and stays
/// within what the sensitivity setting can say.
public struct TapFit: Equatable, Sendable {
    /// What the sensitivity setting should be.
    public var sensitivity: Double
    /// The softest of the taps it was fitted to, in g.
    public var softest: Double
    /// How hard a knock has to be at that sensitivity, in g.
    public var bar: Double { KnockConfig.fitted(sensitivity: sensitivity).threshold }

    /// Three double taps.
    public static let knocksNeeded = 6
    /// Only the latest count, so that the fit follows a hand as it settles.
    public static let knocksKept = 12
    /// A knock under this share of the middle one is not one of the taps: a finger settling, the case ringing.
    public static let strayShare = 1.0 / 3
    /// The bar is put at this share of the softest tap. The usual bar was tuned to taps 2.7 times its size.
    public static let share = 0.4

    /// `strengths` are knocks in g, oldest first.
    public static func from(_ strengths: [Double]) -> TapFit? {
        let latest = strengths.suffix(knocksKept).sorted()
        guard latest.count >= knocksNeeded else { return nil }
        let middle = latest[latest.count / 2]
        guard let softest = latest.first(where: { $0 >= middle * strayShare }), softest > 0 else { return nil }
        // Counted in whole notches and divided, so that the result is the number the slider itself would give.
        let notches = (1 / KnurlSettings.Limits.palmSensitivityStep).rounded()
        let wanted = KnockConfig().threshold / (softest * share)
        return TapFit(sensitivity: ((wanted * notches).rounded() / notches).clamped(to: KnurlSettings.Limits.palmSensitivity),
                      softest: softest)
    }
}

/// Finds knocks in the motion sensor's samples. Feed it every pair, in order.
public struct KnockDetector: Sendable {
    public var config: KnockConfig

    private var pushes = Ring(capacity: 64, of: Vec3.zero)
    private var turns = Ring(capacity: 64, of: Vec3.zero)
    private var samples = 0
    /// The usual jolt when nothing is tapping: a slow average.
    private var floor = 0.0
    /// What the case is doing right now: the latest jolts, fading over a twentieth of a second.
    private var ringing = 0.0
    private var ringings = Ring(capacity: 16, of: 0.0)
    /// Acceleration smoothed over a tenth of a second and over a second, and the furthest the two have been apart lately.
    private var level = Vec3.zero
    private var steady = Vec3.zero
    private var unrest = 0.0
    /// What the gyroscope reads when nothing turns.
    private var turnRest = Vec3.zero
    private var open: Open?

    private struct Open {
        var start: Int
        /// Acceleration just before the knock.
        var rest: Vec3
        var peak: Double
    }

    public init(config: KnockConfig = KnockConfig()) {
        self.config = config
    }

    /// Seconds of samples so far. Every time in a `Knock` is on this clock.
    public var time: Double { Double(samples) / config.sampleRate }
    /// The usual jolt lately, in g. For showing what the sensor hears.
    public var background: Double { floor }
    /// Whether the Mac is lying still, as opposed to being carried or shifted about.
    public var isStill: Bool { unrest < config.stillness }

    private func count(_ seconds: Double) -> Int { max(1, Int((seconds * config.sampleRate).rounded())) }

    /// Returns a knock once it has been heard out, `config.length` after it began.
    public mutating func feed(push: Vec3, turn: Vec3) -> Knock? {
        let index = samples
        samples += 1
        pushes.push(push)
        turns.push(turn)
        let jolt = pushes.count > config.span ? (push - pushes[back: config.span + 1]).length : 0
        let wasRinging = ringings.count >= 9 ? ringings[back: 9] : 0
        ringing = max(jolt, ringing * (1 - 20 / config.sampleRate))
        ringings.push(ringing)

        // A plain average for the first second, a second of memory after that.
        let slow = 1 / Double(min(index + 1, Int(config.sampleRate)))
        steady = steady + (push - steady) * slow
        level = level + (push - level) * max(slow, 10 / config.sampleRate)
        unrest = max((level - steady).length, unrest * (1 - 2 / config.sampleRate))

        if var knock = open {
            knock.peak = max(knock.peak, jolt)
            open = knock
            guard index - knock.start + 1 >= count(config.length) else { return nil }
            open = nil
            return finish(knock)
        }
        if index >= count(config.warmUp),
           jolt > max(config.threshold, config.floorFactor * floor, config.overRinging * wasRinging) {
            open = Open(start: index, rest: mean(of: pushes, back: (config.span + 3)...(config.span + 10)), peak: jolt)
            return nil
        }
        // What the sensor does when nothing is tapping it, learned from the quiet samples only.
        floor += (min(jolt, config.threshold) - floor) * slow
        turnRest = turnRest + (turn - turnRest) * slow
        return nil
    }

    private func finish(_ knock: Open) -> Knock {
        let heard = count(config.length)
        // Sideways only: every tap pushes the case down, so down says nothing about where it landed.
        let sideways = (1...(heard + config.span + 2)).reversed().map { back -> Vec3 in
            let moved = pushes[back: back] - knock.rest
            return Vec3(moved.x, moved.y, 0)
        }
        let push = Self.firstMotion(sideways, least: config.leastSideways)

        // How fast the case turned as the tap landed. Eight samples are averaged, which takes the gyroscope's
        // noise down to a third, and the turn is looked for from twenty milliseconds before the knock.
        var turn = Vec3.zero
        for newest in 1...(heard + 9) {
            let pulse = mean(of: turns, back: newest...(newest + 7)) - turnRest
            if pulse.length > turn.length { turn = pulse }
        }

        // Which way it turned is read from the single readings. The case answers a tap with one sharp swing of
        // two or three samples and then swings back as far or further, so the average points now one way and
        // now the other for taps on one spot. The first swing points the same way every time.
        let swings = (1...min(heard + count(config.lead), turns.count)).reversed().map { turns[back: $0] - turnRest }
        let snap = swings.map(\.length).max() ?? 0
        let way = Self.firstSwing(swings, least: config.leastSwing)
        // A soft tap's average is lost in the noise while its sharpest reading still stands well clear of it.
        if turn.length < config.leastTurn, snap < config.leastSwing { turn = .zero }
        return Knock(time: Double(knock.start) / config.sampleRate, strength: knock.peak, turn: turn.length,
                     signature: [push.x, push.y, push.z, way.x, way.y, way.z], snap: snap)
    }

    private func mean(of ring: Ring<Vec3>, back range: ClosedRange<Int>) -> Vec3 {
        range.reduce(Vec3.zero) { $0 + ring[back: $1] } * (1 / Double(range.count))
    }

    /// The way a burst first swings: from where it reaches a quarter of its size to its first peak.
    /// Later swings go back and forth; the first one says which way the case was pushed.
    ///
    /// The quarter, here and in `firstSwing`, was tried against the six recordings of 23 December 2026 from a
    /// MacBook Air (13-inch, M4), with the same number in both places. An eighth refuses one of the 23 taps.
    /// A half reads them as a quarter does: 23 taps and one mistake. So they rule out an eighth, and do not
    /// tell a quarter from a half. Nothing between an eighth and a quarter was tried.
    static func firstMotion(_ burst: [Vec3], least: Double) -> Vec3 {
        let sizes = burst.map(\.length)
        guard let peak = sizes.max(), peak > least, let start = sizes.firstIndex(where: { $0 >= peak * 0.25 }) else {
            return .zero
        }
        var end = start
        while end + 1 < sizes.count, sizes[end + 1] >= sizes[end] { end += 1 }
        return burst[start...end].reduce(Vec3.zero, +).unit
    }

    /// The way a burst of turning first swings: from the first reading that stands clear of the noise and of
    /// the burst's own beginnings, for as long as the readings keep turning that way.
    static func firstSwing(_ burst: [Vec3], least: Double) -> Vec3 {
        guard let peak = burst.map(\.length).max(), peak >= least,
              let start = burst.firstIndex(where: { $0.length >= max(least, peak * 0.25) }) else { return .zero }
        var swing = burst[start]
        for reading in burst[(start + 1)...] {
            guard reading.dot(swing) > 0 else { break }
            swing = swing + reading
        }
        return swing.unit
    }
}

/// The newest few of something.
private struct Ring<Element: Sendable>: Sendable {
    private var items: [Element]
    private var next = 0
    private(set) var count = 0

    init(capacity: Int, of empty: Element) {
        items = Array(repeating: empty, count: capacity)
    }

    mutating func push(_ item: Element) {
        items[next] = item
        next = (next + 1) % items.count
        count = min(count + 1, items.count)
    }

    /// `back` 1 is the newest.
    subscript(back back: Int) -> Element {
        items[(next - back % items.count + items.count) % items.count]
    }
}

/// How many knocks a tap on the case has.
public enum PalmCount: Int, Codable, CaseIterable, Sendable {
    case double = 2, triple = 3
}

/// Two or three knocks on the case in a row.
public struct PalmTap: Equatable, Sendable {
    public var count: PalmCount
    /// When its first knock began, and when it was accepted, on the detector's clock.
    public var first: Double
    public var time: Double
    public var knocks: [Knock]

    public init(count: PalmCount, first: Double, time: Double, knocks: [Knock]) {
        self.count = count
        self.first = first
        self.time = time
        self.knocks = knocks
    }
}

public struct PalmTapConfig: Equatable, Sendable {
    /// Neighbouring knocks are at least and at most this far apart, in seconds. Half a second is also the
    /// longest the Mac allows between the clicks of a double click.
    public var minGap = 0.10
    public var maxGap = 0.50
    /// The case must be quiet this long before the first knock.
    public var quietBefore = 0.30
    /// And this long after the last, once the tap has as many knocks as it may have.
    public var settle = 0.15
    /// The most knocks a tap may have. Three while a triple tap does something. Two otherwise, which lets a
    /// double tap answer without waiting to see whether a third knock follows.
    public var most = 3
    /// After two knocks a third is waited for this many times as long as the gap between them: people tap evenly.
    public var patience = 1.6
    /// And a third that follows sooner than that gap divided by this is out of step with the first two.
    public var haste = 2.5
    /// A knock with less than this share of the strength of the strongest in its tap is not part of it. A hand
    /// shifting on the case, or a bump on the desk, neither spoils a tap nor counts as one of its knocks.
    public var share = 1.0 / 3
    /// Neighbouring knocks must be at least this alike (−1 opposite, 1 the same): one finger on one spot tips
    /// the case the same way each time. Below zero, because a soft tap's direction is read through the
    /// sensor's noise and two taps on one spot can come out a right angle apart; taps on opposite sides of
    /// the case come out opposite.
    public var alike = -0.5
    /// A tap on the case snaps it round: in the 57 knocks of the recorded taps the gyroscope's sharpest reading came to 87 degrees
    /// per second or more for each g of the knock. A knock on the desk reaches the Mac through its feet and
    /// turns it slowly: 19 to 46 in 19 of 21, and 58 and 85 in the other two. A knock under this many is not a
    /// tap on the case, and one such knock is enough to say the others were not either.
    public var leastSnap = 50.0
    /// A knock reaches the recognizer this long after it began, because the detector hears it out first.
    public var hearing = 0.04

    public init() {}
}

/// Counts knocks: two in a row are a double tap, three a triple tap.
public struct PalmTapRecognizer: Sendable {
    public enum Reason: String, Sendable {
        /// One knock and no second.
        case alone
        /// Knocks closer together than a finger taps: a rattle, drumming.
        case rattle
        /// More knocks than a tap has.
        case tooMany
        /// A third knock out of step with the first two.
        case outOfStep
        /// The knocks moved the case in different ways: not one finger on one spot.
        case unlike
        /// The case was jolted but did not tip, or a knock was hard for how little it snapped the case round.
        /// A tap on the case does both; a bump that comes up through the desk does neither.
        case throughTheDesk
    }

    public enum Verdict: Equatable, Sendable {
        case tap(PalmTap)
        case ignored(Reason)
    }

    public var config: PalmTapConfig

    /// The knocks of the tap that is being made.
    private var pending: [Knock] = []
    /// The latest knock that was not shrugged off as a stray: when it was, and how strong.
    private var last = (time: -Double.infinity, strength: 0.0)
    /// What `knock` decided, for `poll` to hand over.
    private var decided: Verdict?
    /// The knocks that the latest verdict is about, oldest first: the run and, if one knock broke it off, that one.
    /// Strays are not among them, nor is a knock that came once the run was over.
    public private(set) var judged: [Knock] = []

    public init(config: PalmTapConfig = PalmTapConfig()) {
        self.config = config
    }

    /// How long after its latest knock the tap that is being made stays open to one more.
    private var wait: Double {
        if pending.count >= config.most { return config.settle }
        guard pending.count >= 2 else { return config.maxGap }
        let gap = pending[pending.count - 1].time - pending[pending.count - 2].time
        return min(config.maxGap, max(config.settle, gap * config.patience))
    }

    public mutating func knock(_ knock: Knock) {
        // A knock that comes after the wait is over belongs to no tap that was being made.
        if let latest = pending.last, knock.time - latest.time > wait { decided = close(at: knock.time) }

        guard let strongest = pending.map(\.strength).max() else {
            // A tap starts in quiet. Knocks that were faint beside this one do not count against that.
            let quiet = knock.time - last.time >= config.quietBefore || last.strength < knock.strength * config.share
            last = (knock.time, knock.strength)
            if quiet { pending = [knock] }
            return
        }
        // Faint beside the tap's knocks: a stray, neither counted nor held against the tap.
        if knock.strength < strongest * config.share { return }
        last = (knock.time, knock.strength)
        // The other way round: what came before was the stray, and the tap starts here.
        if strongest < knock.strength * config.share {
            pending = [knock]
            return
        }
        let gap = knock.time - pending[pending.count - 1].time
        if gap < config.minGap {
            refuse(.rattle, at: knock)
        } else if pending.count >= config.most {
            refuse(.tooMany, at: knock)
        } else if pending.count == 2, gap * config.haste < pending[1].time - pending[0].time {
            refuse(.outOfStep, at: knock)
        } else {
            pending.append(knock)
        }
    }

    private mutating func refuse(_ reason: Reason, at knock: Knock) {
        judged = pending + [knock]
        pending = []
        decided = .ignored(reason)
    }

    /// Call with the detector's time as samples come in. A tap is accepted once the case has stayed quiet after it.
    /// `still` is the detector's word on whether the Mac is lying still: one that is being moved is not being tapped.
    public mutating func poll(at time: Double, still: Bool = true) -> Verdict? {
        guard still else {
            pending = []
            decided = nil
            // Nothing starts until it has lain quiet again, however hard the next knock.
            last = (time, .infinity)
            return nil
        }
        if let verdict = decided {
            decided = nil
            return verdict
        }
        guard let latest = pending.last, time - latest.time >= wait + config.hearing else { return nil }
        return close(at: time)
    }

    /// The verdict on the knocks collected so far.
    private mutating func close(at time: Double) -> Verdict {
        let knocks = pending
        judged = knocks
        pending = []
        guard let count = PalmCount(rawValue: knocks.count) else { return .ignored(.alone) }
        guard knocks.contains(where: { $0.turn > 0 }),
              !knocks.contains(where: { $0.snap < $0.strength * config.leastSnap }) else { return .ignored(.throughTheDesk) }
        for (one, next) in zip(knocks, knocks.dropFirst()) where one.likeness(to: next) < config.alike {
            return .ignored(.unlike)
        }
        return .tap(PalmTap(count: count, first: knocks[0].time, time: time, knocks: knocks))
    }
}

/// Keeps one gesture from running an action twice. A corner tap also jolts the case, and two things can be set
/// to the same action; whatever the detectors make of that, the same action from another place within
/// `window` seconds is the same gesture heard twice.
public struct RepeatGuard: Sendable {
    /// How far apart in time two gestures may be and still be one.
    public var window = 0.5
    private var recent: [(action: CornerAction, slot: ActionSlot, span: ClosedRange<Double>)] = []

    public init() {}

    /// Whether `action` may run for `slot`, for a gesture that lasted over `span`. Remembers it if so.
    ///
    /// A tap on the case is accepted well after its last knock, so the two are compared by when they happened,
    /// not by when they were heard. One gesture is heard in two places at most: the echo of an action that ran
    /// is refused once and then forgotten, so that the same place again is never swallowed with it.
    public mutating func allows(_ action: CornerAction, from slot: ActionSlot, over span: ClosedRange<Double>) -> Bool {
        if let echo = recent.firstIndex(where: {
            $0.action == action && $0.slot != slot
                && span.lowerBound - $0.span.upperBound < window && $0.span.lowerBound - span.upperBound < window
        }) {
            recent.remove(at: echo)
            return false
        }
        recent.append((action, slot, span))
        if recent.count > 8 { recent.removeFirst() }
        return true
    }

    public mutating func allows(_ action: CornerAction, from slot: ActionSlot, at time: Double) -> Bool {
        allows(action, from: slot, over: time...time)
    }
}

/// A knock's signature is two directions: the push in its first three numbers, the turn in its last three.
enum Signature {
    private static func parts(_ signature: [Double]) -> [Vec3] {
        guard signature.count == 6 else { return [.zero, .zero] }
        return [Vec3(signature[0], signature[1], signature[2]), Vec3(signature[3], signature[4], signature[5])]
    }

    /// From −1 (opposite) to 1 (the same), over the parts that both have.
    static func likeness(_ a: [Double], _ b: [Double]) -> Double {
        var total = 0.0, counted = 0.0
        for index in 0..<2 {
            let (one, other) = (parts(a)[index], parts(b)[index])
            guard one != .zero, other != .zero else { continue }
            total += one.unit.dot(other.unit)
            counted += 1
        }
        return counted > 0 ? total / counted : 0
    }
}
