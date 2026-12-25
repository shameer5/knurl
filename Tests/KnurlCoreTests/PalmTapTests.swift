import Foundation
import Testing
@testable import KnurlCore

/// A made-up tap on the case, shaped like the real ones measured on a MacBook Air lying on a desk: the case
/// bounces on its feet 40 times a second and takes about a tenth of a second to come to rest, and it turns
/// in one short pulse.
private struct Tap {
    var at: Double
    /// Acceleration at the top of the first bounce, in g.
    var push: Vec3
    /// Rotation at the top of its pulse, in degrees per second.
    var turn: Vec3

    static func left(at time: Double, size: Double = 1) -> Tap {
        Tap(at: time, push: Vec3(0.004, 0.002, -0.03) * size, turn: Vec3(0.3, 2, 0.2) * size)
    }

    static func right(at time: Double, size: Double = 1) -> Tap {
        Tap(at: time, push: Vec3(-0.004, 0.002, -0.03) * size, turn: Vec3(0.3, -2, 0.2) * size)
    }
}

/// Feeds made-up sensor samples through the detector and the recognizer.
private struct Bench {
    static let rate = 800.0
    var detector = KnockDetector()
    var recognizer = PalmTapRecognizer()
    var knocks: [Knock] = []
    var verdicts: [PalmTapRecognizer.Verdict] = []
    private var sample = 0
    private var seed: UInt64 = 7

    var taps: [PalmTap] {
        verdicts.compactMap { if case let .tap(tap) = $0 { tap } else { nil } }
    }

    private mutating func noise() -> Double {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Double(seed >> 33) / Double(1 << 31) * 2 - 1
    }

    private static func bounce(_ since: Double) -> Double {
        since < 0 ? 0 : exp(-since / 0.08) * sin(2 * .pi * 40 * since) / 0.925
    }

    private static func pulse(_ since: Double) -> Double {
        since < 0 || since > 0.01 ? 0 : sin(.pi * since / 0.01)
    }

    /// `tilt` leans the Mac over at that many g per second; `sway` rocks it twice a second by that many g, as carrying it would.
    /// The noise is the sensor's own: a fifth of a thousandth of a g, a tenth of a degree per second.
    mutating func run(seconds: Double, _ taps: [Tap] = [], tilt: Double = 0, sway: Double = 0) {
        let began = Double(sample) / Self.rate
        for _ in 0..<Int(seconds * Self.rate) {
            let time = Double(sample) / Self.rate
            sample += 1
            var push = Vec3(tilt * (time - began), sway * sin(2 * .pi * 2 * (time - began)), -1)
                + Vec3(noise(), noise(), noise()) * 0.0003
            var turn = Vec3(noise(), noise(), noise()) * 0.17
            for tap in taps {
                push = push + tap.push * Self.bounce(time - tap.at)
                turn = turn + tap.turn * Self.pulse(time - tap.at)
            }
            if let knock = detector.feed(push: push, turn: turn) {
                knocks.append(knock)
                recognizer.knock(knock)
            }
            if let verdict = recognizer.poll(at: detector.time, still: detector.isStill) { verdicts.append(verdict) }
        }
    }
}

@Suite struct MotionReports {
    /// Captured from the accelerometer of a MacBook Air lying flat: gravity is one g down its z axis.
    static let flat: [UInt8] = [0x45, 0xb0, 0x00, 0x00, 0x00, 0x00, 0x6b, 0xff, 0xff, 0xff, 0x08, 0xfe, 0xff, 0xff,
                                0x81, 0xfe, 0xfe, 0xff, 0x00, 0x63, 0x1a, 0x00]

    @Test func aReportIsACountAndThreeAxes() throws {
        let report = try #require(MotionReport(Self.flat))
        #expect(report.count == 0xb045)
        #expect(abs(report.value.x - -149.0 / 65536) < 1e-12)
        #expect(abs(report.value.y - -504.0 / 65536) < 1e-12)
        #expect(abs(report.value.z - -65919.0 / 65536) < 1e-12)
        #expect(abs(report.value.length - 1) < 0.01)
        #expect(report.stamp == 0x001a6300)
    }

    @Test func aReportOfTheWrongLengthIsRefused() {
        #expect(MotionReport(Array(Self.flat.dropLast())) == nil)
        #expect(MotionReport([]) == nil)
    }
}

@Suite struct PairingTheSensors {
    /// The two sensors count their samples from different starts, and both carry the same stamp, which changes
    /// for both at the same sample. Here sample `s` is accelerometer count `s + 1000` and gyroscope count `s - 67`.
    static func report(_ stream: MotionPairer.Stream, _ s: Int, stamped: Bool = true) -> MotionReport {
        MotionReport(count: UInt32(stream == .accelerometer ? s + 1000 : s - 67),
                     value: stream == .accelerometer ? Vec3(Double(s), 0, 0) : Vec3(0, Double(s), 0),
                     stamp: stamped ? UInt32(1_669_000 + 128 * ((s / 16 * 37) % 11)) : 0)
    }

    /// Eight samples at a time, as they arrive: the gyroscope's first, or the accelerometer's first.
    static func pairs(samples: Range<Int>, gyroscopeFrom start: Int, gyroscopeFirst: Bool, stamped: Bool = true) -> [MotionPairer.Pair] {
        var pairer = MotionPairer()
        var out: [MotionPairer.Pair] = []
        for batch in stride(from: samples.lowerBound, to: samples.upperBound, by: 8) {
            let order: [MotionPairer.Stream] = gyroscopeFirst ? [.gyroscope, .accelerometer] : [.accelerometer, .gyroscope]
            for stream in order {
                for s in batch..<batch + 8 where stream == .accelerometer || s >= start {
                    out += pairer.feed(stream, report(stream, s, stamped: stamped))
                }
            }
        }
        return out
    }

    @Test func samplesTakenTogetherComeOutTogether() {
        for gyroscopeFirst in [true, false] {
            // The gyroscope starts a little after the accelerometer, part of the way through a batch.
            let pairs = Self.pairs(samples: 100..<900, gyroscopeFrom: 131, gyroscopeFirst: gyroscopeFirst)
            #expect(pairs.count > 700)
            #expect(pairs.allSatisfy { $0.push.x == $0.turn.y })
            #expect(zip(pairs, pairs.dropFirst()).allSatisfy { $1.push.x == $0.push.x + 1 })
        }
    }

    @Test func withoutAStampTheyArePairedAsTheyArrive() {
        let pairs = Self.pairs(samples: 100..<1700, gyroscopeFrom: 131, gyroscopeFirst: true, stamped: false)
        #expect(pairs.count > 700)
        #expect(pairs.allSatisfy { abs($0.push.x - $0.turn.y) <= 8 })
    }
}

@Suite struct Knocks {
    @Test func aKnockIsHeardOnceDespiteItsRinging() throws {
        var bench = Bench()
        bench.run(seconds: 2, [.left(at: 1)])
        try #require(bench.knocks.count == 1)
        #expect(abs(bench.knocks[0].time - 1) < 0.005)
        // The case moved about 0.03 g; over the five milliseconds the detector compares, a little more than that.
        #expect((0.025...0.045).contains(bench.knocks[0].strength))
    }

    @Test func stillnessAndSlowLeaningAreNotKnocks() {
        var bench = Bench()
        bench.run(seconds: 2)
        bench.run(seconds: 2, tilt: 0.5)
        #expect(bench.knocks.isEmpty)
    }

    @Test func aDoubleTapOnAMacThatIsBeingCarriedIsNotOne() {
        var bench = Bench()
        bench.run(seconds: 1)
        bench.run(seconds: 3, [.left(at: 3.1), .left(at: 3.3)], sway: 0.2)
        #expect(bench.taps.isEmpty)
    }

    @Test func beingCarriedIsNotLyingStillButBeingTappedIs() {
        var bench = Bench()
        bench.run(seconds: 1)
        #expect(bench.detector.isStill)
        // Ten times as hard as a tap: the case rings, and is still lying where it was.
        bench.run(seconds: 0.2, [.left(at: 1.05, size: 10)])
        #expect(bench.detector.isStill)
        bench.run(seconds: 1, sway: 0.2)
        #expect(!bench.detector.isStill)
        bench.run(seconds: 4)
        #expect(bench.detector.isStill)
    }

    @Test func aKnockSofterThanTheThresholdIsNotHeard() {
        var bench = Bench()
        bench.detector.config.threshold = 0.1
        bench.run(seconds: 2, [.left(at: 1)])
        #expect(bench.knocks.isEmpty)
    }

    @Test func aSecondTapIsHeardOverTheRingingOfTheFirst() {
        var bench = Bench()
        bench.run(seconds: 2, [.left(at: 1), .left(at: 1.15)])
        #expect(bench.knocks.count == 2)
    }

    @Test func aKnockCarriesTheWayTheCaseFirstMoved() throws {
        var bench = Bench()
        bench.run(seconds: 2, [.left(at: 1)])
        let knock = try #require(bench.knocks.first)
        // Sideways only: every tap pushes the case down, so down says nothing about where it landed.
        let push = Vec3(knock.signature[0], knock.signature[1], knock.signature[2])
        let turn = Vec3(knock.signature[3], knock.signature[4], knock.signature[5])
        #expect(push.z == 0)
        #expect(push.dot(Vec3(0.004, 0.002, 0).unit) > 0.9, "push \(knock.signature)")
        #expect(turn.dot(Vec3(0.3, 2, 0.2).unit) > 0.95, "turn \(knock.signature)")
        #expect((0.8...2.2).contains(knock.turn))
    }

    @Test func aKnockWithNoTurnHasNoTurnInItsSignature() throws {
        var bench = Bench()
        bench.run(seconds: 2, [Tap(at: 1, push: Vec3(0, 0, -0.03), turn: Vec3(0, 0, 0))])
        let knock = try #require(bench.knocks.first)
        #expect(knock.signature == [0, 0, 0, 0, 0, 0])
        #expect(knock.turn == 0)
    }
}

