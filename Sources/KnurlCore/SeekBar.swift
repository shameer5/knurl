import Foundation

/// The slider that a page's player shows for where its video is, as the browser tells it through Accessibility.
/// Knurl asks no page for its address or its title, so it cannot know whose player it is looking at. It goes by what
/// the slider says of itself, and takes for a seek bar only one whose words tell two times, and whose numbers, where
/// it has any, tell the same.
public enum SeekBar {
    /// What a slider says of itself: where it stands between its least and its most, its own words for that, and how
    /// wide it is on the screen. The words are read for their digits and kept nowhere.
    public struct Said: Equatable, Sendable {
        public var value: Double
        public var least: Double
        public var most: Double
        public var says: String
        public var width: Double

        public init(value: Double, least: Double, most: Double, says: String, width: Double) {
            self.value = value
            self.least = least
            self.most = most
            self.says = says
            self.width = width
        }
    }

    /// The longest words that are read, in UTF-16 units, the most numbers in them and the most digits in one. Two
    /// times are at most six numbers. A page can write anything it likes there, and words that are longer are not
    /// read at all.
    private static let longest = 200, mostNumbers = 6, mostDigits = 6
    /// What may stand alone between two digits of one number: a point, a comma, an apostrophe or a space, as in
    /// 3.5, 1,000, 1'000 and 1 000, and what Arabic writes for the first two.
    private static let within: Set<Unicode.Scalar> = [".", ",", "'", "\u{2019}", " ", "\u{A0}", "\u{2009}", "\u{202F}", "\u{66B}", "\u{66C}"]

    /// Where the video is and how long it is, if this slider is a seek bar that says so. Whether it plays is not for
    /// a slider to say.
    ///
    /// Its words have to hold two times and nothing else that counts: the time gone and the whole, the whole in
    /// minutes and seconds at least. Only digits are read, so the language does not matter. And the numbers have to
    /// agree with the words. Either the slider counts in seconds and ends at the whole, as YouTube's does with
    /// "0 Minutes 25 Seconds of 10 Minutes 34 Seconds" and 25 of 634. Or it counts a share and stands at the same share
    /// as the two times, as one does that says "0:45 of 6:00" at 12.5 of 100.
    ///
    /// A slider that counts in seconds also says how its words are meant, so there a part of a time may be left out
    /// for being nought, as the W3C's own example of a seek slider does with "1 Minute 30 Seconds of 5 Minutes" at 90
    /// of 300.
    ///
    /// A browser may give a page's sliders no numbers at all until a screen reader is switched on, and their words all
    /// the same. Both ends are nought then, and the words alone are gone by.
    /// ponytail: a slider that is no seek bar and says two clock times, "9:00 to 17:00", is taken for one there. If
    /// that ever happens, ask such a slider for what it is called as well.
    /// ponytail: and words alone that leave out a part are parted in the wrong place, "1 Minute 30 Seconds of
    /// 5 Minutes" into 1 s of 30:05. Only a number, or the name of a unit in every language, would say otherwise.
    /// ponytail: a time whose parts stand apart by a point, a comma or one space, "10.34" or "10 34", is one number
    /// here and no time, so that 3.5 of 5.0 and 1,000 of 5,000 are none either. Such a bar is left to the keys.
    public static func reading(of said: Said, isPlaying: Bool = false) -> PlayerReading? {
        let wordsAlone = said.least == 0 && said.most == 0
        let span = said.most - said.least, now = said.value - said.least
        guard wordsAlone || span.isFinite && now.isFinite && span > 0, let numbers = numbers(in: said.says) else { return nil }
        // In seconds first: "10 Minutes of 1 Hour 30 Minutes" at 600 of 5400 stands at the same share as 10 s of 1:30.
        if !wordsAlone {
            for gone in [numbers.count / 2, 1, 2, 3] where (1...3).contains(gone) && (1...3).contains(numbers.count - gone) {
                guard let length = times(numbers[gone...], isWhole: true).first(where: { $0 > 0 && abs($0 - span) <= 1 }),
                      times(numbers[..<gone], isWhole: false).contains(where: { $0 <= length && abs($0 - now) <= 1.5 }) else { continue }
                return PlayerReading(position: min(max(0, now), length), length: length, isPlaying: isPlaying)
            }
        }
        // Two times that are written alike part in the middle, so that is tried first: "0:25 of 10:34" is not nought of 25:10:34.
        for gone in [numbers.count / 2, 1, 2, 3] where (1...3).contains(gone) && (2...3).contains(numbers.count - gone) {
            guard let position = seconds(numbers[..<gone]), let length = seconds(numbers[gone...]), length > 0, position <= length else { continue }
            if wordsAlone {
                // With no number to hold them to, the words could be parted in the wrong place. No video goes on for a day.
                guard length < 86400 else { continue }
                return PlayerReading(position: position, length: length, isPlaying: isPlaying)
            }
            let inSeconds = abs(span - length) <= 1
            let place = inSeconds ? now : now / span * length
            // A time is written to the second, and a share often to the hundredth and no finer.
            guard abs(place - position) <= (inSeconds ? 1.5 : max(1.5, length * 0.006)) else { continue }
            return PlayerReading(position: min(max(0, place), length), length: length, isPlaying: isPlaying)
        }
        return nil
    }

