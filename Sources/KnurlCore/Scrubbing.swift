import Foundation

/// How far a slide moves the playhead. A slow finger moves it a little, the same in a song and in a film, to go
/// back over a few words. A fast one covers a stretch that grows with the track, to get somewhere else in it.
///
/// The numbers are a choice of feel. The two speeds stand either side of an ordinary slide of a finger: in the
/// touches saved on 19 December 2026 on a MacBook Air M4, half the strokes were faster than 175 mm/s at their
/// fastest and one in four was faster than 238. docs/how-it-works.md has a table of what they come to.
public enum ScrubFeel {
    /// Seconds of track for each millimetre of a finger that moves at `slow` or slower.
    public static let fine = 0.5
    /// In millimetres a second. From `fast` on, the whole edge is worth `reach`.
    public static let slow = 30.0, fast = 250.0
    /// Up to this length, in seconds, a fast slide along the whole edge covers the whole track.
    public static let whole = 400.0

    /// How much of a track a fast slide along the whole edge covers: all of a song, and of anything longer than
    /// `whole` the geometric mean of the two. That is 16 minutes of a 40-minute episode and 28 of a two-hour film.
    public static func reach(of length: Double) -> Double {
        min(length, (whole * length).squareRoot())
    }

    /// Seconds of track for a millimetre of finger moving at `speed`, in millimetres a second.
    public static func secondsPerMM(at speed: Double, length: Double, edgeMM: Double) -> Double {
        let coarse = reach(of: length) / edgeMM
        // A clip of a few seconds has nothing finer than the whole edge for the whole of it.
        let fine = min(fine, coarse)
        // By ratio and not by difference: the two can be fiftyfold apart, and halfway by difference is nearly all the way.
        let along = (log(max(speed, slow) / slow) / log(fast / slow)).clamped(to: 0...1)
        let eased = along * along * (3 - 2 * along)
        return fine * pow(coarse / fine, eased)
    }
}

/// How fast a finger slides, from how far it came in the last twentieth of a second. One frame alone is too rough:
/// they are 8 ms apart, and a fast finger moves 2 mm in one.
struct SlideSpeed {
    private static let window = 0.05
    private var samples: [(time: Double, along: Double)]

    init(at time: Double) { samples = [(time, 0)] }

    /// The finger is `along` millimetres from where the slide began. Returns millimetres a second.
    mutating func moved(to along: Double, at time: Double) -> Double {
        samples.append((time, along))
        // The oldest one kept is the newest that is old enough: a finger that rests sends nothing, so the last
        // sign of it may be seconds old, and a flick out of a rest starts slowly.
        while samples.count > 2, time - samples[1].time >= Self.window { samples.removeFirst() }
        return abs(along - samples[0].along) / max(time - samples[0].time, 0.001)
    }
}

/// Where a player is in its track while a finger slides. The player is not asked for that again: a track that plays
/// runs on with the clock, so this does too.
public struct Playhead: Equatable, Sendable {
    public let length: Double
    public private(set) var isPlaying: Bool
    /// Where a slide can take it. It stops short of the end, because there a player goes on to the next track, and
    /// there is no sliding back from that. How short is a choice of feel: time enough to pull a finger back.
    private let range: ClosedRange<Double>
    private var place: Double
    private var asOf: Double

    /// A player that counts in `wholeSeconds` goes to the nearest one, so it is kept a whole one short of the end.
    init(_ reading: PlayerReading, earliest: Double, wholeSeconds: Bool = false, at time: Double) {
        length = reading.length
        isPlaying = reading.isPlaying
        let latest = max(0, reading.length - max(min(2, reading.length / 10), wholeSeconds ? 1 : 0))
        range = min(earliest, latest)...latest
        place = reading.position
        asOf = time
    }

    /// In seconds from the start.
    public func place(at time: Double) -> Double {
        isPlaying ? min(length, place + max(0, time - asOf)) : place
    }

    /// 0…1 of what a slide can reach, for the meter and the ticks.
    public func share(at time: Double) -> Double {
        guard range.lowerBound < range.upperBound else { return 0 }
        return ((place(at: time) - range.lowerBound) / (range.upperBound - range.lowerBound)).clamped(to: 0...1)
    }

    /// The last place that a slide can take it to, in seconds from the start.
    var latest: Double { range.upperBound }

    /// The track has played to its end since the player was asked. Whatever plays now is another one.
    public func hasRunOut(at time: Double) -> Bool { isPlaying && place(at: time) >= length }

    /// Returns what went past an end, in seconds.
    mutating func move(by seconds: Double, at time: Double) -> Double {
        let now = place(at: time)
        let wanted = now + seconds
        // Playing may have taken it past where a slide can. It is not thrown back for that.
        place = wanted.clamped(to: min(now, range.lowerBound)...max(now, range.upperBound))
        asOf = time
        return wanted - place
    }

    mutating func put(at place: Double, at time: Double) {
        self.place = place.clamped(to: range)
        asOf = time
    }

    /// It stands still from here on, or runs.
    mutating func set(isPlaying: Bool, at time: Double) {
        place = place(at: time)
        asOf = time
        self.isPlaying = isPlaying
    }

    /// 0:42, 12:05, 1:02:03, the way players write it.
    public static func text(_ seconds: Double) -> String {
        let whole = Int(min(max(0, seconds), PlayerReading.longest))
        let (hours, minutes, rest) = (whole / 3600, whole / 60 % 60, whole % 60)
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%d:%02d", minutes, rest)
    }
}