@Suite struct PalmTapsCounted {
    @Test func twoKnocksInTimeAreADoubleTap() throws {
        var bench = Bench()
        bench.run(seconds: 2, [.left(at: 1), .left(at: 1.2)])
        try #require(bench.verdicts.count == 1)
        let tap = try #require(bench.taps.first)
        #expect(tap.count == .double)
        #expect(abs(tap.first - 1) < 0.005)
        #expect(tap.knocks.count == 2)
    }

    @Test func threeKnocksInStepAreATripleTap() throws {
        var bench = Bench()
        bench.run(seconds: 2.5, [.left(at: 1), .left(at: 1.2), .left(at: 1.4)])
        try #require(bench.verdicts.count == 1)
        let tap = try #require(bench.taps.first)
        #expect(tap.count == .triple)
        #expect(tap.knocks.count == 3)
    }

    @Test func oneKnockAloneIsNothing() {
        var bench = Bench()
        bench.run(seconds: 2, [.left(at: 1)])
        #expect(bench.knocks.count == 1)
        #expect(bench.verdicts == [.ignored(.alone)])
    }

    @Test func twoKnocksFarApartAreNotADoubleTap() {
        var bench = Bench()
        bench.run(seconds: 3, [.left(at: 1), .left(at: 1.7)])
        #expect(bench.knocks.count == 2)
        #expect(bench.verdicts == [.ignored(.alone), .ignored(.alone)])
    }

    /// One knock straight into the recognizer.
    struct Hit {
        var at: Double
        var strength = 0.03
        /// How fast it turned the case. Zero is a jolt that did not tip it.
        var turn = 1.0
        var signature: [Double] = [1, 0, 0, 0, 1, 0]
    }

    /// What the recognizer makes of these knocks, with the time each verdict came. The Mac is not lying still during `moved`.
    static func verdicts(_ hits: [Hit], until end: Double, most: Int = 3,
                         moved: ClosedRange<Double>? = nil) -> [(verdict: PalmTapRecognizer.Verdict, time: Double)] {
        var config = PalmTapConfig()
        config.most = most
        var recognizer = PalmTapRecognizer(config: config)
        var verdicts: [(PalmTapRecognizer.Verdict, Double)] = []
        var pending = hits.sorted { $0.at < $1.at }
        for tick in 0...Int(end * 800) {
            let time = Double(tick) / 800
            if let next = pending.first, next.at <= time {
                pending.removeFirst()
                recognizer.knock(Knock(time: next.at, strength: next.strength, turn: next.turn, signature: next.signature))
            }
            if let verdict = recognizer.poll(at: time, still: moved?.contains(time) != true) { verdicts.append((verdict, time)) }
        }
        return verdicts
    }

    /// How many knocks each accepted tap had.
    static func counts(at times: [Double], until end: Double = 3, most: Int = 3, moved: ClosedRange<Double>? = nil) -> [Int] {
        counts(times.map { Hit(at: $0) }, until: end, most: most, moved: moved)
    }

    static func counts(_ hits: [Hit], until end: Double = 3, most: Int = 3, moved: ClosedRange<Double>? = nil) -> [Int] {
        verdicts(hits, until: end, most: most, moved: moved).compactMap {
            if case let .tap(tap) = $0.verdict { tap.count.rawValue } else { nil }
        }
    }

    static func reasons(at times: [Double], until end: Double = 3, most: Int = 3) -> [PalmTapRecognizer.Reason] {
        verdicts(times.map { Hit(at: $0) }, until: end, most: most).compactMap {
            if case let .ignored(reason) = $0.verdict { reason } else { nil }
        }
    }

    @Test func knocksAreCounted() {
        #expect(Self.counts(at: [1, 1.2]) == [2])
        #expect(Self.counts(at: [1, 1.2, 1.4]) == [3])
        // Slow and fast tappers alike, as long as the knocks are evenly spaced.
        #expect(Self.counts(at: [1, 1.12, 1.24]) == [3])
        #expect(Self.counts(at: [1, 1.45, 1.9]) == [3])
        #expect(Self.counts(at: [1, 1.48]) == [2])
        // Two taps one after the other are two taps.
        #expect(Self.counts(at: [1, 1.2, 2.2, 2.4, 2.6], until: 4) == [2, 3])
    }

    @Test func aDoubleTapAnswersSoonerWhenNoTripleIsListenedFor() throws {
        let waiting = try #require(Self.verdicts([Hit(at: 1), Hit(at: 1.2)], until: 3, most: 3).first)
        let eager = try #require(Self.verdicts([Hit(at: 1), Hit(at: 1.2)], until: 3, most: 2).first)
        #expect(eager.time < waiting.time - 0.1)
        // The wait for a third knock goes by how fast the first two came: 1.6 gaps, never more than the longest gap.
        #expect(abs(waiting.time - (1.2 + 0.2 * 1.6 + 0.04)) < 0.005)
        #expect(abs(eager.time - (1.2 + 0.15 + 0.04)) < 0.005)
        // With only double taps listened for, three knocks are still not a triple tap.
        #expect(Self.counts(at: [1, 1.2, 1.5], most: 2) == [2])
    }

    @Test func aMacThatIsBeingMovedIsNotBeingTapped() {
        // Moved between the knocks, and moved just before them: a jolt from being picked up or put down.
        #expect(Self.counts(at: [1, 1.2], moved: 1.05...1.1).isEmpty)
        #expect(Self.counts(at: [1, 1.2], moved: 0.8...0.9).isEmpty)
        // Moved a good while before: it has come to rest.
        #expect(Self.counts(at: [1, 1.2], moved: 0.2...0.5) == [2])
        // However hard the knock, it cannot start a tap on a Mac that was just put down.
        #expect(Self.counts([Hit(at: 1, strength: 0.5), Hit(at: 1.2, strength: 0.5)], moved: 0.8...0.9).isEmpty)
    }

    @Test func drummingFingersAreNotATap() {
        #expect(Self.counts(at: [1, 1.09, 1.18, 1.27]).isEmpty)
        #expect(Self.reasons(at: [1, 1.09, 1.18, 1.27]) == [.rattle])
    }

    @Test func moreKnocksThanATapHasAreNotATap() {
        #expect(Self.reasons(at: [1, 1.2, 1.4, 1.5]) == [.tooMany])
        #expect(Self.counts(at: [1, 1.2, 1.4, 1.5]).isEmpty)
        // With only double taps listened for, a third knock right behind cancels the double tap.
        #expect(Self.counts(at: [1, 1.2, 1.3], most: 2).isEmpty)
        #expect(Self.counts(at: [1, 1.2], most: 2) == [2])
    }

    @Test func aKnockOnTheHeelsOfOthersCannotStartATap() {
        // The burst ends at 1.18 s; the pair starts 0.2 s later, before the case has been quiet for long enough.
        #expect(Self.counts(at: [1, 1.09, 1.18, 1.38, 1.58]).isEmpty)
    }

    @Test func aThirdKnockOutOfStepIsNotATripleTap() {
        // Slow, slow, then one right behind: not three even taps.
        #expect(Self.reasons(at: [1, 1.45, 1.56]) == [.outOfStep])
        #expect(Self.counts(at: [1, 1.45, 1.56]).isEmpty)
        // A third that comes late is no part of it: the first two are a double tap, the straggler is nothing.
        #expect(Self.counts(at: [1, 1.15, 1.6]) == [2])
    }

    @Test func aFaintKnockBesideTheTapsIsNeitherCountedNorHeldAgainstThem() {
        let faint = 0.008
        // Between the taps, after them, and just before them.
        #expect(Self.counts([Hit(at: 1), Hit(at: 1.1, strength: faint), Hit(at: 1.2)]) == [2])
        #expect(Self.counts([Hit(at: 1), Hit(at: 1.2), Hit(at: 1.35, strength: faint)]) == [2])
        #expect(Self.counts([Hit(at: 0.85, strength: faint), Hit(at: 1), Hit(at: 1.2)]) == [2])
        #expect(Self.counts([Hit(at: 0.85, strength: faint), Hit(at: 1), Hit(at: 1.2), Hit(at: 1.3, strength: faint), Hit(at: 1.4)]) == [3])
        // One that is not faint beside them is a knock like any other: it makes three of two.
        #expect(Self.counts([Hit(at: 1), Hit(at: 1.15, strength: 0.012), Hit(at: 1.3)]) == [3])
        #expect(Self.counts([Hit(at: 0.85, strength: 0.012), Hit(at: 1), Hit(at: 1.15)]) == [3])
        // And a hard knock after faint ones starts the tap over, with itself as the first.
        #expect(Self.counts([Hit(at: 0.7, strength: faint), Hit(at: 0.85, strength: faint), Hit(at: 1), Hit(at: 1.2)]) == [2])
    }

    @Test func aFaintKnockAndAHardOneAreNotADoubleTap() {
        var bench = Bench()
        bench.run(seconds: 2, [.left(at: 1, size: 0.4), .left(at: 1.2, size: 3)])
        #expect(bench.knocks.count == 2)
        #expect(bench.taps.isEmpty)
    }

    @Test func aFaintKnockInTheRingingOfAHardOneIsNotHeard() {
        var bench = Bench()
        bench.run(seconds: 2, [.left(at: 1, size: 3), .left(at: 1.2, size: 0.4)])
        #expect(bench.knocks.count == 1)
        #expect(bench.taps.isEmpty)
    }

