import Foundation
import Testing
@testable import KnurlCore

private func said(_ value: Double, _ most: Double, _ says: String, least: Double = 0, width: Double = 700) -> SeekBar.Said {
    SeekBar.Said(value: value, least: least, most: most, says: says, width: width)
}

// MARK: What a slider says

/// The first four are what YouTube's page said to Accessibility in WebKit on a MacBook Air (13-inch, M4) with macOS
/// 26.5.2 on 26 December 2026. The rest are made up after other ways of writing a time.
@Suite struct WhatASeekBarSays {
    @Test func aBarInSecondsWithItsTimesInWords() throws {
        let reading = try #require(SeekBar.reading(of: said(25, 634, "0 Minutes 25 Seconds of 10 Minutes 34 Seconds")))
        #expect(reading.position == 25)
        #expect(reading.length == 634)
    }

    /// A bar that nobody looks at is not kept up, and still says how long the video is.
    @Test func aBarThatStandsAtTheStartStillGivesTheLength() throws {
        let reading = try #require(SeekBar.reading(of: said(0, 634, "0 Minutes 0 Seconds of 10 Minutes 34 Seconds")))
        #expect(reading.position == 0)
        #expect(reading.length == 634)
    }

    @Test func aVolumeSliderIsNoSeekBar() {
        #expect(SeekBar.reading(of: said(100, 100, "100% volume", width: 40)) == nil)
        #expect(SeekBar.reading(of: said(40, 100, "40% volume", width: 40)) == nil)
    }

    /// The player that YouTube puts into other sites says a share and no time.
    @Test func aBarThatSaysOnlyAShareIsNotRead() {
        #expect(SeekBar.reading(of: said(3, 100, "3%", width: 1040)) == nil)
    }

    @Test func hoursCount() throws {
        let reading = try #require(SeekBar.reading(of: said(3723, 7200, "1 Hours 2 Minutes 3 Seconds of 2 Hours 0 Minutes 0 Seconds")))
        #expect(reading.position == 3723)
        #expect(reading.length == 7200)
    }

    @Test func theTimeGoneMayBeWrittenShorterThanTheLength() throws {
        let reading = try #require(SeekBar.reading(of: said(303, 3723, "5 Minutes 3 Seconds of 1 Hours 2 Minutes 3 Seconds")))
        #expect(reading.position == 303)
        #expect(reading.length == 3723)
        let short = try #require(SeekBar.reading(of: said(25, 634, "25 seconds of 10 minutes 34 seconds")))
        #expect(short.position == 25)
        #expect(short.length == 634)
    }

    /// A bar that counts in shares and writes the times beside them, as a clock would.
    @Test func aBarInSharesWithItsTimesAsAClock() throws {
        let reading = try #require(SeekBar.reading(of: said(12.5, 100, "0:45 of 6:00")))
        #expect(abs(reading.position - 45) < 0.01)
        #expect(reading.length == 360)
        let unit = try #require(SeekBar.reading(of: said(0.25, 1, "01:30 / 06:00")))
        #expect(abs(unit.position - 90) < 0.01)
        #expect(unit.length == 360)
    }

    /// The first is what the W3C's own example of a seek slider said to Accessibility in WebKit, on the same Mac on
    /// the same day: it leaves out a part that is nought. The rest are made up after it.
    @Test func aPartThatIsNoughtMayBeLeftOutWhereTheNumbersSayWhich() throws {
        let example = try #require(SeekBar.reading(of: said(90, 300, "1 Minute 30 Seconds of 5 Minutes", width: 14)))
        #expect(example.position == 90)
        #expect(example.length == 300)
        let onTheMinute = try #require(SeekBar.reading(of: said(120, 634, "2 Minutes of 10 Minutes 34 Seconds")))
        #expect(onTheMinute.position == 120)
        #expect(onTheMinute.length == 634)
        let hours = try #require(SeekBar.reading(of: said(5, 7200, "5 Seconds of 2 Hours")))
        #expect(hours.position == 5)
        #expect(hours.length == 7200)
        let between = try #require(SeekBar.reading(of: said(3605, 7200, "1 Hour 5 Seconds of 2 Hours")))
        #expect(between.position == 3605)
        #expect(between.length == 7200)
        let hoursAndMinutes = try #require(SeekBar.reading(of: said(600, 5400, "10 Minutes of 1 Hour 30 Minutes")))
        #expect(hoursAndMinutes.position == 600)
        #expect(hoursAndMinutes.length == 5400)
        let atTheStart = try #require(SeekBar.reading(of: said(0, 300, "0 Seconds of 5 Minutes")))
        #expect(atTheStart.position == 0)
        #expect(atTheStart.length == 300)
        let least = try #require(SeekBar.reading(of: said(190, 400, "1 Minute 30 Seconds of 5 Minutes", least: 100)))
        #expect(least.position == 90)
        #expect(least.length == 300)
    }

    /// Only a slider that counts in seconds says which part was left out. One that counts a share does not, and
    /// neither do words alone, and what is no time stays none.
    @Test func aPartIsNotGuessedAt() {
        // A share: 30 of 100 could be 1:30 of 5 minutes, and "Page 25 of 634" could be 25 minutes of 634.
        #expect(SeekBar.reading(of: said(30, 100, "1 Minute 30 Seconds of 5 Minutes")) == nil)
        #expect(SeekBar.reading(of: said(25, 634, "Page 25 of 634")) == nil)
        #expect(SeekBar.reading(of: said(3, 5, "3 of 5")) == nil)
        #expect(SeekBar.reading(of: said(25, 634, "25 – 634")) == nil)
        // The numbers say another place or another length than any way of reading the words.
        #expect(SeekBar.reading(of: said(200, 300, "1 Minute 30 Seconds of 5 Minutes")) == nil)
        #expect(SeekBar.reading(of: said(90, 500, "1 Minute 30 Seconds of 5 Minutes")) == nil)
        // One time is none, whatever the numbers say.
        #expect(SeekBar.reading(of: said(90, 300, "1 Minute 30 Seconds")) == nil)
        #expect(SeekBar.reading(of: said(300, 300, "5 Minutes")) == nil)
    }

    @Test func noWordIsRead() throws {
        for says in ["0 Minuten 25 Sekunden von 10 Minuten 34 Sekunden", "0 分 25 秒 / 10 分 34 秒", "٠:٢٥ / ١٠:٣٤", "0:25–10:34"] {
            let reading = try #require(SeekBar.reading(of: said(25, 634, says)), "\(says)")
            #expect(reading.position == 25)
            #expect(reading.length == 634)
        }
    }

    @Test func aLeastThatIsNotNought() throws {
        let reading = try #require(SeekBar.reading(of: said(125, 734, "0:25 of 10:34", least: 100)))
        #expect(reading.position == 25)
        #expect(reading.length == 634)
    }