    /// Which of a page's sliders is the seek bar: the widest that says two times. A page with two players has two, and
    /// the bigger one is the one somebody watches.
    public static func choose(among sliders: [Said]) -> Int? {
        sliders.indices.filter { reading(of: sliders[$0]) != nil }.max { sliders[$0].width < sliders[$1].width }
    }

    /// The numbers written in a text, in any script that writes them with ten digits. nil if it is too long to be a
    /// time. Digits with one sign of `within` between them are one number, and what follows the sign is its
    /// fraction: 45.2 is that, and 1,000 is one number as well, whatever it comes to.
    private static func numbers(in text: String) -> [Double]? {
        guard text.utf16.count <= longest else { return nil }
        // `digits` of the number that is being read, `place` of the next digit in it, and whether the last sign
        // was one that may stand within a number.
        var numbers: [Double] = [], digits = 0, place = 1.0, isWithin = false
        for scalar in text.unicodeScalars {
            guard scalar.properties.numericType == .decimal, let digit = scalar.properties.numericValue else {
                isWithin = digits > 0 && !isWithin && within.contains(scalar)
                if !isWithin { digits = 0 }
                continue
            }
            if digits == 0 {
                numbers.append(0)
                place = 1
            } else if isWithin || place < 1 {
                place /= 10
            }
            isWithin = false
            digits += 1
            guard digits <= mostDigits, numbers.count <= mostNumbers else { return nil }
            numbers[numbers.count - 1] = place < 1 ? numbers[numbers.count - 1] + digit * place : numbers[numbers.count - 1] * 10 + digit
        }
        return numbers
    }

    /// Hours, minutes and seconds, or as many of them as there are. All but the first stay below sixty.
    private static func seconds(_ parts: ArraySlice<Double>) -> Double? {
        isATime(parts) ? parts.reduce(0) { $0 * 60 + $1 } : nil
    }

    /// Whether numbers can be the parts of one time. All but the first stay below sixty, and only the last may have
    /// a fraction: where a space made one number of "25 10", it is no tenth of a minute.
    private static func isATime(_ parts: ArraySlice<Double>) -> Bool {
        parts.dropFirst().allSatisfy { $0 < 60 } && parts.dropLast().allSatisfy { $0 == $0.rounded() }
    }

    /// Every time that numbers can be which are, in their order, some of hours, minutes and seconds: 5 is five
    /// minutes in "5 Minutes", and 1 and 30 are an hour and a half in "1 Hour 30 Minutes". A whole is no bare count
    /// of seconds: one number is a page, a mark out of five, a price.
    private static func times(_ parts: ArraySlice<Double>, isWhole: Bool) -> [Double] {
        let ways: [[Double]] = switch parts.count {
        case 1: isWhole ? [[3600], [60]] : [[3600], [60], [1]]
        case 2: [[3600, 60], [3600, 1], [60, 1]]
        case 3: [[3600, 60, 1]]
        default: []
        }
        guard isATime(parts) else { return [] }
        return ways.map { zip(parts, $0).reduce(0) { $0 + $1.0 * $1.1 } }
    }
}