    @Test func twoKnocksThatDifferAsNoiseMakesThemAreStillADoubleTap() {
        // A soft tap's direction is read through the sensor's noise: here the turn comes out 100 degrees apart.
        let apart = 100 * Double.pi / 180
        #expect(Self.counts([Hit(at: 1, signature: [0, 0, 0, 1, 0, 0]),
                             Hit(at: 1.2, signature: [0, 0, 0, cos(apart), sin(apart), 0])]) == [2])
    }

    @Test func aKnockOnEachSideIsNotADoubleTap() {
        var bench = Bench()
        bench.run(seconds: 2, [.left(at: 1), Tap(at: 1.2, push: Vec3(-0.004, -0.002, 0.03), turn: Vec3(-0.3, -2, -0.2))])
        #expect(bench.verdicts == [.ignored(.unlike)])
    }

    @Test func knocksThatDoNotTipTheCaseCameThroughTheDesk() {
        // A tap on the case tips it. A bump on the desk lifts the whole Mac and tips nothing.
        let flat = [Hit(at: 1, turn: 0, signature: [1, 0, 0, 0, 0, 0]), Hit(at: 1.2, turn: 0, signature: [1, 0, 0, 0, 0, 0])]
        #expect(Self.verdicts(flat, until: 3).map(\.verdict) == [.ignored(.throughTheDesk)])
        // One knock that tipped it is enough: a soft tap's turn can be lost in the gyroscope's noise.
        #expect(Self.counts([Hit(at: 1, turn: 0, signature: [1, 0, 0, 0, 0, 0]), Hit(at: 1.2)]) == [2])
        var bench = Bench()
        bench.run(seconds: 2, [Tap(at: 1, push: Vec3(0, 0, -0.03), turn: .zero), Tap(at: 1.2, push: Vec3(0, 0, -0.03), turn: .zero)])
        #expect(bench.knocks.count == 2)
        #expect(bench.verdicts == [.ignored(.throughTheDesk)])
    }
}

@Suite struct PalmTapSettings {
    @Test func sensitivitySetsHowHardATapMustBe() {
        let plain = KnockConfig.fitted(sensitivity: 1)
        #expect(plain.threshold == KnockConfig().threshold)
        #expect(abs(KnockConfig.fitted(sensitivity: 1.25).threshold - plain.threshold / 1.25) < 1e-12)
        #expect(KnockConfig.fitted(sensitivity: 0.5).threshold == plain.threshold * 2)
        // However sensitive, never down in the sensor's own noise.
        #expect(KnockConfig.fitted(sensitivity: 1000).threshold == KnockConfig.leastThreshold)
    }

    @Test func everyStepOfTheSensitivitySliderChangesSomething() {
        // The slider must not have a stretch at its top where the bar has already hit bottom.
        let range = KnurlSettings.Limits.palmSensitivity
        let steps = stride(from: range.lowerBound, through: range.upperBound, by: 0.05).map { KnockConfig.fitted(sensitivity: $0).threshold }
        #expect(steps.count > 10)
        #expect(zip(steps, steps.dropFirst()).allSatisfy { $0 > $1 })
        #expect(steps.last! > KnockConfig.leastThreshold)
    }

    @Test func palmTapsSurviveSaving() throws {
        var settings = KnurlSettings()
        settings.palmTaps = true
        settings.palmUnlock = true
        settings[.palm(.double)] = .openApp("com.apple.Safari")
        settings[.palm(.triple)] = .lockScreen
        let loaded = try JSONDecoder().decode(KnurlSettings.self, from: JSONEncoder().encode(settings))
        #expect(loaded == settings)
        #expect(loaded.doublePalm == .openApp("com.apple.Safari"))
        #expect(loaded.triplePalm == .lockScreen)
    }

    @Test func whatWasSetForEachSideOfTheTrackpadCarriesOverToTheCounts() throws {
        // Builds that told left from right saved an action a side and what teaching learned. Left becomes the
        // double tap, right the triple tap, the lesson is let go, and the feature stays as it was: on.
        let old = #"{"enabled":true,"palmTaps":true,"leftPalm":{"mute":{}},"rightPalm":{"lockScreen":{}},"palmSensitivity":1.2,"palmModel":{"left":[1,0,0,0,1,0],"right":[-1,0,0,0,-1,0],"usesPush":true,"usesTurn":true,"strength":0.324,"distinct":true,"told":12,"of":12}}"#
        let settings = try JSONDecoder().decode(KnurlSettings.self, from: Data(old.utf8))
        #expect(settings.palmTaps)
        #expect(settings[.palm(.double)] == .mute)
        #expect(settings[.palm(.triple)] == .lockScreen)
        #expect(settings.palmSensitivity == 1.2)
        #expect(settings.palmUnlock == false)
        #expect(settings.listensForPalmTaps)
        #expect(settings.listensForTripleTaps)
        // What is saved now wins over what an old build left behind.
        let both = #"{"leftPalm":{"mute":{}},"doublePalm":{"playPause":{}}}"#
        #expect(try JSONDecoder().decode(KnurlSettings.self, from: Data(both.utf8)).doublePalm == .playPause)
    }

    @Test func settingsFromBeforePalmTapsStillLoad() throws {
        let old = #"{"enabled":true,"rightEdge":"volume","topRightCorner":{"mute":{}}}"#
        let settings = try JSONDecoder().decode(KnurlSettings.self, from: Data(old.utf8))
        #expect(settings.palmTaps == false)
        #expect(settings[.palm(.double)] == KnurlSettings()[.palm(.double)])
        #expect(settings[.corner(.topRight)] == .mute)
    }

    @Test func unlockingDoesNotOutliveTheTapsItHangsOn() throws {
        // With the taps off the switch for unlocking is out of sight, so it must not stay on behind it.
        var settings = KnurlSettings()
        settings.palmTaps = true
        settings.palmUnlock = true
        settings.palmTaps = false
        #expect(settings.palmUnlock == false)
        settings.palmTaps = true
        #expect(settings.palmUnlock == false)
        // Nor may saved settings say so.
        let saved = #"{"palmTaps":false,"palmUnlock":true}"#
        #expect(try JSONDecoder().decode(KnurlSettings.self, from: Data(saved.utf8)).palmUnlock == false)
        #expect(try JSONDecoder().decode(KnurlSettings.self, from: Data(#"{"palmTaps":true,"palmUnlock":true}"#.utf8)).palmUnlock)
    }

    @Test func aPasswordIsCutBetweenCharactersNeverInsideOne() {
        // One key event carries twenty units of text. A character that takes two must not be split over two events.
        #expect("abc".typingChunks(atMost: 20) == [Array("abc".utf16)])
        #expect("".typingChunks(atMost: 20).isEmpty)
        let long = String(repeating: "a", count: 19) + "🔑" + "tail"
        let chunks = long.typingChunks(atMost: 20)
        #expect(chunks.map(\.count) == [19, 6])
        #expect(chunks.allSatisfy { String(utf16CodeUnits: $0, count: $0.count).unicodeScalars.allSatisfy { $0 != "\u{FFFD}" } })
        #expect(chunks.flatMap { $0 } == Array(long.utf16))
        #expect(String(repeating: "b", count: 45).typingChunks(atMost: 20).map(\.count) == [20, 20, 5])
    }

    @Test func aThirdKnockIsOnlyWaitedForWhenItMeansSomething() {
        var settings = KnurlSettings()
        #expect(settings.listensForTripleTaps == false)
        settings.triplePalm = .mute
        #expect(settings.listensForTripleTaps)
        settings.triplePalm = .none
        settings.palmUnlock = true
        #expect(settings.listensForTripleTaps)
        // Switched off altogether, nothing listens.
        settings.palmTaps = true
        settings.enabled = false
        #expect(settings.listensForPalmTaps == false)
    }
}

@Suite struct WhatAHeardTapDoes {
    private func settings(unlock: Bool = false) -> KnurlSettings {
        var settings = KnurlSettings()
        (settings.palmTaps, settings.doublePalm, settings.triplePalm) = (true, .mute, .lockScreen)
        settings.palmUnlock = unlock
        return settings
    }

    @Test func aTapRunsWhatItIsSetTo() {
        #expect(settings().effect(of: .double, locked: false, rehearsing: false) == .act)
        #expect(settings().effect(of: .triple, locked: false, rehearsing: false) == .act)
    }

    @Test func tapsTriedInTheTourRunNothing() {
        #expect(settings().effect(of: .double, locked: false, rehearsing: true) == .nothing)
        #expect(settings(unlock: true).effect(of: .triple, locked: false, rehearsing: true) == .nothing)
    }

    @Test func threeTapsUnlockOnlyAtTheLockScreenAndOnlyWhenAskedTo() {
        #expect(settings(unlock: true).effect(of: .triple, locked: true, rehearsing: false) == .unlock)
        #expect(settings(unlock: true).effect(of: .triple, locked: false, rehearsing: false) == .act)
        #expect(settings(unlock: true).effect(of: .double, locked: true, rehearsing: false) == .act)
        #expect(settings().effect(of: .triple, locked: true, rehearsing: false) == .act)
    }

    // The tour cannot be seen at the lock screen: left open on its page for taps, it must not keep the Mac locked.
    @Test func aTourLeftOpenDoesNotStopTheTapAtTheLockScreen() {
        #expect(settings(unlock: true).effect(of: .triple, locked: true, rehearsing: true) == .unlock)
        #expect(settings().effect(of: .double, locked: true, rehearsing: true) == .act)
    }
}

/// The display goes dark about five seconds after the Mac is locked, before anyone has tapped to unlock it.
@Suite struct ListeningOnceTheDisplayIsDark {
    private func settings(unlock: Bool = true) -> KnurlSettings {
        var settings = KnurlSettings()
        (settings.palmTaps, settings.doublePalm, settings.triplePalm) = (true, .mute, .playPause)
        settings.palmUnlock = unlock
        return settings
    }

    @Test func aLitDisplayIsListenedToLockedOrNot() {
        #expect(settings(unlock: false).listensForPalmTaps(dark: nil, locked: false))
        #expect(settings(unlock: false).listensForPalmTaps(dark: nil, locked: true))
        #expect(settings().listensForPalmTaps(dark: nil, locked: true))
    }

    @Test func aDarkDisplayIsNotListenedTo() {
        // A Mac whose display is off is not being tapped, and the sensor costs power while it reports.
        #expect(settings(unlock: false).listensForPalmTaps(dark: 0, locked: false) == false)
        // Locked, with nothing a tap could unlock: mute and play can wait for a lit display.
        #expect(settings(unlock: false).listensForPalmTaps(dark: 0, locked: true) == false)
        // Unlocking on, and nothing to unlock.
        #expect(settings().listensForPalmTaps(dark: 0, locked: false) == false)
    }