    /// A length is written in minutes and seconds. One number is a page, a mark out of five, a price.
    @Test func whatIsNoTimeIsNotRead() {
        #expect(SeekBar.reading(of: said(3, 5, "3 of 5")) == nil)
        #expect(SeekBar.reading(of: said(25, 634, "Page 25 of 634")) == nil)
        #expect(SeekBar.reading(of: said(25, 634, "25 – 634")) == nil)
        #expect(SeekBar.reading(of: said(25, 634, "25 seconds")) == nil)
        #expect(SeekBar.reading(of: said(25, 634, "")) == nil)
        #expect(SeekBar.reading(of: said(25, 634, "a quarter of the way")) == nil)
        // Words that count are no digits: 十 is ten, and no clock is written with it.
        #expect(SeekBar.reading(of: said(25, 634, "〇:二五 / 十:三四")) == nil)
    }

    @Test func wordsAndNumbersHaveToAgree() {
        // The words say 0:25 and the number says 300.
        #expect(SeekBar.reading(of: said(300, 634, "0 Minutes 25 Seconds of 10 Minutes 34 Seconds")) == nil)
        // The words say 10:34 and the numbers end at 900.
        #expect(SeekBar.reading(of: said(25, 900, "0 Minutes 25 Seconds of 10 Minutes 34 Seconds")) == nil)
        // A share that is somewhere else than the times.
        #expect(SeekBar.reading(of: said(80, 100, "0:45 of 6:00")) == nil)
        // More time gone than there is.
        #expect(SeekBar.reading(of: said(700, 634, "11:40 of 10:34")) == nil)
    }

    @Test func numbersThatAreNoneAreNotRead() {
        #expect(SeekBar.reading(of: said(.nan, 634, "0:25 of 10:34")) == nil)
        #expect(SeekBar.reading(of: said(25, 634, "0:25 of 10:34", least: 634)) == nil)
        #expect(SeekBar.reading(of: said(25, .infinity, "0:25 of 10:34")) == nil)
        #expect(SeekBar.reading(of: said(0, 0, "0:00 of 0:00")) == nil)
    }

    /// A browser may give a page's sliders no numbers until a screen reader is switched on, and their words all the
    /// same. Both ends are nought then, and the words are all there is to go by.
    @Test func wordsAloneWhereThereAreNoNumbers() throws {
        let reading = try #require(SeekBar.reading(of: said(.nan, 0, "3 Minutes 25 Seconds of 10 Minutes 0 Seconds")))
        #expect(reading.position == 205)
        #expect(reading.length == 600)
        // Two times written alike are told apart in the middle: this is not nought of 25:10:34.
        let clock = try #require(SeekBar.reading(of: said(0, 0, "0:25 of 10:34")))
        #expect(clock.position == 25)
        #expect(clock.length == 634)
        let short = try #require(SeekBar.reading(of: said(0, 0, "0:05 of 1:30")))
        #expect(short.position == 5)
        #expect(short.length == 90)
        let long = try #require(SeekBar.reading(of: said(0, 0, "25 seconds of 1 hour 2 minutes 3 seconds")))
        #expect(long.position == 25)
        #expect(long.length == 3723)
        // What says no two times is no seek bar here either.
        #expect(SeekBar.reading(of: said(.nan, 0, "100% volume")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "25 of 634")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "11:40 of 10:34")) == nil)
        // And numbers that are there still have to agree with the words.
        #expect(SeekBar.reading(of: said(50, 100, "03:25 of 10:00")) == nil)
    }

    /// With words alone nothing says which part of a time was left out for being nought, so such words are parted in
    /// the wrong place. This is what happens today, written down so that a change to it is seen.
    @Test func wordsAloneThatLeaveOutAPartArePartedInTheWrongPlace() throws {
        let reading = try #require(SeekBar.reading(of: said(.nan, 0, "1 Minute 30 Seconds of 5 Minutes")))
        #expect(reading.position == 1)
        #expect(reading.length == 1805)
        // Once its video has moved, such a bar says another length, or no whole at all.
        let moved = try #require(SeekBar.reading(of: said(.nan, 0, "1 Minute 35 Seconds of 5 Minutes")))
        #expect(moved.length != reading.length)
        #expect(SeekBar.reading(of: said(.nan, 0, "1 Minute 31 Seconds")) == nil)
    }

    /// A point, a comma or a thin space between two digits makes one number of them, as in a price, a mark out of
    /// five or a count in the thousands. One number is no time, however it is written.
    @Test func digitsWithAPointOrACommaBetweenThemAreOneNumber() throws {
        #expect(SeekBar.reading(of: said(3, 5, "3.0 of 5.0")) == nil)
        #expect(SeekBar.reading(of: said(50, 100, "50.0 of 100.0")) == nil)
        #expect(SeekBar.reading(of: said(1000, 5000, "1,000 of 5,000")) == nil)
        #expect(SeekBar.reading(of: said(0, 1000, "$0 to $1,000")) == nil)
        #expect(SeekBar.reading(of: said(3.5, 5, "3,5 von 5,0")) == nil)
        #expect(SeekBar.reading(of: said(1000, 5000, "1\u{202F}000 sur 5\u{202F}000")) == nil)
        #expect(SeekBar.reading(of: said(1000, 5000, "1\u{A0}000 von 5\u{A0}000")) == nil)
        #expect(SeekBar.reading(of: said(1000, 5000, "1'000 von 5'000")) == nil)
        #expect(SeekBar.reading(of: said(1000, 5000, "١٬٠٠٠ / ٥٬٠٠٠")) == nil)
        // Nor where a browser gives no numbers to hold the words to.
        #expect(SeekBar.reading(of: said(.nan, 0, "3.0 of 5.0")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "$10.00 to $50.00")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "1,000 of 5,000")) == nil)
        // A time that is written to the tenth of a second is still one.
        let fine = try #require(SeekBar.reading(of: said(45.2, 360.5, "0:45.2 of 6:00.5")))
        #expect(abs(fine.position - 45.2) < 0.01)
        #expect(abs(fine.length - 360.5) < 0.01)
        let comma = try #require(SeekBar.reading(of: said(45.2, 360.5, "0:45,2 / 6:00,5")))
        #expect(abs(comma.length - 360.5) < 0.01)
    }

    /// What that costs: a time whose parts stand apart by a point, an apostrophe or one space is one number too. Its
    /// bar is not read, and not read wrongly either: no time has a tenth of a minute in front of its seconds.
    @Test func aTimeWrittenWithPointsOrOneSpaceIsLeftAlone() throws {
        #expect(SeekBar.reading(of: said(25, 634, "0.25 / 10.34")) == nil)
        #expect(SeekBar.reading(of: said(25, 634, "0'25 / 10'34")) == nil)
        #expect(SeekBar.reading(of: said(25, 634, "0:25 10:34")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "0.25 / 10.34")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "0:25 10:34")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "1:02 03:04 of 2:00:00")) == nil)
        // Two signs between two digits part them, and so does anything that is none of those signs.
        #expect(try #require(SeekBar.reading(of: said(25, 634, "0:25, 10:34"))).length == 634)
        #expect(try #require(SeekBar.reading(of: said(25, 634, "0:25  10:34"))).length == 634)
        #expect(try #require(SeekBar.reading(of: said(.nan, 0, "0:25/10:34"))).length == 634)
    }

    @Test func aMinuteHasSixtySeconds() {
        #expect(SeekBar.reading(of: said(75, 634, "0:75 of 10:34")) == nil)
    }