/// One slide along an edge set to the playback position, over a video that takes no place to go to, only a step
/// forward or back: one on a web page, moved by its own seek bar. Pure like `ScrubSlide`: times are handed in, and
/// it says what to do and never does it.
///
/// This is what was measured of such a bar on YouTube's page in WebKit, on a MacBook Air (13-inch, M4) with macOS
/// 26.5.2 on 26 December 2026, and all of this follows from it.
/// - Its number is old. While a video plays and nobody touches it, it stands where it last was. So nothing it says
///   is believed until a step has gone out and it has changed.
/// - A step that comes by itself is answered: 10 to 160 ms later the bar says where the video is now. Some answers
///   never came, one of them while the video was loading. One that came was always right, and the step had arrived
///   whether its answer came or not.
/// - Steps in quick succession all arrive, 30 with no time between them and 80 that were 5 ms apart. But the bar
///   is left at a place that the video passed on the way, for six seconds and more. So in a run the steps are
///   counted, and what the bar says is asked again before the next step that is read back.
/// - A step goes 5 s times how fast the video plays: 10 s at twice the speed. A video that is paused takes steps
///   and answers them like one that plays.
public struct SteppedSlide {
    public enum Step: Equatable, Sendable {
        /// Step the video so many times: forward, or back if it is below nought.
        case step(Int)
        /// Ask the bar where the video is, and say it with `said`.
        case read
        /// Nothing for now. Ask again after so many seconds, or, with nil, once the finger has moved or lifted.
        case wait(Double?)
        case over
    }

    /// How far a step is taken to go until two have been measured, in seconds. YouTube's goes 5.
    public static let nominal = 5.0
    /// How long the bar gets to say where a step has taken the video, in seconds. The latest answer came after 0.16 s.
    public static let follow = 0.3
    /// How long after one question to the bar the next one goes out, in seconds.
    public static let poll = 0.01
    /// The least time between two steps that are each read back, in seconds. Six steps 0.1 s apart were measured.
    public static let pace = 0.1
    /// After so long without a step, one that comes by itself is read back again, in seconds. After 0.4 s the bar followed.
    public static let rest = 0.4
    /// The time between the steps of a run, in seconds, and how many go out before the finger is asked again.
    public static let gap = 0.005, most = 10
    /// How old what the bar said may be when a step goes out that is read back, in seconds.
    public static let fresh = 0.05
    /// How far the bar's number has to be from what it was before a step to count as an answer, in seconds. More than
    /// playing changes it in the time it gets.
    static let told = 1.5
    /// A stride is a multiple of this, in seconds: a quarter of YouTube's 5 s, which is what its speeds come to.
    /// ponytail: a page whose step is no such multiple is counted up to 0.6 s wrong a step in a run, until the next
    /// step that is read back puts it right. Take the mean as it is measured if such a page turns up.
    static let grain = 1.25
    /// A step is measured only if the bar last said where the video is at most so long before, in seconds a step.
    /// A video may play once faster or slower than it is taken to, at twice the speed or not at all, and over this
    /// long that still puts a step within half a `grain`. Steps that are read back in a row are 0.1 s apart.
    static let brief = 0.6
    /// A step that takes the video further than this is none, in seconds. A slider that the browser moves itself goes
    /// a twentieth of its length: six minutes of a film of two hours.
    static let wild = 60.0
    /// No video is taken to play faster than this by itself, in seconds a second. It tells a step that threw the
    /// video from one that came after a rest. A choice and no measurement: YouTube offers up to 2, and 4 to some.
    static let fastest = 4.0
    /// For so long after the finger has lifted, steps that are counted still go out, in seconds. A choice of feel and
    /// no measurement: a fast slide along the whole edge is worth 28 minutes of a film of two hours, 340 steps of
    /// 5 s, and with 5 ms between them and what a step takes this is time enough for those.
    public static let runOn = 3.0

    /// How far a step goes, in seconds, once two have been measured.
    public private(set) var stride: Double?
    /// How far past an end the finger has pushed, as a share of the edge. For the meter, as with a level.
    public private(set) var overshoot = 0.0
    /// The bar does not say where its steps take the video: two in a row went unanswered before anybody knew how far
    /// one goes. Whatever moves this video, nothing here knows where to.
    public private(set) var isDeaf = false
    /// Every step that went unanswered was one back from a bar that stood at the start. There a video goes nowhere
    /// and its bar has nothing new to say, so this says nothing about the bar, and it is not to be remembered for it.
    public var mayStandAtItsStart: Bool { isDeaf && !missedElsewhere }
    /// The bar is gone, or it is the bar of another video.
    public private(set) var isLost = false
    /// A step threw the video further than any step should. This bar is not one to step.
    public private(set) var isWild = false
    /// Where the video is about to be: where its page said it is, and the steps that the finger has asked for since,
    /// by whole steps, since that is how it gets there. So the meter follows the finger at once, as it does over a
    /// player. nil until the page has said where the video is after a step, and again once its bar has been given
    /// up for not saying it: from there on something else moves the video.
    public func playhead(at time: Double) -> Playhead? {
        guard isSure, !isDeaf, var ahead = books else { return nil }
        let (count, settles) = due(at: time)
        _ = ahead.move(by: settles ? -ahead.place(at: time) : Double(count) * (stride ?? Self.nominal), at: time)
        return ahead
    }