    @Test func atTheLockScreenTheTapThatUnlocksIsStillListenedFor() {
        #expect(settings().listensForPalmTaps(dark: 0, locked: true))
        #expect(settings().listensForPalmTaps(dark: 60, locked: true))
    }

    @Test func butOnlyForTwoMinutes() {
        // Long enough to cover the minute a Mac on battery is set to stay awake by itself; short enough that
        // a Mac left alone and kept awake by something else is not listened to for hours.
        #expect(KnurlSettings.darkListening == 120)
        #expect(settings().listensForPalmTaps(dark: 119.9, locked: true))
        #expect(settings().listensForPalmTaps(dark: 120, locked: true) == false)
        #expect(settings().listensForPalmTaps(dark: 3600, locked: true) == false)
    }

    @Test func switchedOffNothingListensInTheDarkEither() {
        var off = settings()
        off.enabled = false
        #expect(off.listensForPalmTaps(dark: nil, locked: false) == false)
        #expect(off.listensForPalmTaps(dark: 0, locked: true) == false)
        // Unlocking goes off with the taps it hangs on.
        var noTaps = settings()
        noTaps.palmTaps = false
        #expect(noTaps.listensForPalmTaps(dark: 0, locked: true) == false)
    }

    @Test func inTheDarkOnlyTheTapThatUnlocksDoesAnything() {
        #expect(settings().effect(of: .triple, locked: true, rehearsing: false, dark: 30) == .unlock)
        // Everything else stays as it was before the sensor listened past a dark display: not done.
        #expect(settings().effect(of: .double, locked: true, rehearsing: false, dark: 30) == .nothing)
        #expect(settings(unlock: false).effect(of: .triple, locked: true, rehearsing: false, dark: 30) == .nothing)
        #expect(settings().effect(of: .triple, locked: false, rehearsing: false, dark: 30) == .nothing)
        // A lit display changes none of what a tap does.
        #expect(settings().effect(of: .double, locked: true, rehearsing: false, dark: nil) == .act)
        #expect(settings().effect(of: .double, locked: true, rehearsing: false) == .act)
    }

    // The sensor is switched off by a timer, and a timer can be late. The limit holds for the tap itself.
    @Test func pastTheTwoMinutesNotEvenThreeTapsUnlock() {
        #expect(settings().effect(of: .triple, locked: true, rehearsing: false, dark: 119.9) == .unlock)
        #expect(settings().effect(of: .triple, locked: true, rehearsing: false, dark: 120) == .nothing)
        #expect(settings().effect(of: .triple, locked: true, rehearsing: false, dark: 125) == .nothing)
    }

    // Once a try has typed the password and left the Mac locked, it is the only one until somebody unlocks the Mac by
    // hand. The tap that unlocks is all that a dark display is listened past for, and it could do nothing.
    @Test func withTheOneTrySpentADarkDisplayIsNotListenedTo() {
        #expect(settings().listensForPalmTaps(dark: 0, locked: true, spent: true) == false)
        #expect(settings().listensForPalmTaps(dark: 60, locked: true, spent: true) == false)
    }

    // A double tap for mute or play still works at a lit lock screen, whatever became of the try.
    @Test func withTheOneTrySpentALitDisplayIsListenedToAllTheSame() {
        #expect(settings().listensForPalmTaps(dark: nil, locked: true, spent: true))
        #expect(settings().listensForPalmTaps(dark: nil, locked: false, spent: true))
    }

    @Test func withTheTryStillToBeHadTheTwoMinutesAreWhatTheyWere() {
        #expect(settings().listensForPalmTaps(dark: 0, locked: true, spent: false))
        #expect(settings().listensForPalmTaps(dark: 119.9, locked: true, spent: false))
        #expect(settings().listensForPalmTaps(dark: 120, locked: true, spent: false) == false)
    }

    // A Mac on its way to sleep counts as dark for good.
    @Test func aMacGoingToSleepIsNotListenedToAndItsTapsDoNothing() {
        #expect(settings().listensForPalmTaps(dark: .infinity, locked: true) == false)
        #expect(settings().effect(of: .triple, locked: true, rehearsing: false, dark: .infinity) == .nothing)
    }

    // With the taps off, or Knurl off, a lit display is not listened to either.
    @Test func withTapsOffALitDisplayIsNotListenedToEither() {
        var noTaps = settings()
        noTaps.palmTaps = false
        #expect(noTaps.listensForPalmTaps(dark: nil, locked: false) == false)
        #expect(noTaps.listensForPalmTaps(dark: nil, locked: true) == false)
        var off = settings()
        off.enabled = false
        #expect(off.listensForPalmTaps(dark: nil, locked: true) == false)
    }

    // Unlocking on changes nothing about a lit display: it is listened to while the Mac is unlocked too.
    @Test func withUnlockingOnALitDisplayIsListenedToOnAnUnlockedMacToo() {
        #expect(settings().listensForPalmTaps(dark: nil, locked: false))
    }

    // A display is dark from its first moment, not from some seconds in.
    @Test func fromItsFirstMomentInTheDarkOnlyTheTapThatUnlocksDoesAnything() {
        #expect(settings().effect(of: .double, locked: true, rehearsing: false, dark: 0) == .nothing)
        #expect(settings().effect(of: .double, locked: true, rehearsing: false, dark: 1) == .nothing)
        #expect(settings().effect(of: .triple, locked: true, rehearsing: false, dark: 0) == .unlock)
    }

    // The tour cannot be seen in the dark any more than at a lit lock screen. Left open, it changes nothing there.
    @Test func aTourLeftOpenChangesNothingInTheDark() {
        #expect(settings().effect(of: .triple, locked: true, rehearsing: true, dark: 30) == .unlock)
        #expect(settings().effect(of: .triple, locked: true, rehearsing: true, dark: 125) == .nothing)
        #expect(settings().effect(of: .double, locked: true, rehearsing: true, dark: 30) == .nothing)
        #expect(settings().effect(of: .triple, locked: false, rehearsing: true, dark: 30) == .nothing)
    }

    @Test func switchedOffATapInTheDarkDoesNothing() {
        var off = settings()
        off.enabled = false
        #expect(off.effect(of: .triple, locked: true, rehearsing: false, dark: 30) == .nothing)
        var noTaps = settings()
        noTaps.palmTaps = false
        #expect(noTaps.effect(of: .triple, locked: true, rehearsing: false, dark: 30) == .nothing)
    }
}

/// What Knurl is told about the display, and what that makes of how long it has been dark. The times are on a
/// clock that runs on while the Mac sleeps.
@Suite struct HowLongTheDisplayHasBeenDark {
    private var settings: KnurlSettings {
        var settings = KnurlSettings()
        (settings.palmTaps, settings.palmUnlock) = (true, true)
        return settings
    }

    /// At the lock screen, with unlocking on: whether a display that has been dark for this long is listened to.
    private func listenedTo(_ dark: Double?) -> Bool { settings.listensForPalmTaps(dark: dark, locked: true) }

    /// And whether three taps unlock there.
    private func unlocks(_ dark: Double?) -> Bool {
        settings.effect(of: .triple, locked: true, rehearsing: false, dark: dark) == .unlock
    }

    @Test func aLitDisplayHasNotBeenDark() {
        var display = DarkDisplay()
        #expect(display.dark(at: 100) == nil)
        display.woke()
        #expect(display.dark(at: 100) == nil)
    }

    @Test func itHasBeenDarkSinceItWentToSleep() {
        var display = DarkDisplay()
        display.slept(at: 10)
        #expect(display.dark(at: 10) == 0)
        #expect(display.dark(at: 40) == 30)
    }

    @Test func toldTwiceTheFirstTimeCounts() {
        var display = DarkDisplay()
        display.slept(at: 10)
        display.slept(at: 100)
        #expect(display.dark(at: 130) == 120)
    }

    @Test func litAgainItIsNotDark() {
        var display = DarkDisplay()
        display.slept(at: 10)
        display.woke()
        #expect(display.dark(at: 40) == nil)
        display.slept(at: 50)
        #expect(display.dark(at: 60) == 10)
    }

    // Hours asleep are hours of a dark display, should the Mac stir in the dark without having said that it slept.
    @Test func theTimeAMacSleepsCounts() {
        var display = DarkDisplay()
        display.slept(at: 10)
        let hoursOn = display.dark(at: 10 + 7200)
        #expect(hoursOn == 7200)
        #expect(listenedTo(hoursOn) == false)
        #expect(unlocks(hoursOn) == false)
    }

    // A sleeping Mac's sensor reports nothing, and a Mac that stirs in its sleep does not light its display.
    @Test func aMacGoingToSleepIsDarkForGoodUntilItsDisplayIsLit() {
        var display = DarkDisplay()
        display.slept(at: 10)
        #expect(listenedTo(display.dark(at: 11)))
        display.macGoingToSleep()
        let asleep = display.dark(at: 11)
        #expect(asleep == .infinity)
        #expect(listenedTo(asleep) == false)
        #expect(unlocks(asleep) == false)
        display.woke()
        #expect(display.dark(at: 90) == nil)
        display.slept(at: 100)
        #expect(display.dark(at: 130) == 30)
    }

    // The lid shut on a lit display: the Mac says that it is going to sleep, whatever its display has said so far.
    @Test func aMacGoingToSleepIsNotListenedToWhateverItsDisplaySays() {
        var lit = DarkDisplay()
        lit.woke()
        lit.macGoingToSleep()
        #expect(lit.dark(at: 5) == .infinity)
        lit.slept(at: 6)
        #expect(lit.dark(at: 7) == .infinity)
        // And a copy that has been told nothing of its display yet.
        var untold = DarkDisplay()
        untold.macGoingToSleep()
        #expect(untold.dark(at: 5) == .infinity)
    }