    @Test func aTextWithoutEndIsNotRead() {
        #expect(SeekBar.reading(of: said(25, 634, String(repeating: "1 ", count: 5000))) == nil)
        #expect(SeekBar.reading(of: said(25, 634, "0:25 of 10:34" + String(repeating: " ", count: 500))) == nil)
        #expect(SeekBar.reading(of: said(25, 634, "0:25 of 10:34, 1, 2, 3, 4")) == nil)
        #expect(SeekBar.reading(of: said(25, 634, "0:25 of 10:340000000000000000000000")) == nil)
    }

    @Test func itIsTakenToPlayOrNotAsItIsTold() throws {
        #expect(try #require(SeekBar.reading(of: said(25, 634, "0:25 of 10:34"), isPlaying: true)).isPlaying)
        #expect(try !#require(SeekBar.reading(of: said(25, 634, "0:25 of 10:34"))).isPlaying)
    }
}

// MARK: Which slider

@Suite struct WhichSliderIsTheSeekBar {
    @Test func theOneThatSaysTwoTimes() {
        let sliders = [said(100, 100, "100% volume", width: 40), said(25, 634, "0 Minutes 25 Seconds of 10 Minutes 34 Seconds", width: 708)]
        #expect(SeekBar.choose(among: sliders) == 1)
    }

    @Test func ofTwoTheWiderOne() {
        let sliders = [said(5, 30, "0:05 of 0:30", width: 200), said(25, 634, "0:25 of 10:34", width: 708), said(7, 60, "0:07 of 1:00", width: 300)]
        #expect(SeekBar.choose(among: sliders) == 1)
    }

    @Test func noneWhereNoneSaysATime() {
        #expect(SeekBar.choose(among: [said(100, 100, "100% volume"), said(3, 100, "3%")]) == nil)
        #expect(SeekBar.choose(among: []) == nil)
    }
}

// MARK: A slide over a video that is stepped

/// A page like the one measured on 26 December 2026. Its video goes one stride on a step. Its bar is old from the
/// start. A step that comes by itself is answered a moment later with where the video is then. Steps that follow
/// closely are not answered, so after a run the bar is left standing at a place that the video has long passed.
private struct Page {
    var video: Double
    var length = 634.0
    var stride = 5.0
    /// How fast it plays. YouTube's step is 5 s times this.
    var rate = 1.0
    /// How long after a step the bar says where the video is, for each step in turn. The last one goes for the rest.
    var lags = [0.05]
    var isPlaying = false
    /// What the bar says. It is old from the start.
    var bar = 0.0
    /// Takes no step at all.
    var isDead = false
    /// Its bar never says anything new.
    var isMute = false
    /// Its bar answers so many steps and then no more, as one did while its video was loading.
    var answers = Int.max
    /// Of steps in quick succession it takes every other one.
    var losesInRuns = false
    var steps: [(count: Int, time: Double)] = []
    private var asOf = 0.0
    private var freshAt: Double?
    private var inRun = 0
    /// Where the video was after each step that it took.
    private var history: [(time: Double, video: Double)] = []

    init(video: Double, bar: Double = 0) {
        self.video = video
        self.bar = bar
    }

    func place(at time: Double) -> Double { isPlaying ? min(length, video + rate * max(0, time - asOf)) : video }

    /// Its video is where it was made to be at this time, and plays on from then.
    mutating func begins(at time: Double) { asOf = time }

    mutating func step(_ count: Int, at time: Double) {
        let byItself = time - (steps.last?.time ?? -.infinity) >= 0.09
        steps.append((count, time))
        inRun = byItself ? 0 : inRun + 1
        guard !isDead, !(losesInRuns && inRun % 2 == 1) else { return }
        video = min(length, max(0, place(at: time) + Double(count) * stride))
        asOf = time
        history.append((time, video))
        // Only a step that came by itself is followed. In a run of them the bar keeps to what it was about to say.
        if !isMute, steps.count <= answers, byItself { freshAt = time + lags[min(steps.count, lags.count) - 1] }
    }

    mutating func says(at time: Double) -> Double {
        if let freshAt, time >= freshAt, let then = history.last(where: { $0.time <= freshAt }) {
            // It says where the video was when it said so. Steps that came after that are not in it.
            bar = min(length, then.video + (isPlaying ? rate * (freshAt - then.time) : 0)).rounded(.down)
            self.freshAt = nil
        }
        return bar
    }

    var sent: [Int] { steps.map(\.count) }
}

/// A finger on a clock of its own: millimetres at times after the slide began.
private struct Finger {
    var moves: [(at: Double, mm: Double, position: Double)] = []
    var liftedAt = 0.0

    /// So many millimetres at so many a second, in frames 8 ms apart, and off.
    static func slides(_ mm: Double, at speed: Double, from position: Double = 0.2) -> Finger {
        var finger = Finger()
        let frames = max(1, Int((abs(mm) / speed / 0.008).rounded()))
        for frame in 1...frames { finger.moves.append((Double(frame) * 0.008, mm / Double(frames), position + mm / 100 * Double(frame) / Double(frames))) }
        finger.liftedAt = Double(frames) * 0.008 + 0.02
        return finger
    }

    /// The same finger goes on after a rest, without having lifted.
    func then(_ next: Finger, after pause: Double) -> Finger {
        var both = self
        let start = liftedAt - 0.02 + pause
        both.moves += next.moves.map { ($0.at + start, $0.mm, $0.position) }
        both.liftedAt = next.liftedAt + start
        return both
    }
}

private struct Outcome {
    var page: Page
    var slide: SteppedSlide
    /// What the meter would have shown, each time it changed, and when after the slide began.
    var shown: [(time: Double, place: Double)] = []
    /// What the slide asked for, in order.
    var asked: [SteppedSlide.Step] = []
    var endedAt = 0.0
    var isOver = false
    /// How far what the meter showed last is from where the video is.
    var off: Double { abs((slide.playhead(at: endedAt)?.place(at: endedAt) ?? -1000) - page.place(at: endedAt)) }
}

