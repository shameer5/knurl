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

    /// The longest words that are read, in UTF-16 units. A page can write anything it likes there, and words that
    /// are longer are not read at all. What they come to is held to what a player may say: `PlayerReading` takes
    /// nothing longer than a million seconds.
    private static let longest = 200
    /// What may stand alone between two digits of one number: a point, a comma, an apostrophe or a space, as in
    /// 3.5, 1,000, 1'000 and 1 000, and what Arabic writes for the first two. A number written so is no part of a time.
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
    /// of 300. Everywhere else the time gone is written in minutes and seconds at least as well: near its left end a
    /// slider that counts a share stands close to any time, and "Page 2 of 320, 1%" is none.
    ///
    /// A browser may give a page's sliders no numbers at all until a screen reader is switched on, and their words all
    /// the same. Both ends are nought then, and the words alone are gone by.
    /// ponytail: a slider that is no seek bar and says two clock times, "9:00 to 17:00", is taken for one, there and
    /// wherever its numbers stand at the same share. If that ever happens, ask such a slider for what it is called
    /// as well.
    /// ponytail: and words alone that leave out a part are read as minutes and seconds whatever they were, "1 Hour
    /// 30 Seconds of 2 Hours 5 Minutes" as 1:30 of 2:05. Only a number, or the name of a unit in every language,
    /// would say otherwise.
    /// ponytail: a time whose parts stand apart by a point, a comma or one space, "10.34" or "10 34", is one number
    /// here and no time, so that 3.5 of 5.0 and 1,000 of 5,000 are none either, and so is one that is written to the
    /// tenth of a second. Such a bar is left to the keys.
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
        // Nothing says how the words are meant from here on, so each time has two parts or three: "1:02:03" is one
        // time and no two. The shorter way of writing the time gone is tried first.
        for gone in 2...3 where (2...3).contains(numbers.count - gone) {
            guard let position = seconds(numbers[..<gone]), let length = seconds(numbers[gone...]), length > 0, position <= length else { continue }
            if wordsAlone {
                // With no number to hold them to, the words could be parted in the wrong place. No video goes on for a day.
                guard length < 86400 else { continue }
                return PlayerReading(position: position, length: length, isPlaying: isPlaying)
            }
            // A slider that counts a share. A time is written to the second, and a share often to the hundredth and no finer.
            let place = now / span * length
            guard abs(place - position) <= max(1.5, length * 0.006) else { continue }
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
    /// time. Digits with one sign of `within` between them are one number: a price, a mark out of five, a count in
    /// the thousands. What it comes to does not matter, because it is no part of a time: it is given as no number
    /// at all, which is below, above and equal to nothing.
    private static func numbers(in text: String) -> [Double]? {
        guard text.utf16.count <= longest else { return nil }
        // `digits` of the number that is being read, and whether the last sign was one that may stand within a number.
        var numbers: [Double] = [], digits = 0, isWithin = false
        for scalar in text.unicodeScalars {
            guard scalar.properties.numericType == .decimal, let digit = scalar.properties.numericValue else {
                isWithin = digits > 0 && !isWithin && within.contains(scalar)
                if !isWithin { digits = 0 }
                continue
            }
            if digits == 0 { numbers.append(0) }
            numbers[numbers.count - 1] = isWithin ? .nan : numbers[numbers.count - 1] * 10 + digit
            isWithin = false
            digits += 1
        }
        return numbers
    }

    /// Hours, minutes and seconds, or as many of them as there are. All but the first stay below sixty.
    private static func seconds(_ parts: ArraySlice<Double>) -> Double? {
        isATime(parts) ? parts.reduce(0) { $0 * 60 + $1 } : nil
    }

    /// Whether numbers can be the parts of one time. All but the first stay below sixty.
    private static func isATime(_ parts: ArraySlice<Double>) -> Bool {
        parts.dropFirst().allSatisfy { $0 < 60 }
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
    /// Over a longer rest too little is known of how far the video played by itself. Steps that are read back in a
    /// row are 0.1 s apart.
    static let brief = 0.6
    /// A step that takes the video further than this is none, in seconds. A slider that the browser moves itself goes
    /// a twentieth of its length: six minutes of a film of two hours.
    static let wild = 60.0
    /// No video is taken to play faster than this by itself, in seconds a second. It tells a step that threw the
    /// video from one that came after a rest. A choice and no measurement: YouTube offers up to 2, and 4 to some.
    static let fastest = 4.0
    /// For so long after the finger has lifted, steps that are counted still go out, in seconds. A choice of feel and
    /// no measurement: a fast slide along the whole edge is worth 28 minutes of a film of two hours, 340 steps of
    /// 5 s. How many of those a browser takes in this time has not been measured.
    public static let runOn = 3.0
    /// Where the finger points to a place and rests: so often the video is stepped there again after something else
    /// has moved it. A choice and no measurement: a click on the page and a tab that is turned are followed, and a
    /// page that takes the video elsewhere after every step is not stepped for as long as the finger rests.
    static let follows = 3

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
    /// A step that is being read back: from when its answer is waited for, what the bar said before it, and whether
    /// it went back.
    private struct Probe { var at: Double; let said: Double, isBack: Bool }
    /// Where the bar last said the video is, when, and the steps that have gone out one at a time since: forward
    /// less back, which is what they come to.
    private struct Since { let place: Double, at: Double; var steps = 0 }

    private let edgeMM: Double
    private let mode: SlideMode
    private let sensitivity: Double
    private var speed: SlideSpeed
    private var along = 0.0
    private var counted = 0.0
    /// What the finger did while nobody could say what it asks for: before the bar was found, and while the video
    /// had ended by where it is taken to be.
    private var kept: [Move] = []
    /// Where the video is by the books: what its bar said last, and the steps that have gone out since. Before the
    /// first answer, a guess.
    private var books: Playhead?
    private var isSure = false
    /// nil once a run has moved the video, which nobody measures.
    private var since: Since?
    /// What the steps that were measured in a row came to: seconds, how many steps, which way they went, and for
    /// how long of that the video may have played at another speed than it was taken to.
    private var chain: (went: Double, steps: Int, isBack: Bool, played: Double)?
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
    /// The stepping is over: `step` has said so, or what was owed was let go. A bar that is gone or threw the
    /// video is let go as that is found out, so this holds for those too.
    private var isOver = false
    /// Steps in a row that went unanswered, and whether one of them was any other than a step back at the start.
    private var misses = 0, missedElsewhere = false
    /// Where the finger points to a place: how often steps have taken the video past that place since the finger
    /// last moved, and whether they have got it as near as they do, so that none is due until it moves again.
    private var crossings = 0, isHeld = false
    /// How often something else has moved the video since the finger last moved, where it points to a place.
    private var strays = 0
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
        guard let books else {
            kept.append(move)
            return nil
        }
        // Nobody makes a step once the stepping is over, whatever ended it: a bar that is gone or threw the video,
        // a slide that was cut short, a video that has played to its end. So nothing more is asked for, and the
        // meter stays where the steps got to, stretched past no end any longer.
        guard !isOver else {
            overshoot = 0
            return nil
        }
        // A video that has played to its end is stepped no more once the slide is asked what to do. Until then a
        // step may be on its way that takes it back from its end, and its bar may yet say another place. So what
        // the finger does now is kept, and counts from where the video turns out to be: it pushes against no end
        // that the video is taken back from, and the meter stays where it is.
        guard !(isSure && books.hasRunOut(at: time)) else {
            kept.append(move)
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
        for move in kept { apply(move, at: time) }
        kept = []
    }

    /// Somebody knows where the video is now: a step has taken it from where it stood, or its bar says another
    /// place. What the finger did while the video had ended by where it is taken to be counts from here, in the
    /// order that it was done. Not once the stepping is over: that is let go with the rest.
    private mutating func catchUp(at time: Double) {
        guard !isOver else { return }
        for move in kept { apply(move, at: time) }
        kept = []
    }

    public mutating func lifted(at time: Double) { liftedAt = time }

    /// A question to the bar came back empty after so long: its page was busy, and said nothing at all. In that time
    /// the bar could not say where a step took the video either, so it is no part of what the bar gets to answer in.
    public mutating func keptWaiting(for seconds: Double) { probe?.at += seconds }

    /// The page in front shows this bar now, of a video as long, and the one that was stepped is on no page in front.
    /// Returns whether it is another bar. One that stands where the bar before last said is that bar under another
    /// name, by all that anyone here can tell: an app may call the same page something else each time it is asked.
    /// So is one that stands where the steps have taken the video since, or anywhere between the two: a run leaves
    /// a bar at a place on the way. And while a step is still being read back before anybody knows how far one
    /// goes, so is one that stands where that step may have taken the video: up to as far as a step goes at the
    /// fastest that a video plays. Nothing changes for it.
    ///
    /// Another bar is stepped from here on. It stands where it stands, and that may be old, as with the first one
    /// when it was found. Where that one stood is no measure for it, and neither is how far that one's steps went.
    /// So nothing is judged by it, and nothing shown, until this one has answered a step. A step that the one
    /// before was still to answer is not waited for any more, and what that one left unanswered is not held against
    /// this one.
    public mutating func turned(to bar: PlayerReading, at time: Double) -> Bool {
        guard let place = books?.place(at: time) else { return false }
        var (from, to) = (min(lastSaid, place), max(lastSaid, place))
        if let probe, stride == nil {
            let reach = Self.fastest * Self.nominal
            if probe.isBack { from = min(from, probe.said - reach) } else { to = max(to, probe.said + reach) }
        }
        guard bar.position <= from - Self.told || bar.position >= to + Self.told else { return false }
        books = Playhead(bar, earliest: 0, at: time)
        (isSure, since, probe) = (false, nil, nil)
        (misses, missedElsewhere) = (0, false)
        stride = nil
        (crossings, isHeld) = (0, false)
        (lastSaid, readAt) = (bar.position, time)
        strayed(to: bar.position)
        catchUp(at: time)
        return true
    }

    /// Something else has put the video where its bar says now. Where the finger points to a place, the video is
    /// stepped there from here: `follows` times, and after that it is left where it is until the finger moves.
    private mutating func strayed(to place: Double) {
        guard let aim else { return }
        owed = aim - place
        strays += 1
        if strays > Self.follows { isHeld = true }
    }

    /// The slide is over before its steps are all made. What is still owed is let go, so that the meter is left
    /// where the steps got to, and a finger that moves on is owed nothing more.
    public mutating func letGo() { (owed, aim, isOver) = (0, nil, true) }

    /// Whether the finger has been gone for so long that nobody would know any more what moved the video.
    public func isTooLate(at time: Double) -> Bool { liftedAt.map { time - $0 > ScrubSlide.patience } ?? false }

    /// What to do now. After `step`, say `stepped` once the steps have gone out, and after `read`, `said`. After
    /// `over` nobody steps this slide any more, whatever ended it: what is still owed then is let go.
    public mutating func step(at time: Double) -> Step {
        let step = next(at: time)
        if step == .over { letGo() }
        return step
    }

    private mutating func next(at time: Double) -> Step {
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
        // Where the finger points to a place, the first step after a rest is read back whatever is owed: the books
        // run at the speed that most videos play at, and over a rest they may be behind one that plays faster.
        isCareful = stride == nil || time - steppedAt >= Self.rest && (abs(count) == 1 || aim != nil)
        // Long after the finger has gone, nobody would know any more what moves the video. A step that waits for its
        // answer takes its time, and a run goes on for as long as it is far. What is left then is let go, and the
        // meter is not left pointing at it.
        if let liftedAt, time - liftedAt > (isCareful ? ScrubSlide.patience : Self.runOn) { return .over }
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
        guard let books, !isHeld else { return (0, false) }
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
        if count == 0, !isSure, aim != nil { return (-1, false) }
        return (owed < 0 ? -count : count, settles)
    }

    /// The steps that `step` asked for have gone out. One step counts for one stride whatever it turns out to have
    /// done: what a page gives is what the finger got, and it is not sent back for it.
    public mutating func stepped(_ count: Int, at time: Double) {
        let unit = stride ?? Self.nominal, before = books?.place(at: time) ?? 0
        // Every step that was measured arrived, so each is taken to have until the bar says where the video is.
        _ = books?.move(by: Double(count) * unit, at: time)
        if isCareful {
            probe = Probe(at: time, said: lastSaid, isBack: count < 0)
            since?.steps += count
        } else {
            since = nil
        }
        // The last steps back took the video as far as it was from its start and no further. What the finger has
        // asked for while they went out is still owed.
        owed -= settles ? -before : Double(count) * unit
        steppedAt = time
        catchUp(at: time)
    }

    /// What the bar says now. nil if it is gone. One of another length is the bar of another video.
    public mutating func said(_ bar: PlayerReading?, at time: Double) {
        readAt = time
        guard let books else { return }
        guard let bar, abs(bar.length - books.length) <= 1.5 else {
            // No step goes to it any more, so nothing is owed to it, and the meter is left where the steps got to.
            isLost = true
            letGo()
            return
        }
        defer { lastSaid = bar.position }
        guard let probe, abs(bar.position - probe.said) >= Self.told else {
            // No step has gone out since the bar last answered one, and it stands further from there than any video
            // plays in that time. Something else has moved the video: a click on the page, a chapter. The steps
            // to come are counted and judged from here. When the bar came to say so nobody knows, so the time that
            // it is measured from stays.
            if probe == nil, let since, since.steps == 0, abs(bar.position - since.place) > Self.fastest * (time - since.at) + Self.told {
                self.since = Since(place: bar.position, at: since.at)
                self.books = Playhead(bar, earliest: 0, at: time)
                chain = nil
                strayed(to: bar.position)
                catchUp(at: time)
            }
            return
        }
        self.probe = nil
        (misses, missedElsewhere) = (0, false)
        let sure = Playhead(bar, earliest: 0, at: time)
        var isMeasured = false, isElsewhere = false
        if let since, since.steps != 0 {
            let went = bar.position - since.place, rest = time - since.at, steps = abs(since.steps)
            // A video that is set to repeat begins again at its end. Where it is earlier than it was, may have come
            // to its end since by playing or by these steps, and stands no further from its start than it can
            // have got from there since, where it is now says nothing about them. The bar counts in whole seconds,
            // so the video may have been most of a second further on than it said.
            let reach = Self.fastest * rest + Self.wild * Double(max(0, since.steps))
            let beganAgain = went < 0 && since.place + 1 + reach >= books.length && bar.position <= reach
            if beganAgain {
                // No throw is told by it, and nothing is learnt from it. Whether it is past the place is told
                // below like any other answer: a step back after a long rest looks like this too.
            } else if abs(went) - Self.fastest * rest > Self.wild * Double(steps) {
                // However long the steps were apart: no video gets this far by itself in that time.
                isWild = true
            } else if since.steps > 0 ? went < 0 : went > Self.fastest * rest + Self.told {
                // The other way than the steps went, and after steps back further on than a video plays in that
                // time. That is not the steps' doing: a page that puts the video back, a click as a step went out.
                // Something else has moved the video, as where the bar says so before a step. Nothing is learnt
                // from it.
                isElsewhere = true
            } else if steps == 1, rest <= Self.brief {
                // Only a step that the bar answered by itself is measured: what it says after two may be the late
                // answer to the first of them. Over a rest nobody knows how far the video played by itself. And a
                // step that ends at the start of the video, or at its end, may have been cut short there. And a
                // step back that is answered from further on has shown nothing, though a video can have played
                // that far: only the way the step went is a step's doing.
                let isBack = since.steps < 0, played = books.isPlaying ? rest : 0, led = (isBack ? -1 : 1) * (went - played)
                if led > 0, !(isBack ? bar.position < 1 : bar.position > books.length - 1) {
                    learn(led, back: isBack, played: played)
                    isMeasured = true
                }
            }
            // Where the finger points to a place, a step may take the video past it: it goes as far as it goes, and
            // that may be further than it is taken to. Past the place is past it the way the steps went, wherever
            // the bar last said the video was: after a rest that is old. Back is where the video was before. So it
            // is taken back if that was nearer, and left where it is if not. After more steps than one, back by
            // what is owed is somewhere in between, and that is tried. At the third time past, the video is left
            // where it is whatever: the steps do not get it nearer, and under a finger that rests it is not sent
            // to and fro more often than that.
            // Where the video was before the step: one step before where it is now, once it is known how far a
            // step goes. Until then it is what the bar said just before the step, where the bar can be taken at its
            // word: the video does not play, or the bar had answered a step a moment before this one went out,
            // and one step can have led from what it said to what it says now. A bar that says a place from which
            // no step leads here was behind its video. One that has said nothing for longer, over a video that
            // plays, may be behind its video or beside one that stands still, and so may one that has said
            // something new since: nobody can tell which. And a video that nothing says is playing may play all
            // the same: where it can have played to its end and on to where it is now since its bar last
            // answered, it may have begun again unseen, and its bar's word is as old. There the video was one
            // step before where it is now, as far as a step is taken to go.
            // ponytail: within `brief` a clip that began again is taken to have come from near its end, and can be
            // left a step from the place. A bound on `reached` there, of three steps and `told`, mended that in
            // part in a review's port of these rules, with steps of up to 15 s, and cost steps of 20 s. No page
            // was measured for it, so it is not taken.
            let way = Double(since.steps.signum()), past = way * (bar.position - (aim ?? bar.position))
            if past > 0, let aim {
                crossings += 1
                let reached = way * (bar.position - probe.said)
                let mayHaveBegunAgain = beganAgain && books.length - since.place + bar.position <= reach + 1
                let isAtItsWord = stride == nil && reached > 0 && reached <= Self.fastest * Self.nominal + Self.told
                    && (!books.isPlaying && !mayHaveBegunAgain || steppedAt - since.at <= Self.brief)
                let before = isAtItsWord ? probe.said : bar.position - way * (stride ?? Self.nominal)
                isHeld = crossings >= 3 || steps == 1 && abs(aim - before) >= past
            }
        }
        // Steps are measured together only in a row: each from where the one before it ended.
        if !isMeasured { chain = nil }
        since = Since(place: bar.position, at: time)
        // Only now is it known how far it is to either end, and to where the finger points. That is a place and no
        // count, so it is worked out again from every answer: a step is booked as far as it was taken to go.
        if let aim {
            owed = aim - bar.position
        } else if !isSure {
            owed = owed.clamped(to: min(0, -bar.position)...max(0, sure.latest - bar.position))
        }
        self.books = sure
        isSure = true
        if isElsewhere { strayed(to: bar.position) }
        // No step goes to a bar that threw the video, so nothing is owed to it either.
        if isWild { letGo() }
        catchUp(at: time)
    }

    /// How far one step goes, where so many of them took the video so many seconds: the mean, as a multiple of
    /// `grain`. The bar counts in whole seconds, so two steps in a row that went the same way are within half a
    /// second of it.
    static func stride(from went: Double, over steps: Int) -> Double? {
        guard steps > 0, went.isFinite else { return nil }
        let stride = (went / Double(steps) / grain).rounded() * grain
        return stride >= grain ? stride : nil
    }

    /// One step took the video so many seconds, as the bar said before and after it. Two steps that were measured
    /// in a row say how far one goes, and every one after them says it better. `played` is for how long of that the
    /// video played, in seconds.
    private mutating func learn(_ went: Double, back: Bool, played: Double) {
        // One that is far from the others is one that something else got into: the count starts again with it. So
        // it does with one that went the other way. The bar counts in whole seconds, and what that takes from one
        // step it gives to the next one the same way. There and back it is taken from both.
        if let chain, chain.isBack == back, abs(went - chain.went / Double(chain.steps)) <= 1 {
            self.chain = (chain.went + went, chain.steps + 1, back, chain.played + played)
        } else {
            chain = (went, 1, back, played)
        }
        guard let chain, chain.steps >= 2, let measured = Self.stride(from: chain.went, over: chain.steps) else { return }
        // Whole seconds put the steps of a row up to a second wrong between them all. And a video that plays was
        // taken to play at the speed of 1: it may play at twice that or hardly at all, which is up to a second
        // more for every second it played. How far a step goes is settled once only one multiple of the grain is
        // as near as that to what was measured.
        // ponytail: a video that plays faster than twice the speed can still have its step measured a grain wrong,
        // and a run is then counted an eighth wrong until the next step that is read back. Measure the speed from
        // what the bar says between steps if that turns out to matter.
        let off = (1 + chain.played) / Double(chain.steps)
        if abs(chain.went / Double(chain.steps) - measured) < Self.grain - off { stride = measured }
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
            // ponytail: what is owed already is cut by the room that is left, so with less than a step still owed
            // in the last seconds of a video a finger that turns back is taken to push against the end. Keeping
            // what is owed from being cut here mended that and broke the pages on which more stays owed than
            // the finger is to get: one whose step is longer than 5 s, and any after a click on it has moved the
            // video. Cut it at every answer of the bar as well if that tick turns out to matter: a review's
            // port of these rules did, and no look followed it.
            let place = books.place(at: time)
            owed = isSure ? wanted.clamped(to: min(0, -place)...max(0, books.latest - place)) : wanted
            overshoot = owed == wanted ? 0 : (overshoot + move.mm / edgeMM).clamped(to: -0.3...0.3)
        case .absolute:
            // As over a player: the video goes where the finger points when it moves, and plays on from there under
            // one that rests. It is not held there.
            let aim = (move.position * books.length).clamped(to: 0...books.latest)
            (self.aim, owed) = (aim, aim - books.place(at: time))
            // It points somewhere else now, and the video goes there from whichever side.
            (overshoot, crossings, isHeld, strays) = (0, 0, false, 0)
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
    /// The bars whose page was too slow for a slide over their video, and has kept up with none since.
    private var slow: [(process: Int32, length: Double)] = []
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

    /// The page of this bar was too slow, and the slide over its video ended for that. After the second such slide
    /// in a row the bar is no use: a page that is busy after every step would end every slide after one, and no key
    /// would ever do it instead.
    /// ponytail: a page that was slow twice while it was loading is left to its keys for as long as any other bar
    /// that was no use. Give such a bar another try after a while if that turns out to cost anybody.
    public mutating func wasSlow(on length: Double, in process: Int32) {
        if let index = slow.firstIndex(where: { $0.process == process && abs($0.length - length) <= 1.5 }) {
            slow.remove(at: index)
            gaveUp(on: length, in: process)
        } else {
            slow.append((process, length))
            if slow.count > Self.most { slow.removeFirst() }
        }
    }

    /// A slide over this bar's video came to its end, or the next slide cut it off after the bar had answered a
    /// step: its page was not too slow for it.
    public mutating func keptUp(on length: Double, in process: Int32) {
        slow.removeAll { $0.process == process && abs($0.length - length) <= 1.5 }
    }

    public func isUseless(_ length: Double, in process: Int32) -> Bool {
        useless.contains { $0.process == process && abs($0.length - length) <= 1.5 }
    }

    /// No bar in that process is worth a try for now.
    public func isDeaf(_ process: Int32, at time: Double) -> Bool {
        silent[process].map { $0.bars >= Self.deafBars && time - $0.since < Self.retry } ?? false
    }
}