    // A copy of Knurl opened behind a dark display was not there when it went dark. It counts no two minutes
    // from its own start, which would listen to a display that had been dark for longer.
    @Test func openedBehindADarkDisplayNothingIsListenedForUntilItHasBeenLit() {
        var display = DarkDisplay()
        display.foundAsleep()
        let found = display.dark(at: 60)
        #expect(found == .infinity)
        #expect(listenedTo(found) == false)
        #expect(unlocks(found) == false)
        // Told of the same dark display once more, it still cannot say since when.
        display.slept(at: 3600)
        #expect(display.dark(at: 3630) == .infinity)
        display.woke()
        #expect(display.dark(at: 3640) == nil)
        display.slept(at: 3700)
        #expect(display.dark(at: 3730) == 30)
        #expect(listenedTo(display.dark(at: 3730)))
    }

    // What the display answers when asked is believed only until Knurl has been told something: the word that
    // it went to sleep follows at once, and has the moment with it.
    @Test func onceKnurlHasBeenToldTheDisplayIsNotFoundAsleep() {
        var display = DarkDisplay()
        display.woke()
        display.foundAsleep()
        #expect(display.dark(at: 20) == nil)
        display.slept(at: 30)
        display.foundAsleep()
        #expect(display.dark(at: 40) == 10)
    }

    // A sleep that is called off wakes no display, because none went to sleep: nobody says that the display
    // is lit. The Mac says that it woke, and the display is asked.
    @Test func aMacThatWokeWithItsDisplayLitIsListenedToAgain() {
        var display = DarkDisplay()
        display.woke()
        display.macGoingToSleep()
        #expect(display.dark(at: 5) == .infinity)
        display.macWoke(displayAsleep: false)
        #expect(display.dark(at: 6) == nil)
        #expect(settings.listensForPalmTaps(dark: display.dark(at: 6), locked: false))
        // And a copy that had been told nothing of its display before the Mac went to sleep.
        var untold = DarkDisplay()
        untold.macGoingToSleep()
        untold.macWoke(displayAsleep: false)
        #expect(untold.dark(at: 6) == nil)
    }

    // A Mac that stirs in its sleep wakes too, behind a display that stays dark. It is still not listened to.
    @Test func aMacThatWokeBehindADarkDisplayStaysDarkForGood() {
        var display = DarkDisplay()
        display.slept(at: 10)
        display.macGoingToSleep()
        display.macWoke(displayAsleep: true)
        let stirring = display.dark(at: 7200)
        #expect(stirring == .infinity)
        #expect(listenedTo(stirring) == false)
        #expect(unlocks(stirring) == false)
    }

    // Waking says nothing about how long a display has been dark: the two minutes do not start again.
    @Test func aMacThatWokeDoesNotStartTheCountOfADarkDisplayAgain() {
        var display = DarkDisplay()
        display.slept(at: 10)
        display.macWoke(displayAsleep: true)
        #expect(display.dark(at: 40) == 30)
    }
}

@Suite struct FittingToSomeonesTaps {
    /// Knocks of one size, in g.
    private func taps(_ g: Double, _ count: Int = 6) -> [Double] { Array(repeating: g, count: count) }

    @Test func fewerKnocksThanThreeDoubleTapsFitNothing() {
        #expect(TapFit.from(taps(0.030, 5)) == nil)
        #expect(TapFit.from(taps(0.030, 6)) != nil)
    }

    @Test func theBarGoesWellUnderTheSoftestTap() throws {
        let fit = try #require(TapFit.from([0.030, 0.032, 0.028, 0.035, 0.030, 0.020]))
        #expect(fit.softest == 0.020)
        // 0.4 of 0.020 g is 0.008 g: the usual bar of 0.010 g at 1.25 times the sensitivity.
        #expect(fit.sensitivity == 1.25)
        #expect(abs(fit.bar - 0.008) < 0.0001)
    }

    @Test func softTapsRaiseTheSensitivityAndFirmOnesLowerIt() throws {
        #expect(try #require(TapFit.from(taps(0.016))).sensitivity > 1)
        #expect(try #require(TapFit.from(taps(0.045))).sensitivity < 1)
    }

    @Test func tapsOfTheSizeTheUsualBarWasTunedToLeaveItNearlyAlone() throws {
        // 0.027 g: the taps measured on the Mac the usual bar was set on.
        #expect(try #require(TapFit.from(taps(0.027))).sensitivity == 0.95)
    }

    @Test func itStaysWithinWhatTheSliderCanSet() throws {
        #expect(try #require(TapFit.from(taps(0.009))).sensitivity == KnurlSettings.Limits.palmSensitivity.upperBound)
        #expect(try #require(TapFit.from(taps(0.200))).sensitivity == KnurlSettings.Limits.palmSensitivity.lowerBound)
    }

    @Test func theResultIsAStepOfTheSlider() throws {
        for g in stride(from: 0.012, through: 0.060, by: 0.001) {
            let steps = try #require(TapFit.from(taps(g))).sensitivity / KnurlSettings.Limits.palmSensitivityStep
            #expect(abs(steps - steps.rounded()) < 1e-9, "\(g) g")
        }
    }

    @Test func everyTapItWasFittedToClearsTheBarWithRoomToSpare() throws {
        // From taps barely above what the sensor can tell from the case's own shaking, to a hard rap.
        for g in stride(from: 0.012, through: 0.080, by: 0.001) {
            let fit = try #require(TapFit.from(taps(g)))
            #expect(g >= fit.bar * 1.5, "\(g) g against a bar of \(fit.bar) g")
        }
    }

    @Test func aKnockFarSofterThanTheRestIsNotOneOfTheTaps() throws {
        // A finger settling on the case between taps: under a third of the middle knock.
        #expect(try #require(TapFit.from(taps(0.030) + [0.007])).softest == 0.030)
    }

    @Test func onlyTheLatestKnocksCount() throws {
        // Careful at first, then the way the hand settles. The early ones are not far enough off to be strays.
        #expect(try #require(TapFit.from(taps(0.040, 12) + taps(0.080, 12))).softest == 0.080)
    }
}

@Suite struct OneGestureOneAction {
    /// Whether each of these is let through, asked in order.
    static func allowed(_ asks: [(CornerAction, ActionSlot, Double)]) -> [Bool] {
        var guardian = RepeatGuard()
        return asks.map { guardian.allows($0.0, from: $0.1, at: $0.2) }
    }

    @Test func theSameActionFromAnotherPlaceRightAwayIsRefused() {
        // The corner tap also shook the case, and the double tap is set to mute as well. Later it is a gesture of its own.
        #expect(Self.allowed([(.mute, .corner(.topRight), 10), (.mute, .palm(.double), 10.2), (.mute, .palm(.double), 10.8)])
            == [true, false, true])
    }

    @Test func otherActionsAndTheSamePlaceAgainAreLetThrough() {
        // Another action is another gesture. The same place again at once is the user doing it twice.
        #expect(Self.allowed([(.mute, .corner(.topRight), 10), (.playPause, .palm(.double), 10.1), (.playPause, .palm(.double), 10.3)])
            == [true, true, true])
        // A refusal does not restart the clock: half a second after the one that ran, the other place may run it.
        #expect(Self.allowed([(.playPause, .palm(.double), 10.3), (.playPause, .corner(.topLeft), 10.5), (.playPause, .corner(.topLeft), 10.85)])
            == [true, false, true])
    }

    @Test func oneGestureEchoesOnceSoOnlyOneIsRefused() {
        // The corner right after a tap on the case is the echo. The corner again is the user, however soon.
        #expect(Self.allowed([(.playPause, .palm(.double), 10.3), (.playPause, .corner(.topLeft), 10.5), (.playPause, .corner(.topLeft), 10.75)])
            == [true, false, true])
    }

    @Test func anotherActionInBetweenDoesNotHideTheEcho() {
        #expect(Self.allowed([(.mute, .corner(.topRight), 10), (.playPause, .corner(.topLeft), 10.1), (.mute, .palm(.double), 10.2)])
            == [true, true, false])
    }

    @Test func aSlowDoubleTapOnACornerIsOneGestureWithTheKnocksItMade() {
        // Fingertips at 10.0 and 10.6: the corner ran at the second. The knocks span both and are accepted later.
        var guardian = RepeatGuard()
        let corner = guardian.allows(.mute, from: .corner(.topRight), at: 10.6)
        let itsKnocks = guardian.allows(.mute, from: .palm(.double), over: 10.0...10.6)
        #expect([corner, itsKnocks] == [true, false])
        // The other way about: the taps on the case ran first, and a corner touched well after their last knock is new.
        let taps = guardian.allows(.mute, from: .palm(.double), over: 12.0...12.4)
        let cornerLater = guardian.allows(.mute, from: .corner(.topRight), at: 13.0)
        #expect([taps, cornerLater] == [true, true])
    }

    @Test func aTapOnTheCaseCountsFromItsFirstKnockThoughItIsHeardLater() {
        // The corner ran at once. The knocks it made are accepted half a second later, as a tap that began before it.
        #expect(Self.allowed([(.mute, .corner(.topRight), 10.3), (.mute, .palm(.double), 10.05)]) == [true, false])
        // A tap that began well before the corner was touched is a gesture of its own.
        #expect(Self.allowed([(.mute, .corner(.topRight), 10.3), (.mute, .palm(.double), 9.7)]) == [true, true])
    }
}

@Suite struct OpeningApps {
    @Test func openAppNeedsAnAppBeforeItIsAnAction() {
        #expect(CornerAction.Kind.openApp.action() == nil)
        #expect(CornerAction.Kind.openApp.action(keeping: .runShortcut("Start Focus")) == nil)
        let safari = CornerAction.openApp("com.apple.Safari")
        #expect(safari.kind == .openApp)
        #expect(CornerAction.Kind.openApp.action(keeping: safari) == safari)
    }

    @Test func aSlotIsACornerOrATapOnTheCase() {
        var settings = KnurlSettings()
        settings[.corner(.bottomLeft)] = .openApp("com.apple.Notes")
        settings[.palm(.triple)] = .micMute
        #expect(settings.bottomLeftCorner == .openApp("com.apple.Notes"))
        #expect(settings[.corner(.bottomLeft)] == settings[.bottomLeft])
        #expect(settings.triplePalm == .micMute)
        #expect(ActionSlot.allCases.count == 6)
    }
}