/// The edge is 100 mm, so that a share of it is easy to tell. The steps of a run go out as far apart as the slide says.
/// After `goneAfter` the page shows no seek bar any more, and after `longerAfter` one of a longer video.
private func run(_ finger: Finger, over page: Page, mode: SlideMode = .relative, sensitivity: Double = 1, foundAfter: Double? = 0.02,
                 goneAfter: Double? = nil, longerAfter: Double? = nil, for longest: Double = 8) -> Outcome {
    let start = 100.0
    var page = page, time = start, next = 0, isFound = false, isLifted = false
    page.begins(at: start)
    var slide = SteppedSlide(edgeMM: 100, mode: mode, sensitivity: sensitivity, at: start)
    var outcome = Outcome(page: page, slide: slide)
    func bar() -> PlayerReading? {
        if let goneAfter, time >= start + goneAfter { return nil }
        let longer = longerAfter.map { time >= start + $0 } ?? false
        return PlayerReading(position: page.says(at: time), length: page.length + (longer ? 200 : 0), isPlaying: page.isPlaying)
    }
    while time < start + longest {
        while next < finger.moves.count, start + finger.moves[next].at <= time {
            _ = slide.moved(by: finger.moves[next].mm / 100, to: finger.moves[next].position, at: start + finger.moves[next].at)
            next += 1
        }
        if !isLifted, next == finger.moves.count, time >= start + finger.liftedAt {
            slide.lifted(at: start + finger.liftedAt)
            isLifted = true
        }
        if !isFound, let foundAfter, time >= start + foundAfter, let reading = bar() {
            slide.found(reading, at: time)
            isFound = true
        }
        let step = slide.step(at: time)
        if outcome.asked.last != step { outcome.asked.append(step) }
        switch step {
        case .over:
            (outcome.page, outcome.slide, outcome.endedAt, outcome.isOver) = (page, slide, time, true)
            return outcome
        case let .step(count):
            for _ in 0..<abs(count) {
                page.step(count.signum(), at: time)
                time += SteppedSlide.gap
            }
            slide.stepped(count, at: time)
        case .read:
            slide.said(bar(), at: time)
            time += 0.001
        case let .wait(seconds):
            time += min(seconds ?? 0.004, 0.004)
        }
        if let place = slide.playhead(at: time)?.place(at: time), outcome.shown.last.map({ abs($0.place - place) > 0.001 }) ?? true { outcome.shown.append((time - start, place)) }
    }
    (outcome.page, outcome.slide, outcome.endedAt) = (page, slide, time)
    return outcome
}

private func bar(_ position: Double, of length: Double = 634) -> PlayerReading? { PlayerReading(position: position, length: length, isPlaying: false) }

@Suite struct AVideoThatIsStepped {
    /// Half a step has to be asked for before one is made: 2.5 s, which a slow finger covers in 5 mm.
    @Test func nothingMovesUntilTheFingerHasAskedForHalfAStep() {
        let short = run(.slides(4, at: 20), over: Page(video: 100))
        #expect(short.page.sent == [])
        #expect(short.isOver)
        #expect(short.slide.playhead(at: short.endedAt) == nil)
        #expect(run(.slides(6, at: 20), over: Page(video: 100)).page.sent == [1])
        #expect(run(.slides(-6, at: 20), over: Page(video: 100)).page.sent == [-1])
    }

    /// As with a player: half a second of track for a millimetre of a slow finger.
    @Test func aSlowFingerStepsOnceForEveryTenMillimetres() {
        let forward = run(.slides(30, at: 20), over: Page(video: 100))
        #expect(forward.page.sent == [1, 1, 1])
        #expect(forward.page.video == 115)
        let back = run(.slides(-41, at: 20), over: Page(video: 100))
        #expect(back.page.sent == [-1, -1, -1, -1])
        #expect(back.page.video == 80)
    }

    @Test func theMeterShowsNothingUntilThePageHasSaidWhereTheVideoIs() throws {
        let outcome = run(.slides(30, at: 20), over: Page(video: 100))
        let first = try #require(outcome.shown.first)
        // The bar said 0 from the start, and that was never shown.
        #expect(first.place == 105)
        #expect(first.time > 0.25)
        #expect(outcome.shown.map(\.place) == [105, 110, 115])
        #expect(outcome.off == 0)
    }

    /// What the meter shows is where the video is about to be: where its page said it is, and the steps that the
    /// finger has asked for since. So it follows the finger at once, as it does over a player, and the steps catch up.
    @Test func theMeterGoesAheadOfTheSteps() throws {
        let outcome = run(.slides(60, at: 300), over: Page(video: 100))
        let there = try #require(outcome.shown.first { $0.place == 400 })
        let lastStep = try #require(outcome.page.steps.last).time - 100
        #expect(there.time < lastStep - 0.1)
        // And never back while the finger goes forward, neither between a step and its answer.
        #expect(zip(outcome.shown, outcome.shown.dropFirst()).allSatisfy { $0.place <= $1.place })
        // It is by whole steps, since that is how the video gets there.
        #expect(outcome.shown.allSatisfy { $0.place.truncatingRemainder(dividingBy: 5) == 0 })
    }

    /// A video may play at another speed than anybody here knows. Over a moment that makes no difference to how far
    /// a step went. Over a rest it does, so a step after a rest is not measured: this one would come to 13 s.
    @Test func aStepAfterARestTeachesNothingAboutTheStride() {
        var page = Page(video: 100)
        (page.isPlaying, page.rate, page.stride) = (true, 2, 10)
        let slow = Finger.slides(6, at: 20).then(.slides(10, at: 20), after: 3).then(.slides(10, at: 20), after: 3).then(.slides(10, at: 20), after: 3)
        let outcome = run(slow, over: page, for: 20)
        #expect(outcome.page.sent == [1, 1, 1, 1])
        #expect(outcome.slide.stride == nil)
        // Where the video is, its page still says after every one of them.
        #expect(outcome.off < 1.5)
    }

    /// Nor is a bar given up for it. After a rest of more than a minute this step would seem to have gone 80 s.
    @Test func aStepAfterALongRestIsNotTakenForOneThatThrewTheVideo() {
        var page = Page(video: 100)
        (page.isPlaying, page.rate, page.stride) = (true, 2, 10)
        let outcome = run(Finger.slides(6, at: 20).then(.slides(10, at: 20), after: 70), over: page, for: 80)
        #expect(outcome.page.sent == [1, 1])
        #expect(!outcome.slide.isWild)
        #expect(outcome.off < 1.5)
    }

    /// A bar that stands at the start while the video is minutes in must not keep a finger from going back.
    @Test func aBarThatIsOldDoesNotMislead() {
        let outcome = run(.slides(-30, at: 20), over: Page(video: 300, bar: 0))
        #expect(outcome.page.video == 285)
        #expect(outcome.shown.map(\.place) == [295, 290, 285])
    }

    @Test func itIsSteppedOneAtATimeUntilTwoStepsHaveBeenMeasured() {
        let outcome = run(.slides(60, at: 300), over: Page(video: 100))
        // The first says where the video is, the next two how far a step goes.
        #expect(Array(outcome.page.sent.prefix(3)) == [1, 1, 1])
        let times = outcome.page.steps.map(\.time)
        #expect(times[1] - times[0] >= SteppedSlide.pace)
        #expect(times[2] - times[1] >= SteppedSlide.pace)
        #expect(times[4] - times[3] < 0.01)
        #expect(outcome.slide.stride == 5)
    }