    private struct Move { let mm: Double, speed: Double, position: Double }
    /// A step that is being read back: when it went out, what the bar said before it, and whether it went back.
    private struct Probe { let at: Double, said: Double, isBack: Bool }
    /// Where the bar last said the video is, when, and the steps that have gone out one at a time since: forward
    /// less back, which is what they come to.
    private struct Since { let place: Double, at: Double; var steps = 0 }

    private let edgeMM: Double
    private let mode: SlideMode
    private let sensitivity: Double
    private var speed: SlideSpeed
    private var along = 0.0
    private var counted = 0.0
    /// What the finger did before the bar was found.
    private var early: [Move] = []
    /// Where the video is by the books: what its bar said last, and the steps that have gone out since. Before the
    /// first answer, a guess.
    private var books: Playhead?
    private var isSure = false
    /// nil once a run has moved the video, which nobody measures.
    private var since: Since?
    /// What the steps that were measured came to: seconds, and how many steps.
    private var chain: (went: Double, steps: Int)?
    /// Seconds that the finger has asked for and no step has answered.
    private var owed = 0.0
    /// Where the finger pointed when it last moved, where the level is the finger's place on the edge. nil until then.
    private var aim: Double?
    private var probe: Probe?
    /// Whether the step that `step` asked for last is one to read back, and whether it is the last one back to the start.
    private var isCareful = false, settles = false
    private var lastSaid = 0.0
    private var readAt = -Double.infinity
    private var steppedAt = -Double.infinity
    /// Steps in a row that went unanswered, and whether one of them was any other than a step back at the start.
    private var misses = 0, missedElsewhere = false
    private var liftedAt: Double?

    /// `edgeMM` is the part of the edge that a finger can use. `time` is when the slide began.
    public init(edgeMM: Double, mode: SlideMode, sensitivity: Double, at time: Double) {
        self.edgeMM = edgeMM
        self.mode = mode
        self.sensitivity = sensitivity
        speed = SlideSpeed(at: time)
    }

    /// The finger moved by a share of the edge and is now at `position` on it. Returns `limit` as it pushes past an end.
    public mutating func moved(by share: Double, to position: Double, at time: Double) -> TickGate.Tick? {
        along += share * edgeMM
        let speed = speed.moved(to: along, at: time)
        guard abs(along - counted) > ScrubSlide.slackMM else { return nil }
        let move = Move(mm: along - counted, speed: speed, position: position)
        counted = along
        guard books != nil else {
            early.append(move)
            return nil
        }
        let wasPast = overshoot != 0
        apply(move, at: time)
        return overshoot != 0 && !wasPast ? .limit : nil
    }

    /// The page shows a seek bar, and this is what it said at `time`: how long the video is, and a place that may be
    /// old. What the finger has done so far counts from here.
    public mutating func found(_ bar: PlayerReading, at time: Double) {
        guard books == nil, !isTooLate(at: time) else { return }
        books = Playhead(bar, earliest: 0, at: time)
        (lastSaid, readAt) = (bar.position, time)
        for move in early { apply(move, at: time) }
        early = []
    }

    public mutating func lifted(at time: Double) { liftedAt = time }

    /// Whether the finger has been gone for so long that nobody would know any more what moved the video.
    public func isTooLate(at time: Double) -> Bool { liftedAt.map { time - $0 > ScrubSlide.patience } ?? false }