// What follows is shaped like what the motion sensor of a MacBook Air (13-inch, M4) sent on 23 December 2026,
// while its owner tapped the case, knocked on the desk beside it and bumped it by mistake. The numbers are
// made up to that shape; nothing the sensor said is kept.

@Suite struct PairingWhatTheSensorsReallySend {
    /// Eight samples at a time, each sensor in its own batch, with the counts and stamps given.
    static func pairs(samples: Range<Int>, gyroscopeFirst: Bool,
                      count: (MotionPairer.Stream, Int) -> UInt32, stamp: (Int) -> UInt32) -> [MotionPairer.Pair] {
        var pairer = MotionPairer()
        var out: [MotionPairer.Pair] = []
        for batch in stride(from: samples.lowerBound, to: samples.upperBound, by: 8) {
            let order: [MotionPairer.Stream] = gyroscopeFirst ? [.gyroscope, .accelerometer] : [.accelerometer, .gyroscope]
            for stream in order {
                for s in batch..<batch + 8 {
                    let value = stream == .accelerometer ? Vec3(Double(s), 0, 0) : Vec3(0, Double(s), 0)
                    out += pairer.feed(stream, MotionReport(count: count(stream, s), value: value, stamp: stamp(s)))
                }
            }
        }
        return out
    }

    static func usual(_ stream: MotionPairer.Stream, _ s: Int) -> UInt32 {
        UInt32(stream == .accelerometer ? s + 1000 : s - 67)
    }

    /// Every sample from the first pair on, once and in order.
    static func losesNothing(_ pairs: [MotionPairer.Pair]) -> Bool {
        pairs.allSatisfy { $0.push.x == $0.turn.y } && zip(pairs, pairs.dropFirst()).allSatisfy { $1.push.x == $0.push.x + 1 }
    }

    @Test func aStampThatComesBackTwoChangesLaterLosesNoSample() {
        // The stamp is not a clock. Of 1052 changes in 22 seconds, 52 brought back the number from two changes
        // before, and the other sensor's report with that older number is still at hand when it does.
        let stamps: [UInt32] = [1_565_824, 1_564_032, 1_565_824, 1_566_336]
        for gyroscopeFirst in [true, false] {
            // The stamp changes part of the way through a batch, as it mostly does.
            let pairs = Self.pairs(samples: 100..<900, gyroscopeFirst: gyroscopeFirst, count: Self.usual) { stamps[$0 / 16 % 4] }
            #expect(pairs.count > 750)
            #expect(Self.losesNothing(pairs))
        }
    }

    @Test func countsThatStartOverLoseNoSample() {
        // The sensors count in sixteen bits: after 65 535 comes 0, every 82 seconds, for each at its own moment.
        for gyroscopeFirst in [true, false] {
            let pairs = Self.pairs(samples: 100..<1700, gyroscopeFirst: gyroscopeFirst,
                                   count: { UInt32(($1 + ($0 == .accelerometer ? 65_000 : 64_300)) % 65_536) },
                                   stamp: { PairingTheSensors.report(.accelerometer, $0).stamp })
            #expect(pairs.count > 1550)
            #expect(Self.losesNothing(pairs))
        }
    }

    @Test func aSensorThatReallySkippedIsFollowed() {
        // The gyroscope misses a count at sample 400. From then on the same moment is one count further apart,
        // and the pairs say so once two stamp changes have.
        let pairs = Self.pairs(samples: 100..<900, gyroscopeFirst: true,
                               count: { $0 == .gyroscope && $1 >= 400 ? Self.usual($0, $1) + 1 : Self.usual($0, $1) },
                               stamp: { PairingTheSensors.report(.accelerometer, $0).stamp })
        #expect(pairs.count > 700)
        #expect(pairs.filter { $0.push.x < 400 || $0.push.x >= 448 }.allSatisfy { $0.push.x == $0.turn.y })
        #expect(pairs.last?.push.x == 899)
    }
}

/// A made-up knock as the sensor really shows one. The gyroscope answers first, about twelve milliseconds before
/// the accelerometer, which smooths what it reports. A tap on the case snaps it round: one sharp swing of two
/// samples, then a swing back that is now smaller and now larger than the first. A knock on the desk comes up
/// through the feet and turns the case in one slow swell, with the push and no sooner.
private struct Recorded {
    var at: Double
    /// Acceleration at the top of the first bounce, in g.
    var push: Vec3
    /// The gyroscope's first swing, in degrees per second.
    var swing: Vec3
    /// How large the swing back is beside the first.
    var back = 0.75
    /// How long before the push the gyroscope answers, in seconds. Nothing for a knock on the desk.
    var lead = 0.0125
    var onTheCase = true

    /// A tap on the case: 3.5 degrees per second for 0.03 g. Which way it swings goes with the spot.
    static func tap(at time: Double, size: Double = 1, way: Vec3 = Vec3(1, 0.2, 0), back: Double = 0.75, lead: Double = 0.0125) -> Recorded {
        Recorded(at: time, push: Vec3(0, 0, -0.03) * size, swing: way.unit * (3.5 * size), back: back, lead: lead)
    }

    /// A knock on the desk beside the Mac: harder than any tap, and thirty degrees per second for each g of it.
    static func onTheDesk(at time: Double, g: Double = 0.2) -> Recorded {
        Recorded(at: time, push: Vec3(0, 0, -g), swing: Vec3(1, -0.2, 0).unit * (30 * g), onTheCase: false)
    }

    func turn(at time: Double) -> Vec3 {
        guard onTheCase else {
            let since = time - at
            return since < 0 || since > 0.01 ? .zero : swing * sin(.pi * since / 0.01)
        }
        // Counted in whole samples, so that the first swing is two of them whatever the arithmetic makes of the time.
        switch Int(((time - at + lead) * 800).rounded()) {
        case 0, 1: return swing
        case 2, 3, 4: return swing * -back
        default: return .zero
        }
    }
}

/// Feeds made-up knocks of that shape through the detector and the recognizer, over the sensor's own noise.
private struct Rig {
    var detector = KnockDetector()
    var recognizer = PalmTapRecognizer()
    var knocks: [Knock] = []
    var verdicts: [PalmTapRecognizer.Verdict] = []
    private var seed: UInt64 = 7

    var counts: [Int] {
        verdicts.compactMap { if case let .tap(tap) = $0 { tap.count.rawValue } else { nil } }
    }

    private mutating func noise() -> Double {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Double(seed >> 33) / Double(1 << 31) * 2 - 1
    }

    init(seconds: Double, _ made: [Recorded]) {
        for sample in 0..<Int(seconds * 800) {
            let time = Double(sample) / 800
            var push = Vec3(0, 0, -1) + Vec3(noise(), noise(), noise()) * 0.0003
            var turn = Vec3(noise(), noise(), noise()) * 0.17
            for knock in made {
                let since = time - knock.at
                push = push + knock.push * (since < 0 ? 0 : exp(-since / 0.08) * sin(2 * .pi * 40 * since) / 0.925)
                turn = turn + knock.turn(at: time)
            }
            if let knock = detector.feed(push: push, turn: turn) {
                knocks.append(knock)
                recognizer.knock(knock)
            }
            if let verdict = recognizer.poll(at: detector.time, still: detector.isStill) { verdicts.append(verdict) }
        }
    }
}

@Suite struct KnocksAsTheSensorShowsThem {
    static func way(_ knock: Knock) -> Vec3 {
        Vec3(knock.signature[3], knock.signature[4], knock.signature[5])
    }

    @Test func theWayIsThatOfTheFirstSwingHoweverLargeTheSwingBack() throws {
        for back in [0.4, 0.75, 1.2] {
            let rig = Rig(seconds: 2, [.tap(at: 1, back: back)])
            let knock = try #require(rig.knocks.first)
            #expect(rig.knocks.count == 1)
            #expect(Self.way(knock).dot(Vec3(1, 0.2, 0).unit) > 0.9, "swing back \(back): \(knock.signature)")
        }
    }

    @Test func theSwingIsFoundAsFarAheadOfTheKnockAsItComes() throws {
        // It began 12 to 17 milliseconds before the knock in every tap that was recorded.
        for lead in [0.00625, 0.0125, 0.02] {
            let rig = Rig(seconds: 2, [.tap(at: 1, way: Vec3(-0.3, 1, 0), lead: lead)])
            let knock = try #require(rig.knocks.first)
            #expect(Self.way(knock).dot(Vec3(-0.3, 1, 0).unit) > 0.9, "lead \(lead): \(knock.signature)")
        }
    }

    @Test func aSoftTapStillTurnedTheCase() throws {
        // The softest tap that was recorded, 0.019 g, turned the case 2.1 degrees per second in its sharpest
        // reading and 0.45 averaged over ten milliseconds, which is barely over what that average needs to count.
        // A tap a little softer has to count too: its one reading stands four times clear of the gyroscope's noise.
        let rig = Rig(seconds: 2, [.tap(at: 1, size: 0.4, back: 0.4)])
        let knock = try #require(rig.knocks.first)
        #expect(knock.strength < 0.016)
        #expect(knock.turn > 0)
        #expect(Self.way(knock).dot(Vec3(1, 0.2, 0).unit) > 0.9, "\(knock.signature)")
    }
}

/// Where the first swing begins and where it ends, on bursts short enough to follow by eye.
/// Readings are in degrees per second.
@Suite struct WhereTheFirstSwingBeginsAndEnds {
    /// One reading smaller than this is not told apart from the gyroscope's noise.
    private let least = KnockConfig().leastSwing
    private func way(_ burst: [Vec3]) -> Vec3 { KnockDetector.firstSwing(burst, least: least) }
    /// How far the way read from a burst lies from the one it should be. Both are one long.
    private func off(_ burst: [Vec3], from expected: Vec3) -> Double { (way(burst) - expected).length }