    /// Something else got into one measurement: the video went 10 s where a step goes 5. The count starts again with
    /// the next one, and two that agree are believed.
    @Test func oneStepThatSeemedToGoFurtherTeachesNothing() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .relative, sensitivity: 1, at: 0)
        slide.found(try #require(bar(0)), at: 0)
        _ = slide.moved(by: 0.5, to: 0.5, at: 0.01)
        var time = 0.02, last = 0.0, strides: [Double?] = []
        for answer in [105.0, 115, 120, 125] {
            // What the bar says is asked before the step, so that its answer can be told from it.
            if slide.step(at: time) == .read { slide.said(bar(last), at: time) }
            #expect(slide.step(at: time) == .step(1))
            slide.stepped(1, at: time)
            #expect(slide.step(at: time + 0.02) == .read)
            slide.said(bar(answer), at: time + 0.05)
            strides.append(slide.stride)
            (time, last) = (time + 0.15, answer)
        }
        #expect(strides == [nil, nil, nil, 5])
    }

    /// 60 mm of a fast finger is 60 % of what a fast slide along the whole edge covers: 302 s of a video of 10:34.
    @Test func aFlickGoesFarAndTheCountIsRight() {
        let outcome = run(.slides(60, at: 300), over: Page(video: 100))
        #expect(outcome.page.sent.reduce(0, +) == 60)
        #expect(outcome.page.video == 400)
        #expect(outcome.off == 0)
        #expect(outcome.isOver)
        // The bar itself was left standing far behind, and nobody believed it.
        var page = outcome.page
        #expect(page.says(at: outcome.endedAt) < 200)
        // It is all there within a second of the finger landing.
        #expect(outcome.endedAt - 100 < 1)
    }

    @Test func noMoreStepsInOneGoThanItSays() {
        let outcome = run(.slides(60, at: 300), over: Page(video: 100))
        let runs = outcome.asked.compactMap { if case let .step(count) = $0 { count } else { nil } }
        #expect(runs.max() == SteppedSlide.most)
        #expect(runs.allSatisfy { $0 > 0 })
    }

    /// The bar counts in whole seconds, so what it says of a video that plays is up to a second behind.
    @Test func itPlaysOnUnderTheFinger() {
        var page = Page(video: 100)
        page.isPlaying = true
        let outcome = run(.slides(60, at: 300), over: page)
        #expect(outcome.slide.stride == 5)
        #expect(outcome.page.sent.reduce(0, +) == 60)
        #expect(outcome.off < 1)
        #expect(outcome.page.place(at: outcome.endedAt) > 400)
        #expect(outcome.slide.playhead(at: outcome.endedAt)?.isPlaying == true)
    }

    /// YouTube's step is 5 s times how fast the video plays: 10 s at twice the speed, as measured, 6.25 s at 1.25.
    /// Nobody says how fast that is, so the meter runs a little behind such a video until the next answer.
    @Test func aVideoThatPlaysFasterTakesLongerSteps() {
        for (rate, stride) in [(2.0, 10.0), (1.25, 6.25), (1.5, 7.5), (0.5, 2.5)] {
            var page = Page(video: 100)
            (page.isPlaying, page.rate, page.stride, page.length) = (true, rate, stride, 3600)
            let outcome = run(.slides(40, at: 300), over: page)
            #expect(outcome.slide.stride == stride, "at \(rate)")
            #expect(outcome.off < 2.5, "at \(rate)")
            var still = page
            still.isPlaying = false
            #expect(run(.slides(40, at: 300), over: still).slide.stride == stride, "paused at \(rate)")
            // The bar says whole seconds, and a stride that is none leaves the video between two of them.
            #expect(run(.slides(40, at: 300), over: still).off < 1, "paused at \(rate)")
        }
    }

    /// How far a step goes is the mean over the steps that were measured, and a multiple of a quarter of YouTube's 5 s.
    @Test func aStrideIsAMultipleOfWhatPagesUse() {
        #expect(SteppedSlide.stride(from: 10, over: 2) == 5)
        #expect(SteppedSlide.stride(from: 11, over: 2) == 5)
        #expect(SteppedSlide.stride(from: 9, over: 2) == 5)
        // The bar counts in whole seconds: 12 or 13 over two steps is 6.25 each.
        #expect(SteppedSlide.stride(from: 12, over: 2) == 6.25)
        #expect(SteppedSlide.stride(from: 13, over: 2) == 6.25)
        #expect(SteppedSlide.stride(from: 15, over: 2) == 7.5)
        #expect(SteppedSlide.stride(from: 20, over: 2) == 10)
        #expect(SteppedSlide.stride(from: 40, over: 4) == 10)
        #expect(SteppedSlide.stride(from: 30, over: 1) == 30)
        #expect(SteppedSlide.stride(from: 5, over: 2) == 2.5)
        // And what is no step is none.
        #expect(SteppedSlide.stride(from: 1, over: 2) == nil)
        #expect(SteppedSlide.stride(from: 0, over: 1) == nil)
        #expect(SteppedSlide.stride(from: .nan, over: 1) == nil)
        #expect(SteppedSlide.stride(from: 5, over: 0) == nil)
    }

    /// A page whose step is 10 s gets three that go further than the finger asked, since nobody knew. It is never
    /// stepped back for that.
    @Test func aPageWithALongerStepIsNotSentBack() {
        var page = Page(video: 100)
        page.stride = 10
        let slow = run(.slides(40, at: 20), over: page)
        #expect(slow.page.sent == [1, 1, 1])
        #expect(slow.slide.stride == 10)
        #expect(slow.off == 0)
        let fast = run(.slides(60, at: 300), over: page)
        #expect(fast.page.sent.allSatisfy { $0 > 0 })
        #expect(fast.slide.stride == 10)
        // 302 s were asked for. The three steps that taught the stride went 15 s further than they were taken to.
        #expect(abs(fast.page.video - 402) <= 20)
        #expect(fast.off == 0)
    }

    /// The answer to one step came too late and arrived together with the next one's. The two steps between two
    /// answers are counted, so what they came to still says how far one goes.
    @Test func anAnswerThatComesWithTheNextOneStillTeachesTheStride() {
        var page = Page(video: 100)
        page.lags = [0.05, 0.45, 0.05]
        let outcome = run(.slides(60, at: 300), over: page)
        #expect(outcome.slide.stride == 5)
        #expect(outcome.page.sent.reduce(0, +) == 60)
        #expect(outcome.page.video == 400)
        #expect(outcome.off == 0)
        // Three steps one at a time were enough.
        #expect(outcome.page.steps[3].time - outcome.page.steps[2].time < 0.09 || outcome.page.steps[4].time - outcome.page.steps[3].time < 0.01)
    }

    @Test func itIsNotSteppedIntoItsEnd() {
        let outcome = run(.slides(90, at: 300), over: Page(video: 520))
        // 632 is the last place a slide can reach in a video of 634 s, and a step past it would end the video.
        #expect(outcome.page.video == 630)
        #expect(outcome.off == 0)
        #expect(outcome.slide.overshoot > 0)
        #expect(outcome.isOver)
    }

    /// A page stops at its start by itself, so a finger that pushes past it gets the start, and not the last place
    /// before it that the steps come to.
    @Test func aFingerThatPushesPastTheStartGetsTheStart() {
        let outcome = run(.slides(-60, at: 300), over: Page(video: 42, bar: 42))
        #expect(outcome.page.video == 0)
        #expect(outcome.off == 0)
        #expect(outcome.slide.overshoot < 0)
        #expect(outcome.page.sent.reduce(0, +) == -9)
        #expect(outcome.page.sent.allSatisfy { $0 < 0 })
    }

    /// The last step back to the start is cut short by it: 4 s where a step goes 5. Nothing wrong is learnt from it.
    @Test func aStepThatTheStartCutShortTeachesNothingWrong() {
        let outcome = run(Finger.slides(-30, at: 20).then(.slides(30, at: 20), after: 0.5), over: Page(video: 9, bar: 9))
        #expect(outcome.page.sent == [-1, -1, 1, 1, 1])
        #expect(outcome.slide.stride == 5)
        #expect(outcome.page.video == 15)
        #expect(outcome.off == 0)
    }

    @Test func aFingerThatTurnsBackTakesTheVideoBack() {
        let outcome = run(Finger.slides(30, at: 20).then(.slides(-30, at: 20), after: 0.3), over: Page(video: 100))
        #expect(outcome.page.sent == [1, 1, 1, -1, -1, -1])
        #expect(outcome.page.video == 100)
        #expect(outcome.off == 0)
    }

    /// After a run the bar stands at a place that the video passed on the way, as measured: at 21 where the video was
    /// at 61. What it says is asked before the next step that is read back, so that this is not taken for its answer.
    @Test func whatARunLeftOnTheBarIsNotTakenForAnAnswer() throws {
        // A slow finger, so that the stride is known. Then a flick after a rest, and a slow finger again.
        let flick = Finger.slides(30, at: 20).then(.slides(60, at: 300), after: 0.5)
        let before = run(flick, over: Page(video: 100))
        var page = before.page
        // The bar did stand in between when the slow finger came back: past what it said last, short of the video.
        #expect(page.says(at: before.endedAt) > 115)
        #expect(page.says(at: before.endedAt) < before.page.video - 100)
        let all = run(flick.then(.slides(12, at: 20), after: 1), over: Page(video: 100))
        #expect(all.off == 0)
        #expect(all.page.video > before.page.video)
        // And the run is not taken for one step that went as far as all of it.
        #expect(!all.slide.isWild)
        let last = try #require(all.asked.lastIndex(of: .step(1)))
        #expect(all.asked[last - 1] == .read)
    }

    /// A count is only as good as the page: one that loses steps of a run leaves the video short of what the count
    /// says. The next step that comes by itself is read back, and the meter is right again.
    @Test func aStepAfterARestIsReadBack() {
        var page = Page(video: 100)
        page.losesInRuns = true
        #expect(run(.slides(60, at: 300), over: page).off > 50)
        let both = run(Finger.slides(60, at: 300).then(.slides(12, at: 20), after: 1), over: page)
        #expect(both.off == 0)
    }

    @Test func aBarThatNeverFollowsIsGivenUp() {
        var mute = Page(video: 100)
        mute.isMute = true
        let outcome = run(.slides(60, at: 20), over: mute)
        #expect(outcome.slide.isDeaf)
        #expect(!outcome.slide.isLost)
        #expect(outcome.isOver)
        #expect(outcome.slide.playhead(at: outcome.endedAt) == nil)
        // Two steps were tried, each given its time, and no third.
        #expect(outcome.page.sent == [1, 1])
        var dead = Page(video: 100)
        dead.isDead = true
        #expect(run(.slides(60, at: 20), over: dead).slide.isDeaf)
    }

    /// A bar that has answered and then stops, as one did while its video was loading: every step that was measured
    /// arrived all the same. So once it is known how far a step goes, the steps go on and are counted, and the slide
    /// is not given up.
    @Test func aBarThatStopsAnsweringIsSteppedOnByTheCount() {
        var page = Page(video: 100)
        page.answers = 3
        let outcome = run(.slides(60, at: 20), over: page)
        #expect(outcome.slide.stride == 5)
        #expect(!outcome.slide.isLost)
        #expect(!outcome.slide.isDeaf)
        #expect(outcome.page.sent == [1, 1, 1, 1, 1, 1])
        #expect(outcome.off == 0)
        #expect(outcome.isOver)
    }

    /// Before that, nothing says where a step takes the video: a count would be a guess at how far one goes. Two
    /// steps in a row that go unanswered, and the bar is given up for the keys, though it had answered one.
    @Test func butNotBeforeItIsKnownHowFarAStepGoes() {
        var page = Page(video: 100)
        page.answers = 1
        let outcome = run(.slides(60, at: 300), over: page)
        #expect(outcome.slide.isDeaf)
        #expect(!outcome.slide.mayStandAtItsStart)
        #expect(outcome.page.sent == [1, 1, 1])
        #expect(outcome.isOver)
        // One answer that was late is none that is missing: the next one is in time, and the count starts again.
        var late = Page(video: 100)
        late.lags = [0.05, 0.45, 0.45, 0.05]
        #expect(run(.slides(60, at: 300), over: late).slide.isDeaf)
        late.lags = [0.05, 0.45, 0.05, 0.45, 0.05]
        #expect(!run(.slides(60, at: 300), over: late).slide.isDeaf)
    }

    /// A slider that the browser itself moves goes a twentieth of the film on a step: six minutes of two hours. The
    /// first step only says where the video is. The second shows how far it went, and is the last.
    @Test func aStepThatThrowsTheVideoFarIsTheLast() {
        var page = Page(video: 600)
        (page.length, page.stride) = (7200, 360)
        let outcome = run(.slides(60, at: 300), over: page)
        #expect(outcome.slide.isWild)
        #expect(outcome.isOver)
        #expect(outcome.page.sent == [1, 1])
        #expect(outcome.slide.stride == nil)
    }

    /// Steps that are seconds apart say nothing about the stride, since nobody knows how fast the video played
    /// between them. But one that took the video six minutes is known for it all the same: no speed does that.
    @Test func aStepThatThrowsTheVideoFarIsKnownUnderASlowFingerToo() {
        var page = Page(video: 600)
        (page.length, page.stride) = (7200, 360)
        let outcome = run(.slides(40, at: 8), over: page, for: 12)
        #expect(outcome.slide.isWild)
        #expect(outcome.isOver)
        #expect(outcome.page.sent == [1, 1])
        var playing = page
        playing.isPlaying = true
        #expect(run(.slides(40, at: 8), over: playing, for: 12).page.sent == [1, 1])
    }

    /// The bar said 631 of 634 as it was found. Wherever the video is by now, it is no earlier, so the first step
    /// forward would go into its end as surely as a later one.
    @Test func theFirstStepDoesNotGoIntoTheEndEither() {
        #expect(run(.slides(30, at: 20), over: Page(video: 631, bar: 631)).page.sent == [])
        // Back from there is another matter.
        #expect(run(.slides(-30, at: 20), over: Page(video: 631, bar: 631)).page.video == 616)
    }

    /// A bar whose step is too short to tell from a video that plays. It answered once, because it was old, and
    /// after that it says a second more each time. Two such steps and it is given up, before the meter is far out.
    @Test func aBarWhoseStepIsTooShortToTellIsGivenUpThoughItAnsweredOnce() {
        var page = Page(video: 300, bar: 0)
        (page.isPlaying, page.stride) = (true, 1)
        let outcome = run(.slides(60, at: 300), over: page)
        #expect(outcome.slide.isDeaf)
        #expect(outcome.page.sent == [1, 1, 1])
        // The meter had begun by then. It shows nothing more: the keys move the video from here.
        #expect(!outcome.shown.isEmpty)
        #expect(outcome.slide.playhead(at: outcome.endedAt) == nil)
    }

    /// At its start a video goes nowhere on a step back, and its bar has nothing new to say. A bar that takes no
    /// step at all looks the same from here, so the keys do the rest of the slide. But it says nothing about the
    /// bar, and whoever remembers bars that were no use is told so.
    @Test func stepsBackAtTheStartSayNothingAboutTheBar() {
        let atTheStart = run(.slides(-30, at: 20), over: Page(video: 0, bar: 0))
        #expect(atTheStart.slide.isDeaf)
        #expect(atTheStart.slide.mayStandAtItsStart)
        #expect(atTheStart.page.sent == [-1, -1])
        // One that plays a few seconds in, with a bar that still says the start, is sent there and says the start again.
        var playing = Page(video: 3, bar: 0)
        playing.isPlaying = true
        let sentThere = run(.slides(-30, at: 20), over: playing)
        #expect(sentThere.slide.isDeaf)
        #expect(sentThere.slide.mayStandAtItsStart)
        #expect(sentThere.page.place(at: sentThere.endedAt) < 2)
        // Forward from the start is another matter, and so is back from anywhere else.
        var mute = Page(video: 0, bar: 0)
        mute.isMute = true
        let forward = run(.slides(30, at: 20), over: mute)
        #expect(forward.slide.isDeaf)
        #expect(!forward.slide.mayStandAtItsStart)
        var further = Page(video: 300, bar: 120)
        further.isMute = true
        #expect(!run(.slides(-30, at: 20), over: further).slide.mayStandAtItsStart)
        // And a bar that answers is not deaf for having stood at the start.
        #expect(!run(.slides(30, at: 20), over: Page(video: 0, bar: 0)).slide.isDeaf)
    }

    /// What a flick still owes is stepped after the finger has lifted, for a while and no longer: after that nobody
    /// would know any more what moves the video. The meter is not left pointing at what was let go.
    @Test func aRunDoesNotGoOnLongAfterTheFingerHasGone() throws {
        var page = Page(video: 100)
        page.length = 7200
        // From one end of the edge to the other, with the level under the finger: 1,350 steps and more.
        let outcome = run(.slides(90, at: 600, from: 0.05), over: page, mode: .absolute, for: 30)
        #expect(outcome.isOver)
        let last = try #require(outcome.page.steps.last).time - 100
        #expect(last < 0.17 + SteppedSlide.runOn + 0.1)
        // It did go on after the finger had lifted, further than steps that wait for their answer would have.
        #expect(last > 0.17 + ScrubSlide.patience)
        #expect(outcome.page.sent.reduce(0, +) > 300)
        #expect(outcome.off == 0)
    }

    @Test func aBarThatIsGoneEndsIt() {
        let outcome = run(.slides(60, at: 20), over: Page(video: 100), goneAfter: 1.0)
        #expect(outcome.isOver)
        #expect(outcome.slide.isLost)
        #expect(!outcome.slide.isDeaf)
        // It was asked before the third step, which then never went out.
        #expect(outcome.page.sent == [1, 1])
    }

    @Test func aBarOfAnotherVideoEndsIt() {
        let outcome = run(.slides(60, at: 20), over: Page(video: 100), longerAfter: 1.0)
        #expect(outcome.isOver)
        #expect(outcome.slide.isLost)
        #expect(outcome.page.sent == [1, 1])
    }

    /// A flick can be over before the page has been looked at. It counts in full.
    @Test func aFlickThatWasOverBeforeTheBarWasFoundStillCounts() {
        let outcome = run(.slides(60, at: 300), over: Page(video: 100), foundAfter: 0.5)
        #expect(outcome.page.video == 400)
        #expect(outcome.off == 0)
    }

    @Test func butNotOneThatNobodyRemembers() {
        let late = run(.slides(60, at: 300), over: Page(video: 100), foundAfter: 0.3 + ScrubSlide.patience)
        #expect(late.page.sent == [])
        #expect(late.isOver)
        let never = run(.slides(60, at: 300), over: Page(video: 100), foundAfter: nil, for: 3)
        #expect(never.page.sent == [])
        #expect(never.isOver)
    }

    @Test func sensitivityCounts() {
        #expect(run(.slides(30, at: 20), over: Page(video: 100), sensitivity: 2).page.video == 130)
        // 7 s, where 30 mm would ask for the half step that is one or none by a hair.
        #expect(run(.slides(28, at: 20), over: Page(video: 100), sensitivity: 0.5).page.video == 105)
    }

    /// With the level under the finger, where the finger is on the edge is where the video goes.
    @Test func whereTheFingerIsIsWhereTheVideoGoes() {
        // From 20 % of the edge to 50 %: half of 634 s is 317, and the nearest the steps come to it from 100 is 315.
        let forward = run(.slides(30, at: 100, from: 0.2), over: Page(video: 100), mode: .absolute)
        #expect(forward.page.video == 315)
        #expect(forward.off == 0)
        // 10 % of 634 s is 63.4. The bar was old and said 0, so the first step went forward, and the rest all the way back.
        let back = run(.slides(-10, at: 100, from: 0.2), over: Page(video: 300, bar: 0), mode: .absolute)
        #expect(back.page.sent.first == 1)
        #expect(abs(back.page.video - 63.4) <= 2.5)
        #expect(back.off == 0)
    }

    /// With the level under the finger, a finger that rests has put the video where it points, and the video plays
    /// on from there as it does in a player. It is not held back, nor stepped back to where the finger still is.
    @Test func aFingerThatRestsWhereItPointsLetsTheVideoPlayOn() {
        var page = Page(video: 100)
        page.isPlaying = true
        var finger = Finger.slides(30, at: 100, from: 0.2)
        finger.liftedAt += 10
        let outcome = run(finger, over: page, mode: .absolute, for: 14)
        #expect(outcome.page.sent.allSatisfy { $0 > 0 })
        #expect(outcome.page.steps.allSatisfy { $0.time - 100 < 2 })
        #expect(outcome.page.place(at: outcome.endedAt) > 320)
        // At the start of the edge it goes to the start of the video once, and plays from there.
        var late = Page(video: 42, bar: 42)
        late.isPlaying = true
        var back = Finger.slides(-6, at: 100, from: 0.06)
        back.liftedAt += 6
        let atStart = run(back, over: late, mode: .absolute, for: 9)
        #expect(atStart.page.steps.allSatisfy { $0.time - 100 < 2 })
        #expect(atStart.page.sent.allSatisfy { $0 < 0 })
        #expect(atStart.page.place(at: atStart.endedAt) > 4)
        #expect(atStart.page.place(at: atStart.endedAt) < 12)
    }

    /// The bar is old and says the start, the video is minutes in, and the finger points at the start. Nothing says
    /// how far that is until a step has gone out, so one does, and then the video goes there.
    @Test func aFingerThatPointsWhereAnOldBarStandsStillGetsThere() {
        var page = Page(video: 300, bar: 0)
        page.isPlaying = true
        let outcome = run(.slides(-20, at: 100, from: 0.2), over: page, mode: .absolute)
        #expect(!outcome.page.sent.isEmpty)
        #expect(outcome.page.place(at: outcome.endedAt) < 10)
        // And further in, where the finger comes down on the very place that the old bar says and stays: nothing
        // seems to be owed. The first step goes back, since the video is no earlier than its bar said.
        var mid = Page(video: 400, bar: 317)
        mid.isPlaying = true
        let down = Finger(moves: [(0.008, 1, 0.5)], liftedAt: 3)
        let there = run(down, over: mid, mode: .absolute)
        #expect(there.page.sent.first == -1)
        #expect(abs(there.page.place(at: there.endedAt) - 317) < 8)
        // A video that is where its bar says takes that step and the one back again, and no more.
        var right = Page(video: 317, bar: 317)
        let still = run(down, over: right, mode: .absolute)
        #expect(still.page.sent == [-1, 1])
        #expect(still.page.video == 317)
        // A finger that has not moved points nowhere.
        right.isPlaying = true
        #expect(run(Finger(moves: [], liftedAt: 3), over: right, mode: .absolute).page.sent == [])
    }

    @Test func aVideoThatHasPlayedToItsEndIsLeftAlone() {
        var page = Page(video: 620)
        page.isPlaying = true
        let outcome = run(Finger.slides(-6, at: 20).then(.slides(-30, at: 20), after: 25), over: page, for: 40)
        #expect(outcome.isOver)
        #expect(outcome.page.sent == [-1])
    }

    /// The bar is asked once before a step that is read back, and after it no more often than it can have anything
    /// new to say.
    @Test func theBarIsNotAskedWithoutEnd() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .relative, sensitivity: 1, at: 0)
        slide.found(try #require(bar(0)), at: 0)
        _ = slide.moved(by: 0.06, to: 0.2, at: 0.3)
        // What it said when it was found is 0.3 s old by now.
        #expect(slide.step(at: 0.3) == .read)
        slide.said(bar(0), at: 0.3)
        #expect(slide.step(at: 0.3) == .step(1))
        slide.stepped(1, at: 0.3)
        guard case let .wait(seconds?) = slide.step(at: 0.303) else { return #expect(Bool(false)) }
        #expect(abs(seconds - (SteppedSlide.poll - 0.003)) < 0.0001)
        #expect(slide.step(at: 0.3 + SteppedSlide.poll) == .read)
    }
}