/// One slide along an edge set to the playback position, from the finger landing to the last word to the player.
/// Pure like the recognizers: times are handed in, and it says what to send and never sends.
public struct ScrubSlide {
    public enum Step: Equatable, Sendable {
        /// Tell the player to go here, in seconds from the start.
        case send(Double)
        /// Nothing for now. Ask again after so many seconds, or, with nil, once the finger has moved or lifted.
        case wait(Double?)
        case over
    }

    /// How far a finger has to be from where it last counted before it counts as having moved, in millimetres.
    /// The touches saved on 19 December 2026 hold eleven rests of a finger, and in the longest wander among them
    /// it went 0.51 mm. Without this a finger that holds still would make the music jump twice a second.
    public static let slackMM = 0.5

    /// How long after the finger has lifted a slide can still begin to move the player, in seconds. A choice of feel: a
    /// flick can be over before any player has answered, but a film that jumps two seconds after it has jumped by itself.
    public static let patience = 1.0

    /// nil until the player has answered, and for good if that was too late.
    public private(set) var playhead: Playhead?
    /// How far past an end the finger has pushed, as a share of the edge. For the meter, as with a level.
    public private(set) var overshoot = 0.0

    private struct Move { let mm: Double, speed: Double, position: Double }

    private let edgeMM: Double
    private let mode: SlideMode
    private let sensitivity: Double
    private var speed: SlideSpeed
    private var along = 0.0
    private var counted = 0.0
    /// What the finger did before the player had answered.
    private var early: [Move] = []
    private var ticks = TickGate(level: 0)
    private var interval = 0.0
    private var lastSent = -Double.infinity
    private var unsent = false
    private var liftedAt: Double?
    private var isLifted: Bool { liftedAt != nil }

    /// `edgeMM` is the part of the edge that a finger can use. `time` is when the slide began.
    public init(edgeMM: Double, mode: SlideMode, sensitivity: Double, at time: Double) {
        self.edgeMM = edgeMM
        self.mode = mode
        self.sensitivity = sensitivity
        speed = SlideSpeed(at: time)
    }

    /// The finger moved by a share of the edge, as the recognizer reports it, and is now at `position` on it.
    public mutating func moved(by share: Double, to position: Double, at time: Double) -> TickGate.Tick? {
        along += share * edgeMM
        let speed = speed.moved(to: along, at: time)
        guard abs(along - counted) > Self.slackMM else { return nil }
        let move = Move(mm: along - counted, speed: speed, position: position)
        counted = along
        guard playhead != nil else {
            early.append(move)
            return nil
        }
        return apply(move, at: time)
    }

    /// The player has said where it was at `time`. What the finger has done so far counts from there.
    public mutating func answered(_ reading: PlayerReading, by player: Player, at time: Double) {
        guard !isTooLate(at: time) else { return }
        let playhead = Playhead(reading, earliest: player.earliest, wholeSeconds: player.position.kind == .integer, at: time)
        self.playhead = playhead
        interval = player.interval
        ticks = TickGate(level: playhead.share(at: time))
        for move in early { _ = apply(move, at: time) }
        early = []
    }

    /// The player has said again whether it plays. Somebody may have paused it under the finger, or set it going, and a
    /// film that has come to its end stands there.
    public mutating func heard(isPlaying: Bool, at time: Double) { playhead?.set(isPlaying: isPlaying, at: time) }

    public mutating func lifted(at time: Double) { liftedAt = time }

    /// Whether the finger has been gone for so long that nobody would know any more what moved the playhead.
    public func isTooLate(at time: Double) -> Bool { liftedAt.map { time - $0 > Self.patience } ?? false }

    /// What to do now. `send` counts as done, so the next step is asked for once the player has taken it: one
    /// message is under way at a time, and none leaves sooner than the player's interval after the last. The place
    /// is worked out as it is sent, so only the newest one ever is. Once the finger has lifted, nothing waits for
    /// the clock any more.
    public mutating func step(at time: Double) -> Step {
        guard let playhead else { return isLifted ? .over : .wait(nil) }
        // One that the player has been following is another matter: it ends where the finger left it.
        if lastSent == -.infinity, isTooLate(at: time) { return .over }
        if unsent, !playhead.hasRunOut(at: time) {
            let wait = lastSent + interval - time
            if wait > 0, !isLifted { return .wait(wait) }
            unsent = false
            lastSent = time
            return .send(playhead.place(at: time))
        }
        return isLifted ? .over : .wait(nil)
    }

    private mutating func apply(_ move: Move, at time: Double) -> TickGate.Tick? {
        guard var playhead, !playhead.hasRunOut(at: time) else { return nil }
        switch mode {
        case .relative:
            let gain = ScrubFeel.secondsPerMM(at: move.speed, length: playhead.length, edgeMM: edgeMM)
            let past = playhead.move(by: move.mm * gain * sensitivity, at: time)
            overshoot = past == 0 ? 0 : (overshoot + move.mm / edgeMM).clamped(to: -0.3...0.3)
        case .absolute:
            playhead.put(at: move.position * playhead.length, at: time)
            overshoot = 0
        }
        self.playhead = playhead
        unsent = true
        return ticks.move(to: playhead.share(at: time))
    }
}