    @Test func aStirTheOtherWayAheadOfTheSwingDoesNotSetTheWay() {
        // Clear of the noise and under a quarter of the burst: the burst's own beginnings.
        let burst = [Vec3(-1, 0, 0), Vec3(8, 0, 0), Vec3(6, 0, 0)]
        #expect(way(burst).dot(Vec3(1, 0, 0)) > 0.99, "\(way(burst))")
    }

    @Test func aReadingInsideTheNoiseDoesNotBeginTheSwing() {
        // Over a quarter of this small burst, and still under what one reading has to reach.
        let burst = [Vec3(-0.8, 0, 0) * least, Vec3(2, 0, 0) * least]
        #expect(way(burst).dot(Vec3(1, 0, 0)) > 0.99, "\(way(burst))")
    }

    @Test func aReadingJustClearOfTheNoiseBeginsTheSwing() {
        // The first falls short of what one reading has to reach by a twentieth. The second clears it by as much.
        let burst = [Vec3(-0.95, 0, 0) * least, Vec3(1.05, 0, 0) * least]
        #expect(off(burst, from: Vec3(1, 0, 0)) < 1e-9, "\(way(burst))")
    }

    @Test func theSwingEndsWhereTheCaseTurnsBack() {
        // What comes after the swing back is the case ringing. It points where it likes and is no part of the way.
        let burst = [Vec3(4, 0, 0), Vec3(-3, 0, 0), Vec3(2, 5, 0)]
        #expect(way(burst).dot(Vec3(1, 0, 0)) > 0.99, "\(way(burst))")
    }

    @Test func theWayIsTheWholeSwingAddedUp() {
        // The largest reading is the swing back, 12 long. A quarter of that is 3: the first reading, 2.8, falls
        // short of it and the second begins the swing. Three readings keep turning its way, the third nearly
        // square to where it began. Then the case turns back.
        let burst = [Vec3(-2.8, 0, 0), Vec3(4, 0, 0), Vec3(4, 4, 0), Vec3(0, 3, 0), Vec3(-2, 1, 0), Vec3(-9, -8, 0)]
        #expect(off(burst, from: Vec3(8, 7, 0).unit) < 1e-9, "\(way(burst))")
    }

    @Test func aReadingThatTurnsNeitherWayEndsTheSwing() {
        // Square to the swing so far: not with it, so the swing is over, and what follows is no part of it.
        let burst = [Vec3(4, 0, 0), Vec3(0, 3, 0), Vec3(5, 0, 0)]
        #expect(off(burst, from: Vec3(1, 0, 0)) < 1e-9, "\(way(burst))")
    }

    @Test func aSwingBackInsideTheNoiseStillEndsTheSwing() {
        // What begins a swing has to stand clear of the noise. What ends one does not.
        let burst = [Vec3(4, 0, 0), Vec3(-0.4, 0, 0) * least, Vec3(3, 3, 0)]
        #expect(off(burst, from: Vec3(1, 0, 0)) < 1e-9, "\(way(burst))")
    }

    @Test func aReadingOfJustAQuarterBeginsTheSwing() {
        // The largest reading is 4 long and a quarter of that is 1, which the first reading reaches and no more.
        let burst = [Vec3(-1, 0, 0), Vec3(4, 0, 0)]
        #expect(off(burst, from: Vec3(-1, 0, 0)) < 1e-9, "\(way(burst))")
    }

    @Test func aReadingAThousandthShortOfAQuarterDoesNot() {
        let burst = [Vec3(-0.999, 0, 0), Vec3(4, 0, 0)]
        #expect(off(burst, from: Vec3(1, 0, 0)) < 1e-9, "\(way(burst))")
    }

    @Test func theSwingLastsAsLongAsTheCaseKeepsTurning() {
        // Six readings, each turning with all that came before it. No count ends a swing.
        let burst = [Vec3(4, 0, 0), Vec3(4, 1, 0), Vec3(3, 3, 0), Vec3(0, 6, 0), Vec3(-1, 5, 0), Vec3(-2, 3, 0)]
        #expect(off(burst, from: Vec3(8, 18, 0).unit) < 1e-9, "\(way(burst))")
    }

    @Test func aReadingIsHeldAgainstTheWholeSwingSoFar() {
        // The last reading turns against the largest one before it, and with all of them added up.
        let burst = [Vec3(5, 0, 0), Vec3(0.1, 4, 0), Vec3(0.1, 4, 0), Vec3(-1, 3, 0)]
        #expect(off(burst, from: Vec3(4.2, 11, 0).unit) < 1e-9, "\(way(burst))")
    }

    @Test func aReadingNearlySquareToTheSwingIsStillPartOfIt() {
        // Eighty-eight and a half degrees from the swing so far.
        let burst = [Vec3(4, 0, 0), Vec3(0.1, 4, 0)]
        #expect(off(burst, from: Vec3(4.1, 4, 0).unit) < 1e-9, "\(way(burst))")
    }

    @Test func aReadingInsideTheNoiseThatTurnsWithTheSwingDoesNotEndIt() {
        let burst = [Vec3(4, 0, 0), Vec3(0.6, 0, 0) * least, Vec3(0.5, 4, 0)]
        #expect(off(burst, from: Vec3(4.8, 4, 0).unit) < 1e-9, "\(way(burst))")
    }

    @Test func theWayHasAllThreeAxes() {
        // Every burst above lies flat. The case turns about all three axes.
        let burst = [Vec3(1, 2, 2), Vec3(2, 1, 2)]
        #expect(off(burst, from: Vec3(3, 3, 4).unit) < 1e-9, "\(way(burst))")
    }

    @Test func aBurstInsideTheNoiseHasNoWay() {
        let burst = [Vec3(0.9, 0, 0) * least, Vec3(-0.9, 0.3, 0) * least]
        #expect(way(burst) == .zero, "\(way(burst))")
    }

    @Test func aReadingIsHeldAgainstTheSwingFromItsFirstReadingOn() {
        // The last reading turns with each of the three before it. The first is what it turns against.
        let burst = [Vec3(10, 0, 0), Vec3(1, 3, 0), Vec3(1, 3, 0), Vec3(1, 3, 0), Vec3(-2, 2, 0)]
        #expect(off(burst, from: Vec3(13, 9, 0).unit) < 1e-9, "\(way(burst))")
    }

    @Test func aReadingIsHeldAgainstAllFortySevenReadingsBeforeIt() {
        // The last reading turns with the forty-six before it. The first is what it turns against.
        let burst = [Vec3(100, 0, 0)] + Array(repeating: Vec3(1, 3, 0), count: 46) + [Vec3(-2, 2, 0)]
        #expect(off(burst, from: Vec3(146, 138, 0).unit) < 1e-9, "\(way(burst))")
    }

    @Test func theTurnBackIsJudgedOnAllThreeAxes() {
        // On two axes each second reading turns with the first. The axis left out is the one it turns back on.
        for (first, second) in [(Vec3(1, 0, 3), Vec3(0.5, 0, -3)), (Vec3(3, 1, 0), Vec3(-3, 0.5, 0)),
                                (Vec3(0, 3, 1), Vec3(0, -3, 0.5))] {
            #expect(off([first, second], from: first.unit) < 1e-9, "\(way([first, second]))")
        }
    }

    @Test func aReadingsSizeCountsAllThreeAxes() {
        // On two axes each first reading is a twentieth of the second. With the third it is three quarters of it.
        for (first, second) in [(Vec3(0.2, 0, 3), Vec3(-4, 0, 0)), (Vec3(3, 0.2, 0), Vec3(0, -4, 0)),
                                (Vec3(0, 3, 0.2), Vec3(0, 0, -4))] {
            #expect(off([first, second], from: first.unit) < 1e-9, "\(way([first, second]))")
        }
    }

    @Test func aSwingOfFortyEightReadingsIsAddedUpWhole() {
        let burst = Array(repeating: Vec3(2, 0, 0), count: 47) + [Vec3(1, 6, 0)]
        #expect(off(burst, from: Vec3(95, 6, 0).unit) < 1e-9, "\(way(burst))")
    }

    @Test func oneReadingAtTheEdgeOfTheNoiseIsASwing() {
        let burst = [Vec3(1, 0, 0) * least]
        #expect(off(burst, from: Vec3(1, 0, 0)) < 1e-9, "\(way(burst))")
    }

    @Test func aFirstReadingAtTheEdgeOfTheNoiseBeginsTheSwing() {
        let burst = [Vec3(-1, 0, 0) * least, Vec3(2, 0, 0) * least]
        #expect(off(burst, from: Vec3(-1, 0, 0)) < 1e-9, "\(way(burst))")
    }

    @Test func aFirstReadingAThousandthInsideTheNoiseDoesNot() {
        let burst = [Vec3(-0.999, 0, 0) * least, Vec3(2, 0, 0) * least]
        #expect(off(burst, from: Vec3(1, 0, 0)) < 1e-9, "\(way(burst))")
    }

    @Test func aTinyReadingThatTurnsWithTheSwingIsAddedToIt() {
        // About a hundredth of what one reading has to reach to begin a swing.
        let burst = [Vec3(2, 0, 0) * least, Vec3(0.01, 0.002, 0) * least, Vec3(0.4, 2, 0) * least]
        #expect(off(burst, from: Vec3(2.41, 2.002, 0).unit) < 1e-9, "\(way(burst))")
    }

    @Test func aTinySwingBackStillEndsTheSwing() {
        // A hundredth of what one reading has to reach to begin a swing.
        let burst = [Vec3(2, 0, 0) * least, Vec3(-0.01, 0, 0) * least, Vec3(1, 4, 0) * least]
        #expect(off(burst, from: Vec3(1, 0, 0)) < 1e-9, "\(way(burst))")
    }

    @Test func theQuarterIsOfTheLargestReadingHoweverLarge() {
        // The first reading is eight times the noise, and a fiftieth of the largest.
        let burst = [Vec3(-8, 0, 0) * least, Vec3(400, 0, 0) * least]
        #expect(off(burst, from: Vec3(1, 0, 0)) < 1e-9, "\(way(burst))")
    }
}