// MARK: Whether a bar may be stepped

@Suite struct WhenABarMayBeStepped {
    private let safari = SeekKeys.all[0]

    private func scene(isLocked: Bool = false, front: String? = "com.apple.Safari", allowed: Set<String> = ["com.apple.Safari"], hasAccess: Bool = true,
                       secureInput: Bool = false, modifierHeld: Bool = false, focus: Focus? = nil) -> KeyScene {
        KeyScene(isLocked: isLocked, front: front, allowed: allowed, hasAccess: hasAccess, secureInput: secureInput, modifierHeld: modifierHeld, focus: focus)
    }

    /// A step goes to the bar itself and not to whatever has the keyboard. Measured on 26 December 2026 in WebKit on
    /// a MacBook Air (13-inch, M4): with the caret in the page's search field the video went a step, and the field
    /// heard of no key and kept its caret.
    @Test func whatHasTheKeyboardDoesNotCount() {
        let field = Focus(kind: .init(role: "AXTextField"), isFocused: true, takesText: true, around: [.init(role: "AXWebArea"), .init(role: "AXWindow")], inside: [])
        #expect(scene(focus: field).refusal(of: safari) == .text)
        #expect(scene(focus: field).refusal(ofAStepIn: safari) == nil)
        #expect(scene().refusal(of: safari) == .unknown)
        #expect(scene().refusal(ofAStepIn: safari) == nil)
        // No key goes out, so neither does what a key would mean with ⌘ held, nor a field for a password.
        #expect(scene(modifierHeld: true).refusal(ofAStepIn: safari) == nil)
        #expect(scene(secureInput: true).refusal(ofAStepIn: safari) == nil)
    }