    /// What to do now. After `step`, say `stepped` once the steps have gone out, and after `read`, `said`.
    public mutating func step(at time: Double) -> Step {
        if isLost || isDeaf || isWild { return .over }
        guard let found = books else { return isTooLate(at: time) ? .over : .wait(nil) }
        // A video that has played to its end is another one by now, or none.
        if isSure, found.hasRunOut(at: time) { return .over }
        if let probe {
            guard time - probe.at >= Self.follow else {
                let wait = readAt + Self.poll - time
                return wait > 0 ? .wait(wait) : .read
            }
            missed(probe, at: time)
            if isDeaf { return .over }
        }
        var (count, settles) = due(at: time)
        guard count != 0 else { return liftedAt == nil ? .wait(nil) : .over }
        isCareful = stride == nil || abs(count) == 1 && time - steppedAt >= Self.rest
        // Long after the finger has gone, nobody would know any more what moves the video. A step that waits for its
        // answer takes its time, and a run goes on for as long as it is far. What is left then is let go, and the
        // meter is not left pointing at it.
        if let liftedAt, time - liftedAt > (isCareful ? ScrubSlide.patience : Self.runOn) {
            (owed, aim) = (0, nil)
            return .over
        }
        if isCareful {
            let wait = steppedAt + Self.pace - time
            if wait > 0 { return .wait(wait) }
            // What the bar says now is asked first. After a run it stands somewhere in between, and that is no answer.
            if time - readAt > Self.fresh { return .read }
            // One step of several does not get there yet.
            settles = settles && abs(count) == 1
            count = count.signum()
        }
        self.settles = settles
        return .step(count.clamped(to: -Self.most...Self.most))
    }

    /// The steps that are due, back if below nought, and whether they are the last ones back to the start.
    private func due(at time: Double) -> (count: Int, settles: Bool) {
        guard let books else { return (0, false) }
        let unit = stride ?? Self.nominal, place = books.place(at: time)
        // Half a step has to be owed before one is made.
        var count = Int((abs(owed) / unit - 0.5).rounded(.up))
        // Never into the end: there a page goes on to the next video, and there is no sliding back from that. Until
        // its bar has answered a step, the video is taken to be no earlier than the bar said when it was found.
        if owed > 0 { count = min(count, max(0, Int((books.latest - place) / unit))) }
        // A page stops at its start by itself, so the last step back may be a short one.
        let settles = owed < 0 && isSure && place + owed <= 0.5 && place > 0.5 && place <= unit * Double(Self.most)
        if settles { count = Int((place / unit).rounded(.up)) }
        // Where the level is under the finger, the video is to go where the finger points, and until its bar has
        // answered a step nobody knows how far that is. So one goes out though none seems owed. It goes back, which
        // cannot end the video.
        if count == 0, mode == .absolute, !isSure, aim != nil { return (-1, false) }
        return (owed < 0 ? -count : count, settles)
    }

    /// The steps that `step` asked for have gone out. One step counts for one stride whatever it turns out to have
    /// done: what a page gives is what the finger got, and it is not sent back for it.
    public mutating func stepped(_ count: Int, at time: Double) {
        let unit = stride ?? Self.nominal
        // Every step that was measured arrived, so each is taken to have until the bar says where the video is.
        _ = books?.move(by: Double(count) * unit, at: time)
        if isCareful {
            probe = Probe(at: time, said: lastSaid, isBack: count < 0)
            since?.steps += count
        } else {
            since = nil
        }
        owed = settles ? 0 : owed - Double(count) * unit
        steppedAt = time
    }

    /// What the bar says now. nil if it is gone. One of another length is the bar of another video.
    public mutating func said(_ bar: PlayerReading?, at time: Double) {
        readAt = time
        guard let books else { return }
        guard let bar, abs(bar.length - books.length) <= 1.5 else {
            isLost = true
            return
        }
        defer { lastSaid = bar.position }
        guard let probe, abs(bar.position - probe.said) >= Self.told else { return }
        self.probe = nil
        (misses, missedElsewhere) = (0, false)
        let sure = Playhead(bar, earliest: 0, at: time)
        if let since, since.steps != 0 {
            let went = bar.position - since.place, rest = time - since.at, steps = abs(since.steps)
            if abs(went) - Self.fastest * rest > Self.wild * Double(steps) {
                // However long the steps were apart: no video gets this far by itself in that time.
                isWild = true
            } else if rest <= Self.brief * Double(steps) {
                // Over a rest nobody knows how far the video played by itself: it may play at another speed than 1.
                learn(abs(went - (books.isPlaying ? rest : 0)), over: steps)
            }
        }
        since = Since(place: bar.position, at: time)
        // Only now is it known how far it is to either end, and to where the finger points.
        if !isSure { owed = aim.map { $0 - bar.position } ?? owed.clamped(to: min(0, -bar.position)...max(0, sure.latest - bar.position)) }
        self.books = sure
        isSure = true
    }