@Suite struct TapsAsTheSensorShowsThem {
    @Test func tapsOnOneSpotAreATapThoughTheirSwingsBackDiffer() {
        // What the owner's journal called "the taps landed in different places": 7 of 10 triple taps on one spot.
        #expect(Rig(seconds: 2, [.tap(at: 1, back: 0.4), .tap(at: 1.2, back: 1.2)]).counts == [2])
        #expect(Rig(seconds: 2.5, [.tap(at: 1, back: 1.2), .tap(at: 1.3, back: 0.4), .tap(at: 1.6, back: 0.75)]).counts == [3])
    }

    @Test func softTapsAreATap() {
        #expect(Rig(seconds: 2, [.tap(at: 1, size: 0.4, back: 0.4), .tap(at: 1.25, size: 0.4, back: 0.4)]).counts == [2])
    }

    @Test func tapsOnOppositeSpotsAreStillNotATap() {
        let rig = Rig(seconds: 2, [.tap(at: 1, way: Vec3(1, 0.2, 0)), .tap(at: 1.2, way: Vec3(-1, -0.2, 0))])
        #expect(rig.verdicts == [.ignored(.unlike)])
    }

    @Test func knocksOnTheDeskAreNotATap() {
        // Three pairs of these were taken for double taps: 0.45 and 0.42 g, 0.21 and 0.24 g, 0.11 and 0.20 g.
        let rig = Rig(seconds: 2, [.onTheDesk(at: 1, g: 0.2), .onTheDesk(at: 1.25, g: 0.24)])
        #expect(rig.knocks.count == 2)
        #expect(rig.verdicts == [.ignored(.throughTheDesk)])
    }

    @Test func aTapWithAKnockOnTheDeskIsNotATap() {
        // One knock that came through the desk is enough: two taps on the case are both on the case.
        let rig = Rig(seconds: 2, [.tap(at: 1, size: 1.5), .onTheDesk(at: 1.25, g: 0.06)])
        #expect(rig.knocks.count == 2)
        #expect(rig.verdicts == [.ignored(.throughTheDesk)])
    }

    // Three taps unlock the Mac, so three knocks are held to the desk as two are.
    @Test func threeKnocksOnTheDeskAreNotATripleTap() {
        let rig = Rig(seconds: 2.5, [.onTheDesk(at: 1, g: 0.2), .onTheDesk(at: 1.2, g: 0.22), .onTheDesk(at: 1.4, g: 0.2)])
        #expect(rig.knocks.count == 3)
        #expect(rig.verdicts == [.ignored(.throughTheDesk)])
    }

    @Test func twoTapsAndAKnockOnTheDeskAreNotATripleTap() {
        let rig = Rig(seconds: 2.5, [.tap(at: 1), .tap(at: 1.2), .onTheDesk(at: 1.4, g: 0.06)])
        #expect(rig.knocks.count == 3)
        #expect(rig.verdicts == [.ignored(.throughTheDesk)])
    }

    @Test func aKnockOnTheDeskAheadOfATapIsNotATapEither() {
        let rig = Rig(seconds: 2, [.onTheDesk(at: 1, g: 0.06), .tap(at: 1.25, size: 1.5)])
        #expect(rig.knocks.count == 2)
        #expect(rig.verdicts == [.ignored(.throughTheDesk)])
    }

    // It is how sharply a knock turns the case for its strength that tells, not the strength.
    @Test func hardTapsOnTheCaseAreStillATap() {
        let rig = Rig(seconds: 2, [.tap(at: 1, size: 4), .tap(at: 1.2, size: 1.6)])
        #expect(rig.knocks.count == 2)
        #expect(rig.counts == [2])
    }

    /// What the recognizer makes of knocks 0.2 s apart that each snapped the case round by this many degrees per
    /// second for each g of their strength.
    static func verdicts(snaps: [Double], strength: Double = 0.2) -> [PalmTapRecognizer.Verdict] {
        var recognizer = PalmTapRecognizer()
        var verdicts: [PalmTapRecognizer.Verdict] = []
        var pending = snaps.enumerated().map {
            Knock(time: 1 + 0.2 * Double($0.offset), strength: strength, turn: 1, signature: [1, 0, 0, 0, 1, 0], snap: $0.element * strength)
        }
        for tick in 0...Int(3 * 800) {
            let time = Double(tick) / 800
            if let next = pending.first, next.time <= time {
                pending.removeFirst()
                recognizer.knock(next)
            }
            if let verdict = recognizer.poll(at: time) { verdicts.append(verdict) }
        }
        return verdicts
    }

    static func counts(snaps: [Double]) -> [Int] {
        verdicts(snaps: snaps).compactMap { if case let .tap(tap) = $0 { tap.count.rawValue } else { nil } }
    }

    // The bar stands between what was measured: 46 was the most of 19 knocks on the desk out of 21, and 87 the
    // least of the taps on the case.
    @Test func theBarStandsBetweenTheDeskAndTheCaseAsTheyWereMeasured() {
        #expect(Self.verdicts(snaps: [46, 46]) == [.ignored(.throughTheDesk)])
        #expect(Self.verdicts(snaps: [46, 46, 46]) == [.ignored(.throughTheDesk)])
        #expect(Self.counts(snaps: [87, 87]) == [2])
        #expect(Self.counts(snaps: [87, 87, 87]) == [3])
        // One knock under the bar is enough, wherever it comes among the three.
        #expect(Self.verdicts(snaps: [46, 87, 87]) == [.ignored(.throughTheDesk)])
        #expect(Self.verdicts(snaps: [87, 46, 87]) == [.ignored(.throughTheDesk)])
        #expect(Self.verdicts(snaps: [87, 87, 46]) == [.ignored(.throughTheDesk)])
    }
}

/// With a verdict the recognizer names the knocks it is about. The developer build's tap journal lists those and no
/// others: a rule tuned on a list with a neighbour's knocks in it is tuned on the wrong numbers.
@Suite struct WhichKnocksAVerdictIsAbout {
    typealias Hit = PalmTapsCounted.Hit
    static let theOtherWay: [Double] = [-1, 0, 0, 0, -1, 0]

    /// What the recognizer makes of these knocks, and when the knocks each verdict is about began.
    static func judged(_ hits: [Hit], until end: Double = 4) -> [(verdict: PalmTapRecognizer.Verdict, times: [Double])] {
        var recognizer = PalmTapRecognizer()
        var out: [(PalmTapRecognizer.Verdict, [Double])] = []
        var pending = hits
        for tick in 0...Int(end * 800) {
            let time = Double(tick) / 800
            if let next = pending.first, next.at <= time {
                pending.removeFirst()
                recognizer.knock(Knock(time: next.at, strength: next.strength, turn: next.turn, signature: next.signature))
            }
            if let verdict = recognizer.poll(at: time) { out.append((verdict, recognizer.judged.map(\.time))) }
        }
        return out
    }

    @Test func aRunIsToldWithoutTheTapBeforeIt() throws {
        // A double tap, and less than two seconds after it two knocks that swung the case opposite ways.
        let told = Self.judged([Hit(at: 1), Hit(at: 1.2), Hit(at: 2), Hit(at: 2.2, signature: Self.theOtherWay)])
        try #require(told.count == 2)
        #expect(told[0].times == [1, 1.2])
        #expect(told[1].verdict == .ignored(.unlike))
        #expect(told[1].times == [2, 2.2])
    }

    @Test func aStrayIsNotAmongThem() {
        // Between the two knocks, and before them: both times too faint beside them to count.
        for stray in [1.1, 0.85] {
            let hits = [Hit(at: 1), Hit(at: stray, strength: 0.008), Hit(at: 1.2, signature: Self.theOtherWay)]
            let told = Self.judged(hits.sorted { $0.at < $1.at })
            #expect(told.map(\.verdict) == [.ignored(.unlike)])
            #expect(told.map(\.times) == [[1, 1.2]])
        }
    }

    @Test func theKnockThatBrokeARunIsAmongThem() {
        for (reason, times) in [(PalmTapRecognizer.Reason.rattle, [1, 1.09]), (.tooMany, [1, 1.2, 1.4, 1.5]),
                                (.outOfStep, [1, 1.45, 1.56])] {
            let told = Self.judged(times.map { Hit(at: $0) })
            #expect(told.map(\.verdict) == [.ignored(reason)])
            #expect(told.map(\.times) == [times])
        }
    }

    @Test func aKnockThatComesOnceTheWaitIsOverBelongsToTheNextRun() {
        // The wait for a third knock ends at 1.52 s and the verdict would come at 1.56. The knock in between brings
        // it on early, and is the first of a run of its own.
        let told = Self.judged([Hit(at: 1), Hit(at: 1.2, signature: Self.theOtherWay),
                                Hit(at: 1.54), Hit(at: 1.74, signature: Self.theOtherWay)])
        #expect(told.map(\.verdict) == [.ignored(.unlike), .ignored(.unlike)])
        #expect(told.map(\.times) == [[1, 1.2], [1.54, 1.74]])
    }

    @Test func oneKnockAloneIsToldAlone() {
        let told = Self.judged([Hit(at: 1), Hit(at: 1.2), Hit(at: 2)])
        #expect(told.last?.verdict == .ignored(.alone))
        #expect(told.last?.times == [2])
    }
}

/// Both sensors count in sixteen bits, and the count is kept in 32.
@Suite struct HowFarOneReportIsAheadOfAnother {
    private func lead(of count: UInt32, over earlier: UInt32) -> UInt16 {
        MotionReport(count: count, value: .zero, stamp: 0).lead(over: MotionReport(count: earlier, value: .zero, stamp: 0))
    }

    @Test func theNextReportIsOneAhead() {
        #expect(lead(of: 4, over: 3) == 1)
        // The count starts over after 65 535, about every 82 seconds. Nothing is missing there.
        #expect(lead(of: 0, over: 65_535) == 1)
    }

    @Test func aReportThatIsMissingShowsAlsoWhereTheCountStartsOver() {
        #expect(lead(of: 5, over: 3) == 2)
        #expect(lead(of: 1, over: 65_535) == 2)
        #expect(lead(of: 0, over: 65_534) == 2)
    }
}