    @Test func whereTheMacIsAndWhatIsSwitchedOnDoes() {
        #expect(scene(isLocked: true).refusal(ofAStepIn: safari) == .locked)
        #expect(scene(front: "com.apple.finder").refusal(ofAStepIn: safari) == .notInFront)
        #expect(scene(front: nil).refusal(ofAStepIn: safari) == .notInFront)
        #expect(scene(allowed: []).refusal(ofAStepIn: safari) == .notSwitchedOn)
        #expect(scene(hasAccess: false).refusal(ofAStepIn: safari) == .noAccess)
        // In the order of a key.
        #expect(scene(isLocked: true, front: nil, allowed: [], hasAccess: false).refusal(ofAStepIn: safari) == .locked)
        #expect(scene(front: nil, allowed: [], hasAccess: false).refusal(of: safari) == .notInFront)
    }
}

// MARK: Bars that were no use

@Suite struct BarsThatWereNoUse {
    @Test func oneThatWasNoUseIsNotTriedAgain() {
        var memory = BarMemory()
        #expect(!memory.isUseless(634, in: 7))
        memory.gaveUp(on: 634, in: 7)
        #expect(memory.isUseless(634, in: 7))
        // A bar may say a second more or less the next time.
        #expect(memory.isUseless(635, in: 7))
        // Another video is another matter, and so is another browser.
        #expect(!memory.isUseless(700, in: 7))
        #expect(!memory.isUseless(634, in: 8))
    }