    /// How far one step goes, where so many of them took the video so many seconds: the mean, as a multiple of
    /// `grain`. The bar counts in whole seconds, so two steps are within half a second of it.
    static func stride(from went: Double, over steps: Int) -> Double? {
        guard steps > 0, went.isFinite else { return nil }
        let stride = (went / Double(steps) / grain).rounded() * grain
        return stride >= grain ? stride : nil
    }

    /// So many steps took the video so many seconds, as the bar said before and after them. Two steps that were
    /// measured say how far one goes, and every one after them says it better.
    private mutating func learn(_ went: Double, over steps: Int) {
        let each = went / Double(steps)
        // One that is far from the others is one that something else got into, or that the start of the video cut
        // short: the count starts again with it.
        if let chain, abs(each - chain.went / Double(chain.steps)) <= 1 {
            self.chain = (chain.went + went, chain.steps + steps)
        } else {
            chain = (went, steps)
        }
        if let chain, chain.steps >= 2, let measured = Self.stride(from: chain.went, over: chain.steps) { stride = measured }
    }

    /// The bar did not say in time where a step took the video. Once it is known how far a step goes, only its
    /// answer is taken to be missing, and the steps are counted: every step that was measured arrived whether its
    /// answer came or not. Before that a count would be a guess, and after two in a row the bar is no use.
    private mutating func missed(_ probe: Probe, at time: Double) {
        self.probe = nil
        guard stride == nil else { return }
        misses += 1
        if !probe.isBack || probe.said >= Self.told { missedElsewhere = true }
        isDeaf = misses >= 2
    }

    private mutating func apply(_ move: Move, at time: Double) {
        guard let books else { return }
        switch mode {
        case .relative:
            let wanted = owed + move.mm * ScrubFeel.secondsPerMM(at: move.speed, length: books.length, edgeMM: edgeMM) * sensitivity
            // Until the page has said where the video is, nobody knows how far it is to either end.
            let place = books.place(at: time)
            owed = isSure ? wanted.clamped(to: min(0, -place)...max(0, books.latest - place)) : wanted
            overshoot = owed == wanted ? 0 : (overshoot + move.mm / edgeMM).clamped(to: -0.3...0.3)
        case .absolute:
            // As over a player: the video goes where the finger points when it moves, and plays on from there under
            // one that rests. It is not held there.
            let aim = (move.position * books.length).clamped(to: 0...books.latest)
            (self.aim, owed) = (aim, aim - books.place(at: time))
            overshoot = 0
        }
    }
}

/// The seek bars that were no use: one that never answered a step, and one that a step threw far. Such a bar is not
/// tried again while its page shows the same video, so the keys are not kept waiting for it at every slide. A video
/// is known by its length and the process that shows it, and by nothing else.
public struct BarMemory: Sendable {
    /// As many as are remembered. The oldest goes first.
    static let most = 16
    /// After so many bars in one process that never answered, and none that did, the process is left to its keys:
    /// a browser that carries out no step at all would cost every new video a slide. And for so long, in seconds,
    /// after which it gets another try.
    static let deafBars = 2, retry = 600.0
    private var useless: [(process: Int32, length: Double)] = []
    /// By process: how many of its bars never answered, and when the last one did not. None once one has answered.
    private var silent: [Int32: (bars: Int, since: Double)] = [:]
    private var answering: Set<Int32> = []

    public init() {}

    /// `neverAnsweredAt` is when, if the bar did not answer a single step.
    public mutating func gaveUp(on length: Double, in process: Int32, neverAnsweredAt time: Double? = nil) {
        guard !isUseless(length, in: process) else { return }
        useless.append((process, length))
        if useless.count > Self.most { useless.removeFirst() }
        if let time, !answering.contains(process) { silent[process] = ((silent[process]?.bars ?? 0) + 1, time) }
    }

    /// A bar in that process said where a step took its video.
    public mutating func answered(in process: Int32) {
        answering.insert(process)
        silent[process] = nil
    }

    public func isUseless(_ length: Double, in process: Int32) -> Bool {
        useless.contains { $0.process == process && abs($0.length - length) <= 1.5 }
    }

    /// No bar in that process is worth a try for now.
    public func isDeaf(_ process: Int32, at time: Double) -> Bool {
        silent[process].map { $0.bars >= Self.deafBars && time - $0.since < Self.retry } ?? false
    }
}