    /// A browser that carries out no step at all would cost every new video a slide. After two bars that never
    /// answered, and none that did, it is left to its keys for a while.
    @Test func aBrowserWhoseBarsNeverAnswerIsLeftToItsKeys() {
        var memory = BarMemory()
        memory.gaveUp(on: 634, in: 7, neverAnsweredAt: 100)
        #expect(!memory.isDeaf(7, at: 101))
        memory.gaveUp(on: 300, in: 7, neverAnsweredAt: 200)
        #expect(memory.isDeaf(7, at: 201))
        #expect(!memory.isDeaf(8, at: 201))
        // It gets another try later, and one more bar that does not answer puts that off again.
        #expect(!memory.isDeaf(7, at: 200 + BarMemory.retry + 1))
        memory.gaveUp(on: 120, in: 7, neverAnsweredAt: 1000)
        #expect(memory.isDeaf(7, at: 1000 + BarMemory.retry - 1))
    }

    @Test func butNotOneInWhichABarHasAnswered() {
        var memory = BarMemory()
        memory.gaveUp(on: 634, in: 7, neverAnsweredAt: 100)
        memory.gaveUp(on: 300, in: 7, neverAnsweredAt: 200)
        memory.answered(in: 7)
        #expect(!memory.isDeaf(7, at: 201))
        // Those two bars are no use still.
        #expect(memory.isUseless(634, in: 7))
        memory.gaveUp(on: 120, in: 7, neverAnsweredAt: 300)
        #expect(!memory.isDeaf(7, at: 301))
        // A bar that threw its video is no sign of a browser that takes no steps.
        var wild = BarMemory()
        wild.gaveUp(on: 634, in: 7)
        wild.gaveUp(on: 300, in: 7)
        #expect(!wild.isDeaf(7, at: 0))
    }

    @Test func itDoesNotGrowWithoutEnd() {
        var memory = BarMemory()
        for length in 1...100 { memory.gaveUp(on: Double(length) * 10, in: 7) }
        #expect(!memory.isUseless(10, in: 7))
        #expect(memory.isUseless(1000, in: 7))
    }
}
