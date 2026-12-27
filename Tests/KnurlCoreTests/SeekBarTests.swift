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

    @Test func wordsAndNumbersHaveToAgree() throws {
        // The words say 0:25 and the number says 300.
        #expect(SeekBar.reading(of: said(300, 634, "0 Minutes 25 Seconds of 10 Minutes 34 Seconds")) == nil)
        // The words say 10:34 and the numbers end at 900.
        #expect(SeekBar.reading(of: said(25, 900, "0 Minutes 25 Seconds of 10 Minutes 34 Seconds")) == nil)
        // A share that is somewhere else than the times.
        #expect(SeekBar.reading(of: said(80, 100, "0:45 of 6:00")) == nil)
        // More time gone than there is.
        #expect(SeekBar.reading(of: said(700, 634, "11:40 of 10:34")) == nil)
        // A slider that counts in seconds has to stand where its words say, to a second and a half.
        #expect(SeekBar.reading(of: said(55, 634, "0:25 of 10:34")) == nil)
        // And it has to end where they say, to the second: this one ends 26 s before its words do.
        #expect(SeekBar.reading(of: said(600, 634, "10:00 of 11:00")) == nil)
        // One that counts a share may be 0.6 hundredths off, 43 s of a film of two hours. That covers a share
        // written in whole percent and rounded to the nearest, which is half a percent off at most: 36 s. Rounded
        // down it can be a whole percent behind, and that is too far.
        #expect(try #require(SeekBar.reading(of: said(60, 100, "1:11:24 of 2:00:00"))).length == 7200)
        #expect(SeekBar.reading(of: said(60, 100, "1:11:10 of 2:00:00")) == nil)
        #expect(SeekBar.reading(of: said(59, 100, "1:11:50 of 2:00:00")) == nil)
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
        let long = try #require(SeekBar.reading(of: said(0, 0, "5 Minutes 3 Seconds of 1 Hours 2 Minutes 3 Seconds")))
        #expect(long.position == 303)
        #expect(long.length == 3723)
        // The shorter way of writing the time gone is the one that is meant: this is not 5:01 of 30:00.
        let early = try #require(SeekBar.reading(of: said(.nan, 0, "0:05 of 1:30:00")))
        #expect(early.position == 5)
        #expect(early.length == 5400)
        // What says no two times is no seek bar here either.
        #expect(SeekBar.reading(of: said(.nan, 0, "100% volume")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "25 of 634")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "11:40 of 10:34")) == nil)
        // And numbers that are there still have to agree with the words.
        #expect(SeekBar.reading(of: said(50, 100, "03:25 of 10:00")) == nil)
    }

    /// With words alone nothing says which part of a time was left out for being nought. Three numbers are no two
    /// times then, so the W3C's example is not read where its browser gives no numbers. Four are, and they are read
    /// as minutes and seconds whatever they were. This is what happens today, written down so that a change to it
    /// is seen.
    @Test func wordsAloneThatLeaveOutAPartAreNotReadOrReadWrongly() throws {
        #expect(SeekBar.reading(of: said(.nan, 0, "1 Minute 30 Seconds of 5 Minutes")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "1 Minute 31 Seconds")) == nil)
        let reading = try #require(SeekBar.reading(of: said(.nan, 0, "1 Hour 30 Seconds of 2 Hours 5 Minutes")))
        #expect(reading.position == 90)
        #expect(reading.length == 125)
    }

    /// Only a slider that counts in seconds says how its words are meant. Everywhere else each of the two times is
    /// written in minutes and seconds at least. So three numbers are never two times there: they are one time with
    /// its hours, a date, a page and a share, a mark and how many gave it.
    @Test func threeNumbersAreNoTwoTimesWhereNothingSaysHowTheyAreMeant() {
        // What Chrome's own controls say past the first hour, where a browser gives no numbers.
        #expect(SeekBar.reading(of: said(.nan, 0, "elapsed time: 1:02:03")) == nil)
        #expect(SeekBar.reading(of: said(0, 0, "14:30:00")) == nil)
        #expect(SeekBar.reading(of: said(0, 0, "12/25/24")) == nil)
        #expect(SeekBar.reading(of: said(0, 0, "Dec 26, 14:30")) == nil)
        #expect(SeekBar.reading(of: said(0, 0, "Page 23 of 320, 7%")) == nil)
        #expect(SeekBar.reading(of: said(0, 0, "3.5 out of 5 stars, 1,234 ratings")) == nil)
        #expect(SeekBar.reading(of: said(0, 0, "25 seconds of 1 hour 2 minutes 3 seconds")) == nil)
        // Nor is a whole that is one number, where that could be a count of anything.
        #expect(SeekBar.reading(of: said(.nan, 0, "0:45 of 90")) == nil)
        #expect(SeekBar.reading(of: said(50, 100, "0:45 of 90")) == nil)
        // Near its left end a slider that counts a share stands close to any time, whatever its words are.
        #expect(SeekBar.reading(of: said(2, 320, "Page 2 of 320, 1%", least: 1)) == nil)
        #expect(SeekBar.reading(of: said(1, 20, "Page 1 of 20 (0%)", least: 1)) == nil)
        #expect(SeekBar.reading(of: said(0, 5, "0 out of 5 stars, 0 ratings")) == nil)
        #expect(SeekBar.reading(of: said(3.94, 100, "25 seconds of 10 minutes 34 seconds")) == nil)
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
        #expect(SeekBar.reading(of: said(1000, 5000, "1\u{2019}000 von 5\u{2019}000")) == nil)
        #expect(SeekBar.reading(of: said(1000, 5000, "1\u{2009}000 / 5\u{2009}000")) == nil)
        #expect(SeekBar.reading(of: said(3, 5, "٣٫٠ / ٥٫٠")) == nil)
        #expect(SeekBar.reading(of: said(1000, 5000, "١٬٠٠٠ / ٥٬٠٠٠")) == nil)
        // Nor where a browser gives no numbers to hold the words to.
        #expect(SeekBar.reading(of: said(.nan, 0, "3.0 of 5.0")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "$10.00 to $50.00")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "1,000 of 5,000")) == nil)
        // A time may be written with more noughts in front than anybody needs.
        #expect(try #require(SeekBar.reading(of: said(25, 634, "0000000:25 of 0000010:34"))).length == 634)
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
        // Such a number is no part of a time wherever it stands and whatever it comes to: this is not 25 s of 10:34,
        // and with a nought behind the space not nought of 25:45 either.
        #expect(SeekBar.reading(of: said(.nan, 0, "0:25 1:10:34")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "0:25,1:10:34")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "0:25 0:45")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "0:20 0:45:10")) == nil)
        // So a time that is written to the tenth of a second is left alone as well.
        #expect(SeekBar.reading(of: said(45.2, 360.5, "0:45.2 of 6:00.5")) == nil)
        #expect(SeekBar.reading(of: said(45.2, 360.5, "0:45,2 / 6:00,5")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "0:45.2 of 6:00.5")) == nil)
        // Not even where the digits around the point would make seconds: this is not 0:45 of 6:05.
        #expect(SeekBar.reading(of: said(.nan, 0, "0:04.5 of 6:00.5")) == nil)
        // Two signs between two digits part them, and so does anything that is none of those signs.
        #expect(try #require(SeekBar.reading(of: said(25, 634, "0:25, 10:34"))).length == 634)
        #expect(try #require(SeekBar.reading(of: said(25, 634, "0:25  10:34"))).length == 634)
        #expect(try #require(SeekBar.reading(of: said(.nan, 0, "0:25/10:34"))).length == 634)
    }

    /// With no number to hold the words to, a whole of a day or more is none: no video goes on for that long. A
    /// slider that counts says for itself how long its video is.
    @Test func wordsAloneThatTellADayOrMoreAreNotRead() throws {
        #expect(SeekBar.reading(of: said(.nan, 0, "0:30 of 30:00:00")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "0:30 of 24:00:00")) == nil)
        #expect(try #require(SeekBar.reading(of: said(.nan, 0, "0:30 of 23:59:59"))).length == 86399)
        #expect(try #require(SeekBar.reading(of: said(30, 108_000, "0:30 of 30:00:00"))).length == 108_000)
    }

    /// A time has hours, minutes and seconds and no fourth part: one with frames behind its seconds, or days in
    /// front of its hours, is not read as a shorter one.
    @Test func aTimeHasNoFourthPart() {
        #expect(SeekBar.reading(of: said(.nan, 0, "0:00:01:30 of 0:00:05:00")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "1:30 of 0:00:05:00")) == nil)
        #expect(SeekBar.reading(of: said(30, 100, "0:00:01:30 of 0:00:05:00")) == nil)
    }

    /// What the reading is known to get wrong where a browser gives its sliders no numbers, written down so that
    /// nobody finds out by surprise that it has changed.
    @Test func whatWordsAloneAreKnownToGetWrong() throws {
        // A slider for hours is taken for a seek bar.
        let hours = try #require(SeekBar.reading(of: said(.nan, 0, "9:00 to 17:00")))
        #expect(hours.position == 540)
        #expect(hours.length == 1020)
        // A time gone that has hours, before a whole that has none, is parted in the wrong place.
        let parted = try #require(SeekBar.reading(of: said(.nan, 0, "0:30:15 of 45:00")))
        #expect(parted.position == 30)
        #expect(parted.length == 56700)
        // Not so where the slider counts, in seconds or a share.
        #expect(try #require(SeekBar.reading(of: said(1815, 2700, "0:30:15 of 45:00"))).position == 1815)
        #expect(try #require(SeekBar.reading(of: said(67.2, 100, "0:30:15 of 45:00"))).length == 2700)
        // Another number beside the two times is taken for a part of one of them: 5:12 of 10:34:02 here,
        let after = try #require(SeekBar.reading(of: said(.nan, 0, "5:12 of 10:34, chapter 2")))
        #expect(after.position == 312)
        #expect(after.length == 38042)
        // and 2:05 of 12:10:34 here.
        let before = try #require(SeekBar.reading(of: said(.nan, 0, "Chapter 2, 5:12 of 10:34")))
        #expect(before.position == 125)
        #expect(before.length == 43834)
        // Where the slider counts in seconds, such words do not tell what it tells, and it is not read at all.
        #expect(SeekBar.reading(of: said(312, 634, "5:12 of 10:34, chapter 2")) == nil)
    }

    /// A time gone that is written as seconds alone is read only where the slider counts in seconds.
    @Test func aTimeGoneInSecondsAloneNeedsASliderThatCountsInSeconds() throws {
        #expect(try #require(SeekBar.reading(of: said(45, 360, "45 of 6:00"))).position == 45)
        #expect(SeekBar.reading(of: said(12.5, 100, "45 of 6:00")) == nil)
        #expect(SeekBar.reading(of: said(.nan, 0, "45 of 6:00")) == nil)
    }

    @Test func aMinuteHasSixtySeconds() {
        #expect(SeekBar.reading(of: said(75, 634, "0:75 of 10:34")) == nil)
    }

    @Test func aTextWithoutEndIsNotRead() throws {
        #expect(SeekBar.reading(of: said(25, 634, String(repeating: "1 ", count: 5000))) == nil)
        #expect(SeekBar.reading(of: said(25, 634, "0:25 of 10:34" + String(repeating: " ", count: 500))) == nil)
        #expect(SeekBar.reading(of: said(25, 634, "0:25 of 10:34, 1, 2, 3, 4")) == nil)
        #expect(SeekBar.reading(of: said(25, 634, "0:25 of 10:340000000000000000000000")) == nil)
        // Nor a number without end in front, where an hour or a minute may be any size: nothing is that long.
        #expect(SeekBar.reading(of: said(0, 100, "0:00 of 99999999999999999999:00")) == nil)
        #expect(SeekBar.reading(of: said(0, 100, "0:00 of 999999:00")) == nil)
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
    /// Its bar says where the video is to the fraction of a second. Most say whole seconds.
    var saysFractions = false
    /// It begins again at its end, as a video does that is set to repeat.
    var repeats = false
    /// After every step the page is busy, from so long after it and for so long. A question that is asked in that
    /// time waits until it is over.
    var busy: (after: Double, for: Double)?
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

    func place(at time: Double) -> Double { isPlaying ? wrapped(video + rate * max(0, time - asOf)) : video }

    /// A place past the end is the end, or as far past the start where the video repeats.
    private func wrapped(_ place: Double) -> Double {
        place < length ? max(0, place) : repeats ? place.truncatingRemainder(dividingBy: length) : length
    }

    /// Until when a question that is asked now is kept waiting. nil if the page is not busy.
    func busyUntil(at time: Double) -> Double? {
        guard let busy, let last = steps.last?.time, time >= last + busy.after, time < last + busy.after + busy.for else { return nil }
        return last + busy.after + busy.for
    }

    /// Its video is where it was made to be at this time, and plays on from then.
    mutating func begins(at time: Double) { asOf = time }

    mutating func step(_ count: Int, at time: Double) {
        let byItself = time - (steps.last?.time ?? -.infinity) >= 0.09
        steps.append((count, time))
        inRun = byItself ? 0 : inRun + 1
        guard !isDead, !(losesInRuns && inRun % 2 == 1) else { return }
        video = wrapped(place(at: time) + Double(count) * stride)
        asOf = time
        history.append((time, video))
        // Only a step that came by itself is followed. In a run of them the bar keeps to what it was about to say.
        if !isMute, steps.count <= answers, byItself { freshAt = time + lags[min(steps.count, lags.count) - 1] }
    }

    mutating func says(at time: Double) -> Double {
        if let freshAt, time >= freshAt, let then = history.last(where: { $0.time <= freshAt }) {
            // It says where the video was when it said so. Steps that came after that are not in it.
            let place = wrapped(then.video + (isPlaying ? rate * (freshAt - then.time) : 0))
            bar = saysFractions ? place : place.rounded(.down)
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
    /// Two questions in a row came back empty and late, where the router ends the slide.
    var isLate = false
    /// How far what the meter showed last is from where the video is.
    var off: Double { abs((slide.playhead(at: endedAt)?.place(at: endedAt) ?? -1000) - page.place(at: endedAt)) }
}

/// The edge is 100 mm, so that a share of it is easy to tell. The steps of a run go out as far apart as the slide says.
/// After `goneAfter` the page shows no seek bar any more, and after `longerAfter` one of a longer video. From
/// `turnsTo.after` on the page in front is another one, whose video is as long and stands at `turnsTo.video`: the
/// slide is told at its next step, as the router tells it.
private func run(_ finger: Finger, over page: Page, mode: SlideMode = .relative, sensitivity: Double = 1, foundAfter: Double? = 0.02,
                 goneAfter: Double? = nil, longerAfter: Double? = nil, turnsTo: (after: Double, video: Double)? = nil, for longest: Double = 8) -> Outcome {
    let start = 100.0
    var page = page, time = start, next = 0, isFound = false, isLifted = false, late = 0, hasTurned = false
    page.begins(at: start)
    var slide = SteppedSlide(edgeMM: 100, mode: mode, sensitivity: sensitivity, at: start)
    var outcome = Outcome(page: page, slide: slide)
    func bar() -> PlayerReading? {
        if let goneAfter, time >= start + goneAfter { return nil }
        let longer = longerAfter.map { time >= start + $0 } ?? false
        return PlayerReading(position: page.says(at: time), length: page.length + (longer ? 200 : 0), isPlaying: page.isPlaying)
    }
    /// What the finger has done by now.
    func feed() {
        while next < finger.moves.count, start + finger.moves[next].at <= time {
            _ = slide.moved(by: finger.moves[next].mm / 100, to: finger.moves[next].position, at: start + finger.moves[next].at)
            next += 1
        }
    }
    while time < start + longest {
        feed()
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
            if let turnsTo, !hasTurned, time >= start + turnsTo.after {
                hasTurned = true
                (page.video, page.bar) = (turnsTo.video, turnsTo.video.rounded(.down))
                page.begins(at: time)
                // The slide is asked again what to do, if that is another bar and it knows now where it stands.
                if let shown = bar(), slide.turned(to: shown, at: time) { continue }
            }
            for _ in 0..<abs(count) {
                page.step(count.signum(), at: time)
                time += SteppedSlide.gap
            }
            // The finger moves on while the steps go out, and the slide hears of that before it hears of them.
            feed()
            slide.stepped(count, at: time)
        case .read:
            // A question that waits longer than it is given comes back empty, and the slide is told for how long it
            // heard nothing. The second such in a row ends the slide. All of that is the router's doing.
            let waits = (page.busyUntil(at: time) ?? time) - time
            guard waits < 0.25 else {
                time += 0.25
                slide.keptWaiting(for: 0.25)
                late += 1
                if late == 2 {
                    (outcome.page, outcome.slide, outcome.endedAt, outcome.isLate) = (page, slide, time, true)
                    return outcome
                }
                continue
            }
            time += waits
            late = 0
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
    /// answers are counted, so none is lost. But what the bar says after two may be the late answer to the first
    /// alone, so the two are no measure of how far one goes: the steps after them are.
    @Test func anAnswerThatComesWithTheNextOneCostsNoStepAndIsNoMeasure() {
        var page = Page(video: 100)
        page.lags = [0.05, 0.45, 0.05]
        let outcome = run(.slides(60, at: 300), over: page)
        #expect(outcome.slide.stride == 5)
        #expect(outcome.page.sent.reduce(0, +) == 60)
        #expect(outcome.page.video == 400)
        #expect(outcome.off == 0)
        // Five steps went out one at a time: the two after the late answer were each measured by itself. Then a run.
        let times = outcome.page.steps.map(\.time)
        #expect(zip(times.prefix(5), times.dropFirst().prefix(4)).allSatisfy { $1 - $0 >= 0.09 })
        #expect(times[6] - times[5] < 0.01)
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

    /// Two steps that go unanswered are two in a row only with no answer between them. Here every other step is
    /// answered too late, and the finger rests between steps, so that no answer says how far a step goes either.
    @Test func anAnswerBetweenTwoThatAreMissingStartsTheCountAgain() {
        var page = Page(video: 100)
        page.lags = [0.05, 0.45, 0.05, 0.45, 0.05]
        var finger = Finger.slides(6, at: 20)
        for _ in 1...4 { finger = finger.then(.slides(10, at: 20), after: 3) }
        let outcome = run(finger, over: page, for: 20)
        #expect(outcome.slide.stride == nil)
        #expect(!outcome.slide.isDeaf)
        #expect(outcome.page.sent == [1, 1, 1, 1, 1])
    }

    /// Between two answers a video that plays is taken to have played on at its normal speed, for want of a better
    /// guess, and that much is no part of the step. Under a slow finger the answers are half a second apart, and at
    /// twice the speed what is left over is still nearer to 10 s a step than to the next stride.
    @Test func whatAVideoPlaysBetweenTwoAnswersIsNoPartOfTheStep() {
        var page = Page(video: 100)
        (page.isPlaying, page.rate, page.stride, page.length, page.saysFractions) = (true, 2, 10, 3600, true)
        let outcome = run(.slides(60, at: 22), over: page)
        #expect(outcome.slide.stride == 10)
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
        // Three seconds, as the pages say.
        #expect(last < 0.17 + 3 + 0.1)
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

    /// The video has played on under a finger that rested. When the finger moves again, what is owed is counted from
    /// where the video is by then, and not from where the last step left it.
    @Test func aFingerThatMovesOnAfterARestCountsFromWhereTheVideoHasPlayedTo() throws {
        var page = Page(video: 100)
        page.isPlaying = true
        // To the middle of the edge, a rest of ten seconds, and two millimetres more: 12.7 s of the video, of which
        // it has played ten by itself.
        var finger = Finger.slides(30, at: 100, from: 0.2)
        let rested = finger.liftedAt - 0.02 + 10
        finger.moves.append((rested, 2, 0.52))
        finger.liftedAt = rested + 0.02
        let outcome = run(finger, over: page, mode: .absolute, for: 14)
        let later = outcome.page.steps.filter { $0.time - 100 > 5 }.map(\.count)
        #expect(later.reduce(0, +) <= 1)
        // Where the last step left the video is where the finger points, to half a step.
        let last = try #require(outcome.page.steps.last).time
        #expect(last - 100 > 5)
        #expect(abs(outcome.page.place(at: outcome.endedAt) - (outcome.endedAt - last) - 0.52 * 634) <= 2.6)
        // After twenty seconds the video is well past where the finger points when it moves by a millimetre. The
        // first step after the rest goes back, and none goes forward.
        var behind = Finger.slides(30, at: 100, from: 0.2)
        let muchLater = behind.liftedAt - 0.02 + 20
        behind.moves.append((muchLater, 1, 0.51))
        behind.liftedAt = muchLater + 0.02
        let pulled = run(behind, over: page, mode: .absolute, for: 24)
        let after = pulled.page.steps.filter { $0.time - 100 > 5 }.map(\.count)
        #expect(!after.isEmpty)
        #expect(after.allSatisfy { $0 < 0 })
        let lastBack = try #require(pulled.page.steps.last).time
        #expect(abs(pulled.page.place(at: pulled.endedAt) - (pulled.endedAt - lastBack) - 0.51 * 634) <= 2.6)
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

    /// A step is booked as 5 s until two have been measured. Where the finger points is a place and no count, so
    /// what is owed is worked out again from every answer, and a page whose step goes twice as far is not left a
    /// step off: 307, 317, and not 327 after that.
    @Test func whereTheFingerPointsIsReachedThoughAStepGoesFurtherThanItWasTakenTo() {
        var page = Page(video: 317, bar: 317)
        (page.rate, page.stride) = (2, 10)
        let outcome = run(Finger(moves: [(0.008, 1, 0.5)], liftedAt: 3), over: page, mode: .absolute)
        #expect(outcome.page.sent == [-1, 1])
        #expect(outcome.page.video == 317)
        #expect(outcome.off == 0)
    }

    /// The finger has pushed the video back to its start, and turns round while the last steps there go out. What it
    /// asks for then is not lost with what was owed before.
    @Test func aFingerThatTurnsRoundWhileTheVideoGoesBackToItsStartIsHeard() throws {
        var back = Finger.slides(-12, at: 300, from: 0.12)
        back.liftedAt = 6
        let alone = run(back, over: Page(video: 60, bar: 60), mode: .absolute)
        #expect(alone.page.video == 0)
        // The first step of the run that took it there, and the finger at the middle of the edge 12 ms after it.
        let steps = alone.page.steps
        let run = try #require(steps.indices.dropLast().first { steps[$0 + 1].time - steps[$0].time < 0.01 })
        #expect(steps.count - run >= 4)
        var turning = back
        turning.moves.append((steps[run].time - 100 + 0.012, 50, 0.5))
        let outcome = KnurlCoreTests.run(turning, over: Page(video: 60, bar: 60), mode: .absolute)
        #expect(abs(outcome.page.video - 317) <= 2.5)
        #expect(outcome.off == 0)
    }

    /// The books run at the speed that most videos play at. Under a finger that rests over one that plays faster
    /// they fall behind. So where the finger points to a place, the first step after a rest is read back, and the
    /// rest is counted from where the video is then.
    @Test func afterARestTheFirstStepTowardsAPlaceIsReadBack() throws {
        var page = Page(video: 100, bar: 100)
        (page.length, page.rate, page.stride, page.isPlaying) = (3600, 2, 10, true)
        // To 5 % of the edge, which is three minutes in, a rest of ten seconds, and on to 10 %: six minutes.
        var finger = Finger.slides(2, at: 100, from: 0.03)
        let rested = finger.liftedAt - 0.02 + 10
        finger.moves.append((rested, 5, 0.1))
        finger.liftedAt = rested + 2
        let outcome = run(finger, over: page, mode: .absolute, for: 16)
        let last = try #require(outcome.page.steps.last).time
        #expect(last - 100 > 10)
        // Where the last step left the video is where the finger points, to half a step.
        #expect(abs(outcome.page.place(at: last) - 360) <= 5)
    }

    /// A video that is set to repeat begins again at its end. Where it could have played that far since its bar last
    /// said where it is, a place far from there is no step that threw it.
    @Test func aVideoThatBeganAgainAtItsEndWasNotThrown() {
        var page = Page(video: 600)
        (page.rate, page.stride, page.isPlaying, page.repeats) = (2, 10, true, true)
        let outcome = run(Finger.slides(-6, at: 20).then(.slides(-12, at: 20), after: 30), over: page, for: 40)
        #expect(outcome.page.sent == [-1, -1])
        #expect(!outcome.slide.isWild)
        #expect(outcome.isOver)
        #expect(outcome.off < 1.5)
        // Or a step took it over its end: until two have been measured, one that goes 10 s is taken to go 5.
        var paused = Page(video: 606)
        (paused.rate, paused.stride, paused.repeats) = (2, 10, true)
        let over = run(.slides(30, at: 20), over: paused)
        #expect(over.page.sent == [1, 1, 1])
        #expect(over.page.video == 2)
        #expect(!over.slide.isWild)
        #expect(over.off == 0)
    }

    /// A page that is busy for a moment keeps a question waiting, and for as long as it says nothing at all its bar
    /// cannot answer a step either. That time is not counted against the answer: after two such steps the bar would
    /// be taken for one that never follows.
    @Test func timeThatAQuestionTookIsNotTheBarsToAnswerIn() {
        var page = Page(video: 100)
        (page.lags, page.busy) = ([0.1], (after: 0.055, for: 0.345))
        let outcome = run(.slides(30, at: 20), over: page)
        #expect(!outcome.slide.isDeaf)
        #expect(!outcome.isLate)
        #expect(outcome.page.sent == [1, 1, 1])
        #expect(outcome.page.video == 115)
        #expect(outcome.off == 0)
    }

    /// The router goes on with the bar of a video as long on the page in front, where its app says that the page of
    /// the bar it had is behind. That video stands somewhere else, and where the other one stood is no measure for
    /// its first step.
    @Test func aBarThatIsTakenUpOnAnotherPageIsNotMeasuredAgainstTheOneBefore() {
        let outcome = run(.slides(60, at: 20), over: Page(video: 100), turnsTo: (after: 1.2, video: 480))
        #expect(!outcome.slide.isWild)
        #expect(outcome.page.sent == [1, 1, 1, 1, 1, 1])
        #expect(outcome.page.video > 480)
        #expect(outcome.off == 0)
    }

    /// Where the finger points to a place, the first step on a bar that is taken up goes towards that place from
    /// where that bar stands, and not from where the one before stood: back from 480 to 317, though it was forward
    /// from 100.
    @Test func theFirstStepOnABarThatIsTakenUpGoesTowardsWhereTheFingerPoints() {
        let outcome = run(Finger(moves: [(0.008, 1, 0.5)], liftedAt: 3), over: Page(video: 100), mode: .absolute, turnsTo: (after: 0.25, video: 480))
        let sinceTheTurn = outcome.page.steps.filter { $0.time >= 100.25 }
        #expect(sinceTheTurn.first.map { $0.count < 0 } == true)
        #expect(sinceTheTurn.allSatisfy { $0.count < 0 })
        #expect(abs(outcome.page.video - 317) <= 2.5)
    }

    /// A flick back that is over before the bar has answered a step owes more than there is of the video. The first
    /// answer says how far it is to the start, and no step is sent to a video that is there already.
    @Test func whatIsOwedPastTheStartIsLetGoAtTheFirstAnswer() {
        let outcome = run(.slides(-12, at: 1000), over: Page(video: 20, bar: 20))
        #expect(outcome.page.sent == [-1, -1, -1, -1])
        #expect(outcome.page.video == 0)
        #expect(!outcome.slide.isDeaf)
    }

    /// Where the finger counts from where it was, steps that are due together after a rest go out together. Only a
    /// step that comes by itself is read back.
    @Test func afterARestStepsThatAreDueTogetherGoOutAsARun() {
        // Five steps, so that it is known how far one goes. Then 30 mm at once: 15 s at the speed of a slow finger.
        var finger = Finger.slides(50, at: 25)
        let later = finger.liftedAt - 0.02 + 1.5
        finger.moves.append((later, 30, 0.9))
        finger.liftedAt = later + 0.02
        let outcome = run(finger, over: Page(video: 100))
        #expect(outcome.slide.stride == 5)
        #expect(outcome.page.sent.count == 8)
        #expect(outcome.asked.contains(.step(3)))
    }

    /// A browser may come to call the same page something else, and then its bar is looked for again and found. One
    /// that stands where the bar before last said is that bar, by all that anyone can tell, and nothing is forgotten
    /// for it. One that stands elsewhere is another bar, and nothing is shown of it until it has answered a step.
    @Test func aBarThatStandsWhereTheOneBeforeSaidIsTheSameBar() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .relative, sensitivity: 1, at: 0)
        slide.found(try #require(bar(100)), at: 0)
        _ = slide.moved(by: 0.06, to: 0.3, at: 0.3)
        slide.said(bar(100), at: 0.3)
        #expect(slide.step(at: 0.3) == .step(1))
        slide.stepped(1, at: 0.3)
        slide.said(bar(105), at: 0.35)
        #expect(slide.playhead(at: 0.35)?.place(at: 0.35) == 105)
        #expect(!slide.turned(to: try #require(bar(106)), at: 0.4))
        #expect(slide.playhead(at: 0.4)?.place(at: 0.4) == 105)
        // Two seconds from where that one said is another place already.
        var near = slide
        #expect(near.turned(to: try #require(bar(107)), at: 0.4))
        #expect(slide.turned(to: try #require(bar(480)), at: 0.4))
        #expect(slide.playhead(at: 0.4) == nil)
    }

    /// A step is being read back as another bar is taken up. Where that bar stands is no answer to the step, which
    /// went to the one before. And what that one left unanswered is not held against this one.
    @Test func aBarThatIsTakenUpDoesNotAnswerForTheOneBefore() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .relative, sensitivity: 1, at: 0)
        slide.found(try #require(bar(100)), at: 0)
        _ = slide.moved(by: 0.6, to: 0.8, at: 0.3)
        slide.said(bar(100), at: 0.3)
        #expect(slide.step(at: 0.3) == .step(1))
        slide.stepped(1, at: 0.3)
        // The first bar never says where that step took its video, and is asked for another.
        slide.said(bar(100), at: 0.61)
        #expect(slide.step(at: 0.61) == .step(1))
        slide.stepped(1, at: 0.61)
        #expect(slide.turned(to: try #require(bar(480)), at: 0.65))
        slide.said(bar(480), at: 0.66)
        #expect(slide.playhead(at: 0.66) == nil)
        // The first step to this one goes unanswered too. That is its first, and no second in a row.
        slide.said(bar(480), at: 0.72)
        #expect(slide.step(at: 0.72) == .step(1))
        slide.stepped(1, at: 0.72)
        slide.said(bar(480), at: 1.03)
        #expect(slide.step(at: 1.03) == .step(1))
        #expect(!slide.isDeaf)
    }

    /// The bar that is taken up stands two seconds before the end of its video. No step forward is sent to it,
    /// though the bar before stood minutes from its end.
    @Test func noStepGoesIntoTheEndOfABarThatIsTakenUp() {
        let outcome = run(.slides(60, at: 20), over: Page(video: 100), turnsTo: (after: 1.2, video: 631))
        #expect(outcome.page.steps.filter { $0.time >= 101.2 }.isEmpty)
        #expect(outcome.page.video == 631)
    }

    /// The bar counts in whole seconds, so one step is measured up to a second wrong, and two in a row that go the
    /// same way put that right between them. Two that go opposite ways do not: there and back from 2277 a step of
    /// 6.25 s reads 7 both times. So a step is only measured together with others that went the same way.
    @Test func aFingerThatTurnsRoundTeachesNoWrongStride() {
        func says(_ video: Double) -> PlayerReading? { PlayerReading(position: video.rounded(.down), length: 7200, isPlaying: false) }
        for from in [2277.0, 2277.5, 2276.25] {
            for turns in [[-1, -1, 1, 1, 1], [-1, 1, 1, 1], [1, -1, 1, 1], [-1, 1, -1, 1], [1, -1, -1, -1], [1, 1, -1, 1], [1, 1, 1]] {
                var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
                guard let found = says(from) else { continue }
                slide.found(found, at: 0)
                var video = from, time = 0.01
                for turn in turns where slide.stride == nil {
                    _ = slide.moved(by: 0.01 * Double(turn), to: turn > 0 ? 0.9 : 0.01, at: time)
                    if slide.step(at: time) == .read { slide.said(says(video), at: time) }
                    guard case let .step(count) = slide.step(at: time) else { Issue.record("no step from \(from) in \(turns)"); break }
                    video += Double(count) * 6.25
                    time += 0.005
                    slide.stepped(count, at: time)
                    time += 0.05
                    slide.said(says(video), at: time)
                    time += 0.06
                }
                #expect(slide.stride == nil || slide.stride == 6.25, "from \(from), steps \(turns)")
                if turns == [1, 1, 1] || turns == [-1, -1, 1, 1, 1] { #expect(slide.stride == 6.25, "from \(from), steps \(turns)") }
            }
        }
        // A whole slide like that: back a little, forward a little, then far. It ends where the finger points.
        var page = Page(video: 2277.25, bar: 2277)
        (page.stride, page.rate, page.lags, page.length) = (6.25, 1.25, [0.05], 7200)
        let outcome = run(Finger(moves: [(0.012, -1, 0.3), (0.14, 1, 0.34), (0.2, 1, 0.8)], liftedAt: 7), over: page, mode: .absolute)
        #expect(outcome.slide.stride == 6.25)
        #expect(abs(outcome.page.video - 5760) <= 6.25)
    }

    /// The start of a video cuts a step back short, and its end one forward. Such a step says nothing about how far
    /// one goes, however near it comes to the others.
    @Test func aStepThatAnEndCutShortTeachesNoStride() {
        // From 17.75 the steps back read 6, 6 and 5, and the last of them was 5.25 s that the start cut short.
        for (from, turnsAt, place) in [(17.75, 0.6, 0.5), (12.0, 0.14, 0.5), (12.0, 0.14, 0.9)] {
            var page = Page(video: from, bar: from.rounded(.down))
            (page.stride, page.rate, page.lags, page.length) = (6.25, 1.25, [0.05], 7200)
            let outcome = run(Finger(moves: [(0.012, -30, 0), (turnsAt, 40, place)], liftedAt: 7.5), over: page, mode: .absolute)
            #expect(outcome.slide.stride == 6.25, "from \(from)")
            #expect(abs(outcome.page.video - place * 7200) <= 6.25, "from \(from) to \(place * 7200)")
        }
        // At the end likewise. A step goes 8.75 s: from 609.25 to 618, to 626.75, and into the end at 634, which
        // is 8 s by the bar like the step before it.
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        guard let found = bar(609) else { return }
        slide.found(found, at: 0)
        _ = slide.moved(by: 0.01, to: 0.999, at: 0.01)
        var time = 0.01
        for says in [618.0, 626, 634] {
            if slide.step(at: time) == .read { slide.said(bar(says - 9), at: time) }
            #expect(slide.step(at: time) == .step(1))
            time += 0.005
            slide.stepped(1, at: time)
            time += 0.05
            slide.said(bar(says), at: time)
            time += 0.06
        }
        #expect(slide.stride == nil)
    }

    /// Steps in a row put right between them what whole seconds take from each. Steps with others between them that
    /// were not measured do not: here the first and the fifth step of 6.25 s both read 7.
    @Test func stepsThatWereNotMeasuredInARowTeachNoStride() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        let length = 7200.0
        var video = 94.5, time = 0.01
        func says() -> PlayerReading? { PlayerReading(position: video.rounded(.down), length: length, isPlaying: false) }
        slide.found(try #require(says()), at: 0)
        _ = slide.moved(by: 0.01, to: 0.9, at: 0.01)
        var went: [Double] = []
        // The second step comes right after the first, the next three each after a rest, the last two right away.
        for rest in [0.0, 0.06, 1, 1, 1, 0.06, 0.06] {
            time += rest
            if slide.step(at: time) == .read { slide.said(says(), at: time) }
            #expect(slide.step(at: time) == .step(1))
            let before = video.rounded(.down)
            video += 6.25
            time += 0.005; slide.stepped(1, at: time)
            time += 0.05; slide.said(says(), at: time)
            went.append(video.rounded(.down) - before)
            #expect(slide.stride == nil || slide.stride == 6.25, "after steps that the bar said went \(went)")
        }
        #expect(went == [6, 7, 6, 6, 6, 7, 6])
        #expect(slide.stride == 6.25)
    }

    /// A video that plays is taken to play at the speed of 1 while a step is measured. It may play at twice that, or
    /// hardly at all, and over the time between two answers that is up to as many seconds again. So how far a step
    /// goes is settled only once one multiple of the grain fits what was measured and no other does.
    @Test func aVideoThatPlaysFasterThanItIsTakenToTeachesNoWrongStride() throws {
        for rest in [0.15, 0.3, 0.45] {
            for hundredth in stride(from: 0.0, to: 1, by: 0.05) {
                for back in [false, true] {
                    var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
                    // Twice the speed: it plays 2 s a second, and a step goes 10 s.
                    var steps = 0.0, time = 0.01
                    func video() -> Double { 3000 + hundredth + 2 * time + steps * 10 }
                    func says() -> PlayerReading? { PlayerReading(position: video().rounded(.down), length: 7200, isPlaying: true) }
                    slide.found(try #require(says()), at: 0)
                    _ = slide.moved(by: 0.01, to: back ? 0.01 : 0.99, at: 0.01)
                    var learnt: [Double?] = []
                    for _ in 0..<9 {
                        if slide.step(at: time) == .read { slide.said(says(), at: time) }
                        guard case let .step(count) = slide.step(at: time), abs(count) == 1 || slide.stride == 10 else {
                            Issue.record("no single step at \(time), from \(hundredth), every \(rest) s, back \(back): \(slide.step(at: time)), stride \(String(describing: slide.stride))")
                            break
                        }
                        steps += Double(count)
                        time += 0.005; slide.stepped(count, at: time)
                        time += 0.1; slide.said(says(), at: time)
                        learnt.append(slide.stride)
                        time += rest - 0.105
                    }
                    #expect(learnt.allSatisfy { $0 == nil || $0 == 10 }, "from \(hundredth), every \(rest) s, back \(back): \(learnt)")
                    if rest <= 0.3 { #expect(slide.stride == 10, "from \(hundredth), every \(rest) s, back \(back): \(learnt)") }
                }
            }
        }
    }

    /// Another video's bar is counted by its own steps. How far the steps of the bar before went says nothing about
    /// it: a video that plays at twice the speed goes twice as far on each.
    @Test func aBarThatIsTakenUpIsCountedByItsOwnSteps() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        let length = 7200.0
        slide.found(try #require(bar(100, of: length)), at: 0)
        _ = slide.moved(by: 0.01, to: 0.5, at: 0.01)
        var time = 0.01, video = 100.0, stride = 5.0
        func answer() { slide.said(bar(video, of: length), at: time) }
        for _ in 0..<3 {
            if slide.step(at: time) == .read { answer() }
            guard case let .step(count) = slide.step(at: time) else { Issue.record("no step"); return }
            video += Double(count) * stride
            time += 0.005; slide.stepped(count, at: time)
            time += 0.05; answer(); time += 0.06
        }
        #expect(slide.stride == 5)
        (video, stride) = (1000, 10)
        #expect(slide.turned(to: try #require(bar(1000, of: length)), at: time))
        #expect(slide.stride == nil)
        var sent = 0, ended = false
        while sent < 5000, !ended {
            switch slide.step(at: time) {
            case .read: time += 0.001; answer()
            case let .step(count):
                video = min(length, max(0, video + Double(count) * stride))
                sent += abs(count)
                time += 0.005 * Double(abs(count)); slide.stepped(count, at: time)
                if abs(count) == 1 { time += 0.05; answer() }
            case let .wait(seconds?): time += seconds
            case .wait(nil), .over: ended = true
            }
        }
        #expect(slide.stride == 10)
        #expect(abs(video - 3600) <= 10)
    }

    /// A bar that is taken up and says nothing new is no use like any other that does not answer: after two steps
    /// the keys do it. It is not stepped back and forth for as long as the finger rests.
    @Test func aBarThatIsTakenUpAndDoesNotAnswerIsLeftToTheKeys() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(302)), at: 0)
        _ = slide.moved(by: 0.01, to: 0.5, at: 0.01)
        var time = 0.01, video = 302.0
        for _ in 0..<3 {
            if slide.step(at: time) == .read { slide.said(bar(video), at: time) }
            guard case let .step(count) = slide.step(at: time) else { Issue.record("no step"); return }
            video += Double(count) * 5
            time += 0.005; slide.stepped(count, at: time)
            time += 0.05; slide.said(bar(video), at: time); time += 0.06
        }
        #expect(slide.stride == 5)
        _ = slide.moved(by: 0.02, to: 0.53, at: time)
        #expect(slide.turned(to: try #require(bar(340)), at: time))
        var steps: [Int] = [], ended = false
        let from = time
        while time < from + 60, !ended {
            switch slide.step(at: time) {
            case .read: time += 0.001; slide.said(bar(340), at: time)
            case let .step(count): steps.append(count); time += 0.005; slide.stepped(count, at: time)
            case let .wait(seconds?): time += seconds
            case .wait(nil), .over: ended = true
            }
        }
        #expect(steps.count <= 2, "\(steps.count) steps: \(steps.prefix(8))")
        #expect(slide.isDeaf)
    }

    /// After a run the bar stands at a place that the video passed on the way. Found again there, it is the same
    /// bar: it stands between where it last said and where the steps have taken the video since. Where the finger
    /// points is still counted from where the video is, and not from where that bar stands.
    @Test func aBarThatARunHasLeftOnTheWayIsTheSameBar() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(100)), at: 0)
        _ = slide.moved(by: 0.5, to: 0.995, at: 0.01)
        var time = 0.01, video = 100.0, says = 100.0
        while true {
            let step = slide.step(at: time)
            if case .read = step { time += 0.001; slide.said(bar(says), at: time); continue }
            if case let .wait(seconds?) = step { time += seconds; continue }
            guard case let .step(count) = step else { break }
            video += Double(count) * 5
            time += 0.005 * Double(abs(count)); slide.stepped(count, at: time)
            if abs(count) == 1 { says = video; time += 0.05; slide.said(bar(says), at: time) } else { says = min(says + 5, video) }
        }
        #expect(video == 630)
        #expect(says < 300)
        // The finger goes back to 617 s.
        time += 0.1
        _ = slide.moved(by: -0.022, to: 0.973, at: time)
        let before = slide.step(at: time)
        #expect(before == .step(-3))
        var beyond = slide, behind = slide
        #expect(!slide.turned(to: try #require(bar(says)), at: time))
        #expect(slide.step(at: time) == before)
        // Past where the steps have taken the video, and before where the bar last said, it is another bar.
        #expect(beyond.turned(to: try #require(bar(633.5)), at: time))
        #expect(behind.turned(to: try #require(bar(20)), at: time))
    }

    /// Where the finger points to a place and a step goes further than it was taken to, each step lands as far past
    /// that place as the one before was short of it. Under a finger that rests the video is taken back once and
    /// then left where it is: nearer than that its steps do not get it.
    @Test func aFingerThatRestsDoesNotSendTheVideoToAndFro() {
        for (after, busyFor, lag) in [(0.15, 0.48, 0.2), (0.12, 0.49, 0.2), (0.055, 0.345, 0.1)] {
            for playing in [false, true] {
                var page = Page(video: 312, bar: 312)
                (page.stride, page.rate, page.isPlaying, page.lags, page.busy) = (10, 2, playing, [lag], (after: after, for: busyFor))
                let outcome = run(Finger(moves: [(0.008, 1, 0.5)], liftedAt: 60), over: page, mode: .absolute, for: 60)
                #expect(outcome.page.sent.count <= 2, "busy from \(after) for \(busyFor), playing \(playing): \(outcome.page.sent.count) steps, \(outcome.page.sent.prefix(8))")
                #expect(!outcome.slide.isWild)
            }
        }
    }

    /// A run that was asked for before the finger moved on goes out after it has. The video goes where the finger
    /// points now all the same, whichever way that is from where the run has left it.
    @Test func aFingerThatMovesOnWhileARunGoesOutIsStillFollowed() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        let length = 7200.0
        slide.found(try #require(bar(700, of: length)), at: 0)
        _ = slide.moved(by: 0.01, to: 0.5, at: 0.01)
        var time = 0.01, video = 700.0
        for _ in 0..<3 {
            if slide.step(at: time) == .read { slide.said(bar(video, of: length), at: time) }
            guard case let .step(count) = slide.step(at: time) else { Issue.record("no step"); return }
            video += Double(count) * 5
            time += 0.005; slide.stepped(count, at: time)
            time += 0.05; slide.said(bar(video, of: length), at: time); time += 0.06
        }
        #expect(slide.stride == 5)
        // A run forward is asked for. While it goes out the finger goes to a place far before the video.
        #expect(slide.step(at: time) == .step(10))
        _ = slide.moved(by: -0.02, to: 0.05, at: time + 0.01)
        time += 0.05; slide.stepped(10, at: time)
        // So a run back is asked for. While that one goes out the finger goes to a place far ahead again.
        #expect(slide.step(at: time) == .step(-10))
        _ = slide.moved(by: 0.02, to: 0.9, at: time + 0.01)
        time += 0.05; slide.stepped(-10, at: time)
        #expect(slide.step(at: time) == .step(10))
        // Whole slides like that, a page that answers at its own pace: they end where the finger points.
        for (from, stride, lags, moves) in [
            (714.0, 7.5, [0.17, 0.10, 0.21, 0.09, 0.02, 0.14, 0.21], [(0.010, 0.485), (1.186, 0.170), (1.272, 0.294)]),
            (6117.0, 10.0, [0.45, 0.09, 0.14, 0.11, 0.07, 0.18, 0.20], [(0.010, 0.805), (0.925, 0.992), (0.985, 0.154)]),
            (252.0, 10.0, [0.08, 0.05, 0.08, 0.13, 0.07, 0.13, 0.13], [(0.010, 0.263), (0.528, 0.949), (0.555, 0.038)]),
        ] {
            var page = Page(video: from, bar: from)
            (page.length, page.stride, page.rate, page.lags) = (from == 252 ? 634 : 7200, stride, stride / 5, lags)
            let outcome = run(Finger(moves: moves.map { ($0.0, 1, $0.1) }, liftedAt: 25), over: page, mode: .absolute, for: 24)
            let aim = (moves.last?.1 ?? 0) * page.length
            #expect(abs(outcome.page.video - aim) <= stride / 2 + 1.01, "from \(from): the finger points at \(aim), the video is at \(outcome.page.video)")
        }
    }

    /// Until it is known how far a step goes, one may take the video past where the finger points. It is taken back
    /// if it was nearer before, and left where it is if not. Nearer than that its steps do not get it.
    @Test func aFingerThatRestsLeavesTheVideoAtTheNearerPlace() throws {
        // A step goes 10 s here, and is taken to go 5. The finger points at 317 s.
        for (from, steps, ends) in [(310.0, [1, -1, 1], 320.0), (314.0, [1, -1], 314.0), (312.0, [1, -1], 312.0)] {
            var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
            slide.found(try #require(bar(from)), at: 0)
            _ = slide.moved(by: 0.01, to: 0.5, at: 0.01)
            var time = 0.01, video = from, sent: [Int] = []
            // The page is slow to answer, so no step is measured.
            while time < 30 {
                switch slide.step(at: time) {
                case .read: time += 0.001; slide.said(bar(video), at: time)
                case let .step(count):
                    sent.append(count)
                    video += Double(count) * 10
                    time += 0.005; slide.stepped(count, at: time)
                    time += 0.25; slide.said(bar(video), at: time); time += 0.5
                case let .wait(seconds?): time += seconds
                case .wait(nil), .over: time = 30
                }
            }
            #expect(sent == steps, "from \(from)")
            #expect(video == ends, "from \(from)")
            #expect(slide.playhead(at: 30)?.place(at: 30) == ends, "from \(from)")
        }
    }

    /// Two steps may take the video past where the finger points before the bar says so: the answer to the first of
    /// them came late. Back is then not where the video was before, and one step back is the nearest that the steps
    /// get it.
    @Test func twoStepsThatTookTheVideoPastThePlaceAreTakenBackByWhatIsOwed() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(77)), at: 0)
        // The finger points at 56.5 s, and a step goes 10 s.
        _ = slide.moved(by: 0.01, to: 56.5 / 634, at: 0.01)
        slide.said(bar(77), at: 0.02)
        #expect(slide.step(at: 0.02) == .step(-1))
        slide.stepped(-1, at: 0.025)
        slide.said(bar(67), at: 0.2)
        #expect(slide.step(at: 0.2) == .step(-1))
        slide.stepped(-1, at: 0.205)
        // The bar says nothing new for longer than it gets, so another step goes out.
        slide.said(bar(67), at: 0.5)
        #expect(slide.step(at: 0.51) == .step(-1))
        slide.stepped(-1, at: 0.515)
        // Now it says where the two have taken the video: to 47 s, which is 9.5 s short.
        slide.said(bar(47), at: 0.65)
        #expect(slide.stride == nil)
        #expect(slide.step(at: 0.7) == .step(1))
        slide.stepped(1, at: 0.705)
        slide.said(bar(57), at: 0.8)
        // Half a second past, and that is where it stays.
        #expect(slide.step(at: 1) == .wait(nil))
        #expect(slide.playhead(at: 1)?.place(at: 1) == 57)
    }

    /// The finger points at a place and rests. A step that leaves the video further from that place than it was is
    /// taken back, whatever went before it: two steps between two answers may have taken the video past the place
    /// already, and that says nothing about which of the places that one step reaches is the nearest.
    @Test func aStepThatLeftTheVideoFurtherFromThePlaceIsTakenBack() throws {
        // Where the video is found, where the finger points, what the bar says after each step (nil: nothing new in
        // the time that it gets), the steps that go out, and where the video is left.
        let cases: [(from: Double, aim: Double, says: [Double?], sent: [Int], left: Double)] = [
            // Steps of 10 s. Two took it past the place and on to 353, two more back past it to 333: 343 is nearer.
            (313, 344.4, [323, 333, nil, 353, nil, 333, 343], [1, 1, 1, 1, -1, -1, 1], 343),
            // Two took it past the place to 25. One forward leaves it at 35, which is further off, so back it goes.
            (65, 27.7, [nil, 45, nil, 25, 35, 25], [-1, -1, -1, -1, 1, -1], 25),
        ]
        for (from, aim, says, sent, left) in cases {
            let outcome = try rests(at: aim, from: from, over: says)
            #expect(outcome.sent == sent, "from \(from) to \(aim)")
            #expect(outcome.slide.playhead(at: outcome.time)?.place(at: outcome.time) == left, "from \(from) to \(aim)")
        }
    }

    /// Steps that do not get the video nearer are not sent for ever. At the third time that they have taken it past
    /// the place the finger points at, it is left where it is, whatever the bar says of how near that is.
    @Test func theThirdTimePastThePlaceIsTheLast() throws {
        // A page whose steps each go further than the one before: 7 s on, 9 s back, 11 s on, and so forth.
        let outcome = try rests(at: 100, from: 92, over: [97, 104, 95, 106, 93, 108, 91, 110])
        #expect(outcome.sent == [1, 1, -1, 1])
        #expect(outcome.slide.playhead(at: outcome.time)?.place(at: outcome.time) == 106)
    }

    /// A finger that points at `aim` in a video of 634 s and rests there, over a bar that stands at `from` and
    /// says after each step what `says` holds for it: nil where it says nothing new in the time that it gets. The
    /// steps that go out, each of them read back, until none is due or `says` has run out.
    private func rests(at aim: Double, from: Double, over says: [Double?]) throws -> (sent: [Int], slide: SteppedSlide, time: Double) {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(from)), at: 0)
        _ = slide.moved(by: 0.01, to: aim / 634, at: 0.01)
        var time = 0.01
        let sent = steps(of: &slide, from: from, at: &time, over: says)
        return (sent, slide, time)
    }

    /// The steps that go out from `time` on over a bar that stands at `from` now, whatever it said before, and
    /// says after each step what `says` holds for it: nil where it says nothing new in the time that it gets. Each
    /// of them is read back. It ends when no step is due or `says` has run out.
    private func steps(of slide: inout SteppedSlide, from: Double, at time: inout Double, over says: [Double?]) -> [Int] {
        var shows = from, sent: [Int] = []
        for answer in says {
            var next = slide.step(at: time)
            if case let .wait(seconds?) = next { time += seconds; next = slide.step(at: time) }
            if next == .read { slide.said(bar(shows), at: time); next = slide.step(at: time) }
            guard case let .step(count) = next else { break }
            #expect(abs(count) == 1, "a step that is not read back at \(time): \(next)")
            sent.append(count)
            time += 0.005; slide.stepped(count, at: time)
            if let answer {
                shows = answer
                time += 0.05; slide.said(bar(shows), at: time)
            } else {
                time += SteppedSlide.follow + 0.01; slide.said(bar(shows), at: time)
            }
            time += 0.06
        }
        return sent
    }

    /// The finger moves on and points somewhere else. The video is not left where it was any more, and how often
    /// it went past the place before does not count against this one.
    @Test func aFingerThatMovesOnStartsAfresh() throws {
        // A page whose steps each go further than the one before, so that none gets the video nearer: at the third
        // time past the place the video is left where it is, at 106 s.
        var (sent, slide, time) = try rests(at: 100, from: 92, over: [97, 104, 95, 106, 93])
        #expect(sent == [1, 1, -1, 1])
        // A second later the finger points at 120 s. Steps go out again, and three times past that place as before.
        time += 1
        _ = slide.moved(by: 0.05, to: 120 / 634, at: time)
        sent = steps(of: &slide, from: 106, at: &time, over: [117, 124, 115, 126, 113])
        #expect(sent == [1, 1, -1, 1])
        #expect(slide.playhead(at: time)?.place(at: time) == 126)
    }

    /// Another bar is taken up under a finger that rests. That the bar before was left where it was, and how often
    /// its steps had taken it past the place the finger points at, says nothing of this one: it is stepped to the
    /// place, and it has its own three times past.
    @Test func aBarThatIsTakenUpIsNotLeftWhereTheOneBeforeWas() throws {
        // A step past the place and one back to where the video was nearer: there it is left.
        var (sent, slide, time) = try rests(at: 100, from: 97, over: [104, 97, 104])
        #expect(sent == [1, -1])
        // Another video as long, at 110 s. Its page's steps each go further than the one before.
        #expect(slide.turned(to: try #require(bar(110)), at: time))
        sent = steps(of: &slide, from: 110, at: &time, over: [103, 94, 107, 92, 109])
        #expect(sent == [-1, -1, 1, -1])
        #expect(slide.playhead(at: time)?.place(at: time) == 92)
    }

    /// A video that is set to repeat begins again while a step back is on its way. It stands before the place the
    /// finger points at now, and no step took it past that place: it is stepped on to it and not left at its start.
    @Test func aVideoThatBeganAgainIsSteppedOnToWhereTheFingerPoints() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(620)), at: 0)
        // The finger points at the end, and two steps take the video as near to it as steps may: 630 s of 634.
        _ = slide.moved(by: 0.01, to: 1, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(playing(625), at: 0.065)
        #expect(slide.step(at: 0.125) == .read)
        slide.said(playing(625), at: 0.125)
        #expect(slide.step(at: 0.125) == .step(1))
        slide.stepped(1, at: 0.13)
        slide.said(playing(630), at: 0.18)
        #expect(slide.step(at: 0.24) == .wait(nil))
        // In the video's last second the finger moves back and points at 240 s. A step back goes out, and before
        // the bar answers it the video has played to its end and begun again.
        _ = slide.moved(by: -0.6, to: 240 / 634, at: 4)
        #expect(slide.step(at: 4) == .read)
        slide.said(playing(633), at: 4)
        #expect(slide.step(at: 4) == .step(-1))
        slide.stepped(-1, at: 4.005)
        slide.said(playing(0), at: 4.25)
        #expect(!slide.isWild)
        // It is at its start now, 240 s before the place.
        #expect(slide.step(at: 4.31) == .read)
        slide.said(playing(0), at: 4.31)
        #expect(slide.step(at: 4.31) == .step(1))
    }

    /// What the bar says while a step is still unanswered may be that step's answer, come late. It is not taken
    /// for something else's doing, and the step after it was not answered by itself: neither is a measure of how
    /// far a step goes.
    @Test func anAnswerThatComesLateBeforeTheNextStepTeachesNoStride() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(100)), at: 0)
        _ = slide.moved(by: 0.01, to: 0.9, at: 0.01)
        var time = 0.01
        // The first answer is no measure and the second one is. The third step is not answered in time.
        #expect(steps(of: &slide, from: 100, at: &time, over: [105, 110, nil]) == [1, 1, 1])
        // Its answer is there when the bar is asked before the next step, and that one is answered in time.
        #expect(steps(of: &slide, from: 115, at: &time, over: [120, 125]) == [1, 1])
        #expect(slide.stride == nil)
        #expect(steps(of: &slide, from: 125, at: &time, over: [130]) == [1])
        #expect(slide.stride == 5)
    }

    /// A bar that answers only every other step says what two of them came to. That is no measure of one step,
    /// however often it says so.
    @Test func stepsThatAreAnsweredTwoAtATimeTeachNoStride() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(100)), at: 0)
        _ = slide.moved(by: 0.01, to: 0.9, at: 0.01)
        var time = 0.01
        #expect(steps(of: &slide, from: 100, at: &time, over: [105, nil, 115, nil, 125]) == [1, 1, 1, 1, 1])
        #expect(slide.stride == nil)
        #expect(!slide.isDeaf)
        // Two that are each answered by themselves say it.
        #expect(steps(of: &slide, from: 125, at: &time, over: [130, 135]) == [1, 1])
        #expect(slide.stride == 5)
    }

    /// Something else moved the video between two steps that the bar answered. How far a step goes is measured
    /// afresh from there: the steps that were measured before it are no row with those after it.
    @Test func aRowOfMeasuredStepsEndsWhereSomethingElseMovedTheVideo() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(100)), at: 0)
        _ = slide.moved(by: 0.01, to: 0.9, at: 0.01)
        var time = 0.01
        // The first answer is no measure. The second one is.
        #expect(steps(of: &slide, from: 100, at: &time, over: [105, 110]) == [1, 1])
        // A click at 400 s, and the next step is answered a tenth of a second after the one before it.
        #expect(steps(of: &slide, from: 400, at: &time, over: [405]) == [1])
        #expect(slide.stride == nil)
        #expect(steps(of: &slide, from: 405, at: &time, over: [410]) == [1])
        #expect(slide.stride == 5)
    }

    /// When something else moved the video, nobody knows: only that the bar said so before the next step. Nor how
    /// far the video has played since. So the first step after it is no measure of how far a step goes.
    @Test func theFirstStepAfterSomethingElseMovedTheVideoTeachesNoStride() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(100)), at: 0)
        // The finger points at 107 s, and one step gets the video as near to that as steps do.
        _ = slide.moved(by: 0.01, to: 107 / 634, at: 0.01)
        var time = 0.01
        #expect(steps(of: &slide, from: 100, at: &time, over: [105, 110]) == [1])
        // Somebody clicks at 400 s. Two seconds later the finger moves on and points further along.
        time += 2
        _ = slide.moved(by: 0.5, to: 0.9, at: time)
        #expect(steps(of: &slide, from: 400, at: &time, over: [405, 410]) == [1, 1])
        #expect(slide.stride == nil)
        #expect(steps(of: &slide, from: 410, at: &time, over: [415]) == [1])
        #expect(slide.stride == 5)
    }

    /// Something else moved the video while the finger rested. Where the finger points to a place, the steps go
    /// to that place from where the video is now, and the meter points there.
    @Test func afterSomethingElseMovedTheVideoItIsSteppedToThePlaceFromWhereItIs() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(100)), at: 0)
        _ = slide.moved(by: 0.01, to: 107 / 634, at: 0.01)
        var time = 0.01
        #expect(steps(of: &slide, from: 100, at: &time, over: [105, 110]) == [1])
        // Somebody clicks at 400 s. Two seconds later the finger moves on and points at 320 s.
        time += 2
        _ = slide.moved(by: 0.3, to: 320 / 634, at: time)
        #expect(slide.step(at: time) == .read)
        slide.said(bar(400), at: time)
        #expect(slide.step(at: time) == .step(-1))
        #expect(slide.playhead(at: time)?.place(at: time) == 320)
    }

    /// Somebody clicks near the end of the video while the finger rests. The room before the end is counted from
    /// where the video is now: no step goes into the end.
    @Test func noStepGoesIntoTheEndWhereSomethingElseTookTheVideo() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .relative, sensitivity: 1, at: 0)
        slide.found(try #require(bar(100)), at: 0)
        _ = slide.moved(by: 0.06, to: 0.3, at: 0.3)
        slide.said(bar(100), at: 0.3)
        #expect(slide.step(at: 0.3) == .step(1))
        slide.stepped(1, at: 0.305)
        slide.said(bar(105), at: 0.35)
        // A click at 630 s of 634. The finger goes on 10 mm two seconds later.
        _ = slide.moved(by: 0.10, to: 0.4, at: 2.8)
        #expect(slide.step(at: 2.8) == .read)
        slide.said(bar(630), at: 2.8)
        #expect(slide.step(at: 2.8) == .wait(nil))
        #expect(slide.playhead(at: 2.8)?.place(at: 2.8) == 630)
    }

    /// A bar may be behind its video: it says where the video was a moment ago. Only what no video gets to by
    /// playing is taken for something else's doing. Short of that the video is where it has played to.
    @Test func aBarThatIsBehindItsVideoIsNotTakenAtItsWord() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(100)), at: 0)
        // The finger points at 107 s, and one step gets the video as near to that as steps do.
        _ = slide.moved(by: 0.01, to: 107 / 634, at: 0.25)
        #expect(slide.step(at: 0.25) == .read)
        slide.said(playing(100), at: 0.25)
        #expect(slide.step(at: 0.25) == .step(1))
        slide.stepped(1, at: 0.3125)
        slide.said(playing(105), at: 0.375)
        #expect(slide.step(at: 0.5) == .wait(nil))
        // Seven seconds on, the finger points at 130 s. The bar was last brought up to date two seconds ago: it
        // says 110 s where the video has played to 112 s.
        _ = slide.moved(by: 0.05, to: 130 / 634, at: 7.375)
        #expect(slide.step(at: 7.375) == .read)
        slide.said(playing(110), at: 7.375)
        // Four steps are due from 112 s, and that is where the meter points.
        #expect(slide.playhead(at: 7.375)?.place(at: 7.375) == 132)
    }

    /// Under a finger that rests, a video that plays has moved on since its bar last answered a step. Whether the
    /// next step left it further from the place the finger points at is told from where the video was just
    /// before that step, and not from where it was when the bar last answered one, nor from where it would have
    /// played to at the usual speed.
    @Test func whetherAStepLeftTheVideoFurtherIsToldFromWhereItWasJustBefore() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(100)), at: 0)
        // The finger points at 112 s. This page's steps go 10 s, which nobody knows yet: one gets the video to 110 s.
        _ = slide.moved(by: 0.01, to: 112 / 634, at: 0.25)
        #expect(slide.step(at: 0.25) == .read)
        slide.said(playing(100), at: 0.25)
        #expect(slide.step(at: 0.25) == .step(1))
        slide.stepped(1, at: 0.3125)
        slide.said(playing(110), at: 0.375)
        #expect(slide.step(at: 0.5) == .wait(nil))
        // Five seconds on it has played to 120 s, at twice the speed, and its bar says so. The finger moves on to
        // point at 123 s: 3 s further on.
        _ = slide.moved(by: 0.01, to: 123 / 634, at: 5.375)
        #expect(slide.step(at: 5.375) == .read)
        slide.said(playing(120), at: 5.375)
        #expect(slide.step(at: 5.375) == .step(1))
        slide.stepped(1, at: 5.4375)
        // The step takes it to 130 s, which is 7 s past the place. So back it goes, to 3 s short of it.
        slide.said(playing(130), at: 5.5)
        #expect(slide.step(at: 5.5625) == .read)
        slide.said(playing(130), at: 5.5625)
        #expect(slide.step(at: 5.5625) == .step(-1))
        slide.stepped(-1, at: 5.625)
        slide.said(playing(120), at: 5.6875)
        #expect(slide.step(at: 5.75) == .wait(nil))
        #expect(slide.playhead(at: 5.6875)?.place(at: 5.6875) == 120)
    }

    /// A bar may say nothing new while its video plays, as the one on YouTube's page does. It is behind its video
    /// then, and where the video was just before a step is one step from where it is after it.
    @Test func aBarThatSaysNothingNewIsTakenToHavePlayedOn() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(100)), at: 0)
        // As before: steps of 10 s on this page, and the first one gets the video to 110 s.
        _ = slide.moved(by: 0.01, to: 112 / 634, at: 0.25)
        #expect(slide.step(at: 0.25) == .read)
        slide.said(playing(100), at: 0.25)
        #expect(slide.step(at: 0.25) == .step(1))
        slide.stepped(1, at: 0.3125)
        slide.said(playing(110), at: 0.375)
        #expect(slide.step(at: 0.5) == .wait(nil))
        // Five seconds on it has played to 115 s, and its bar still says 110 s. The finger moves on to point at 118 s.
        _ = slide.moved(by: 0.01, to: 118 / 634, at: 5.375)
        #expect(slide.step(at: 5.375) == .read)
        slide.said(playing(110), at: 5.375)
        #expect(slide.step(at: 5.375) == .step(1))
        slide.stepped(1, at: 5.4375)
        // The step takes it to 125 s, 7 s past the place, from 3 s short of it. So back it goes.
        slide.said(playing(125), at: 5.5)
        #expect(slide.step(at: 5.5625) == .read)
        slide.said(playing(125), at: 5.5625)
        #expect(slide.step(at: 5.5625) == .step(-1))
        slide.stepped(-1, at: 5.625)
        slide.said(playing(115), at: 5.6875)
        #expect(slide.step(at: 5.75) == .wait(nil))
        #expect(slide.playhead(at: 5.6875)?.place(at: 5.6875) == 115)
    }

    /// A minute under a finger that rested, and the video has played on. The finger then points at a place well
    /// before it. A step back that leaves the video still after that place has not taken it past the place,
    /// whatever its bar said a minute ago, and the steps go on. So they do where the bar has said nothing new in
    /// all that time.
    @Test func aStepThatLeavesTheVideoShortOfThePlaceHasNotTakenItPast() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        for says in [165.0, 105.0] {
            var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
            slide.found(try #require(playing(100)), at: 0)
            _ = slide.moved(by: 0.01, to: 107 / 634, at: 0.25)
            #expect(slide.step(at: 0.25) == .read)
            slide.said(playing(100), at: 0.25)
            #expect(slide.step(at: 0.25) == .step(1))
            slide.stepped(1, at: 0.3125)
            slide.said(playing(105), at: 0.375)
            #expect(slide.step(at: 0.5) == .wait(nil))
            // A minute on it has played to 165 s. The finger moves a little and points at 113 s.
            _ = slide.moved(by: 0.01, to: 113 / 634, at: 60.375)
            #expect(slide.step(at: 60.375) == .read)
            slide.said(playing(says), at: 60.375)
            #expect(slide.step(at: 60.375) == .step(-1))
            slide.stepped(-1, at: 60.4375)
            // The step takes it to 160 s. That is 47 s short of the place still, and the next step goes out.
            slide.said(playing(160), at: 60.5)
            #expect(slide.step(at: 60.5625) == .read, "the bar said \(says)")
            slide.said(playing(160), at: 60.5625)
            #expect(slide.step(at: 60.5625) == .step(-1), "the bar said \(says)")
        }
    }

    /// Something else moved the video while the finger rested, and not so far that anybody here could tell it from
    /// playing. So the first step goes the wrong way. It leaves the video further from the place than it was, and
    /// from there the video is stepped to the place.
    @Test func aStepThatWentTheWrongWayIsPutRight() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(100)), at: 0)
        _ = slide.moved(by: 0.01, to: 107 / 634, at: 0.25)
        #expect(slide.step(at: 0.25) == .read)
        slide.said(playing(100), at: 0.25)
        #expect(slide.step(at: 0.25) == .step(1))
        slide.stepped(1, at: 0.3125)
        slide.said(playing(105), at: 0.375)
        #expect(slide.step(at: 0.5) == .wait(nil))
        // A minute on, a click on the page has put the video at 50 s. By the books it has played to 165 s, and
        // the finger points at 104 s: the first step goes back.
        _ = slide.moved(by: 0.01, to: 104 / 634, at: 60.375)
        #expect(slide.step(at: 60.375) == .read)
        slide.said(playing(50), at: 60.375)
        #expect(slide.step(at: 60.375) == .step(-1))
        slide.stepped(-1, at: 60.4375)
        // To 45 s, which is 59 s before the place. From there it goes forward.
        slide.said(playing(45), at: 60.5)
        #expect(slide.step(at: 60.5625) == .read)
        slide.said(playing(45), at: 60.5625)
        #expect(slide.step(at: 60.5625) == .step(1))
    }

    /// A video may stand still though its page says that it plays: it is loading. Its bar says nothing new then,
    /// as a bar does that is behind its video, and nobody can tell the two apart until a step has gone out. Where
    /// the video was before that step is then one step from where it is after it.
    @Test func aVideoThatStandsStillThoughItIsSaidToPlayIsLeftAtTheNearerPlace() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(100)), at: 0)
        _ = slide.moved(by: 0.01, to: 107 / 634, at: 0.25)
        #expect(slide.step(at: 0.25) == .read)
        slide.said(playing(100), at: 0.25)
        #expect(slide.step(at: 0.25) == .step(1))
        slide.stepped(1, at: 0.3125)
        slide.said(playing(105), at: 0.375)
        #expect(slide.step(at: 0.5) == .wait(nil))
        // Four seconds on the video still stands at 105 s, and the finger points at 104 s. By the books the video
        // has played to 109 s, so a step back goes out.
        _ = slide.moved(by: 0.01, to: 104 / 634, at: 4.375)
        #expect(slide.step(at: 4.375) == .read)
        slide.said(playing(105), at: 4.375)
        #expect(slide.step(at: 4.375) == .step(-1))
        slide.stepped(-1, at: 4.4375)
        // It takes the video to 100 s: 4 s before the place, from 1 s after it. So forward it goes again.
        slide.said(playing(100), at: 4.5)
        #expect(slide.step(at: 4.5625) == .read)
        slide.said(playing(100), at: 4.5625)
        #expect(slide.step(at: 4.5625) == .step(1))
        slide.stepped(1, at: 4.625)
        slide.said(playing(105), at: 4.6875)
        // And there it is left.
        #expect(slide.step(at: 4.75) == .wait(nil))
        #expect(slide.playhead(at: 4.6875)?.place(at: 4.6875) == 105)
    }

    /// A step back from the last seconds of a video is a step back like any other where the video stands near
    /// its end after it: it has not begun again, which would leave it at its start. So the step counts as a time
    /// past the place that the finger points at.
    @Test func aStepBackFromTheLastSecondsOfAVideoIsCounted() throws {
        // Steps of 10 s, taken to go 5. From 623 s of 634 the finger points at 626 s: one step takes the video to
        // 633 s and one back to 623 s, where it was nearer. There it is left.
        let outcome = try rests(at: 626, from: 623, over: [633, 623, 633, 623, 633, 623, 633, 623])
        #expect(outcome.sent == [1, -1])
        #expect(outcome.slide.playhead(at: outcome.time)?.place(at: outcome.time) == 623)
    }

    /// A page may make its bar anew at every step. Found again while the step is still being read back, the bar
    /// stands where that step took the video, and how far that is nobody knows yet: up to four times as far as a
    /// step is taken to go, which is a step of a video that plays at four times the speed. It is the same bar, and
    /// what it says answers the step.
    @Test func aBarThatIsFoundAgainWhereAStepTookItIsTheSameBar() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(300)), at: 0)
        // The finger points at 304 s. A step goes 10 s on this page, and is taken to go 5.
        _ = slide.moved(by: 0.01, to: 304 / 634, at: 0.01)
        slide.said(bar(300), at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        var further = slide, behind = slide
        #expect(!slide.turned(to: try #require(bar(310)), at: 0.03))
        slide.said(bar(310), at: 0.04)
        #expect(slide.playhead(at: 0.04)?.place(at: 0.04) == 305)
        // And the step back, which that one owes: 6 s past the place.
        #expect(slide.step(at: 0.115) == .read)
        slide.said(bar(310), at: 0.115)
        #expect(slide.step(at: 0.115) == .step(-1))
        slide.stepped(-1, at: 0.12)
        #expect(!slide.turned(to: try #require(bar(300)), at: 0.13))
        slide.said(bar(300), at: 0.14)
        // That is 4 s before the place, which is nearer, and there the video is left.
        #expect(slide.step(at: 0.25) == .wait(nil))
        #expect(slide.playhead(at: 0.25)?.place(at: 0.25) == 300)
        // Further than a step goes at four times the speed it is another bar, and so it is on the other side of
        // where the bar stood, where that step did not go.
        #expect(further.turned(to: try #require(bar(322)), at: 0.03))
        #expect(behind.turned(to: try #require(bar(298)), at: 0.03))
    }

    /// A page may take the video back after every step: a player that lets nobody skip ahead. Under a finger that
    /// points at a place and rests, such a page is not stepped for ever. What else moves the video is followed
    /// three times, and after that the video is left where it is until the finger moves.
    @Test func aPageThatTakesTheVideoBackAfterEveryStepIsNotSteppedForEver() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(100)), at: 0)
        _ = slide.moved(by: 0.01, to: 200 / 634, at: 0.01)
        var time = 0.01
        func steps() -> Int {
            var sent = 0
            let from = time
            while time < from + 30 {
                switch slide.step(at: time) {
                case .read: time += 0.001; slide.said(bar(100), at: time)
                case let .step(count):
                    sent += abs(count)
                    time += 0.005; slide.stepped(count, at: time)
                    // The step is answered, and by the next question the video is back where it was.
                    time += 0.03; slide.said(bar(100 + Double(count) * 5), at: time)
                case let .wait(seconds?): time += seconds
                case .wait(nil), .over: return sent
                }
            }
            return .max
        }
        #expect(steps() == 4)
        // The finger moves on, and the page gets as many again.
        _ = slide.moved(by: 0.01, to: 210 / 634, at: time)
        #expect(steps() == 4)
    }

    /// A bar that is gone takes no more steps, and neither does one that threw the video. What the finger still
    /// asked for goes with it: the meter is left where the steps got to, and not at a place that nothing takes the
    /// video to any more.
    @Test func whatIsOwedToABarThatIsGoneIsLetGo() throws {
        for mode in [SlideMode.relative, .absolute] {
            var slide = SteppedSlide(edgeMM: 100, mode: mode, sensitivity: 1, at: 0)
            slide.found(try #require(bar(100)), at: 0)
            _ = slide.moved(by: 0.6, to: 0.9, at: 0.01)
            slide.said(bar(100), at: 0.01)
            #expect(slide.step(at: 0.01) == .step(1))
            slide.stepped(1, at: 0.015)
            slide.said(bar(105), at: 0.065)
            // The meter is ahead of the video by what the finger has asked for.
            #expect((slide.playhead(at: 0.065)?.place(at: 0.065) ?? 0) >= 115, "\(mode)")
            var gone = slide, other = slide, wild = slide
            gone.said(nil, at: 0.125)
            #expect(gone.isLost)
            #expect(gone.playhead(at: 0.125)?.place(at: 0.125) == 105, "\(mode)")
            other.said(bar(105, of: 900), at: 0.125)
            #expect(other.isLost)
            #expect(other.playhead(at: 0.125)?.place(at: 0.125) == 105, "\(mode)")
            wild.said(bar(105), at: 0.125)
            #expect(wild.step(at: 0.125) == .step(1), "\(mode)")
            wild.stepped(1, at: 0.13)
            wild.said(bar(400), at: 0.18)
            #expect(wild.isWild)
            #expect(wild.playhead(at: 0.18)?.place(at: 0.18) == 400, "\(mode)")
        }
    }

    /// A step back that ends at the start of a video is a step back like any other where the video was nowhere
    /// near its end before: it cannot have begun again. So the step counts as a time past the place that the
    /// finger points at.
    @Test func aStepBackToTheStartOfAVideoIsCounted() throws {
        // Steps of 10 s, taken to go 5. From 6 s the finger points at 3 s: one step back takes the video to its
        // start, one forward to 10 s, and one back to its start again, where it is nearer than it was at 10 s.
        // There it is left.
        let outcome = try rests(at: 3, from: 6, over: [0, 10, 0, 10, 0, 10, 0, 10])
        #expect(outcome.sent == [-1, 1, -1])
        #expect(outcome.slide.playhead(at: outcome.time)?.place(at: outcome.time) == 0)
    }

    /// A video that does not play stands where its bar says, however long ago the bar said it. So after a rest
    /// its bar is taken at its word for where the video was before a step, and a step that leaves the video
    /// nearer the place than that is the last one.
    @Test func theBarOfAVideoThatDoesNotPlayIsTakenAtItsWordAfterARest() throws {
        // Steps of 10 s, taken to go 5. The first one takes the video to 90 s, 2 s before the place.
        var (sent, slide, time) = try rests(at: 92, from: 100, over: [90, nil])
        #expect(sent == [-1])
        // Two seconds on the finger points at 96 s. One step takes the video to 100 s: 4 s past the place, from
        // 6 s before it. There it is left.
        time += 2
        _ = slide.moved(by: 0.01, to: 96 / 634, at: time)
        sent = steps(of: &slide, from: 90, at: &time, over: [100, 90, 100, 90])
        #expect(sent == [1])
        #expect(slide.playhead(at: time)?.place(at: time) == 100)
    }

    /// A bar that follows its video says something new by itself over a rest. It may have stood since, as a bar
    /// does that its page puts away, so it is not taken at its word for that: the video was one step before where
    /// it is now, as far as a step is taken to go. Where a step goes further than that, it costs two steps, and
    /// the video is left at the nearer place all the same.
    @Test func aBarThatHasSaidSomethingNewByItselfMayHaveStoodSince() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(100)), at: 0)
        // Steps of 10 s, taken to go 5. The first one takes the video to 110 s, 2 s before the place.
        _ = slide.moved(by: 0.01, to: 112 / 634, at: 0.25)
        #expect(slide.step(at: 0.25) == .read)
        slide.said(playing(100), at: 0.25)
        #expect(slide.step(at: 0.25) == .step(1))
        slide.stepped(1, at: 0.3125)
        slide.said(playing(110), at: 0.375)
        #expect(slide.step(at: 0.5) == .wait(nil))
        // Two seconds on the video has played to 112 s, and its bar says so. The finger points at 118 s.
        _ = slide.moved(by: 0.01, to: 118 / 634, at: 2.375)
        #expect(slide.step(at: 2.375) == .read)
        slide.said(playing(112), at: 2.375)
        #expect(slide.step(at: 2.375) == .step(1))
        slide.stepped(1, at: 2.4375)
        // The step takes it to 122 s: 4 s past the place, from 6 s before it. A step is taken to go 5 s, so the
        // video is taken to have been 1 s before the place, and back it goes.
        slide.said(playing(122), at: 2.5)
        #expect(slide.step(at: 2.5625) == .read)
        slide.said(playing(122), at: 2.5625)
        #expect(slide.step(at: 2.5625) == .step(-1))
        slide.stepped(-1, at: 2.625)
        // To 112 s: 6 s before the place, from 122 s, which the bar said a moment ago. So forward it goes again.
        slide.said(playing(112), at: 2.6875)
        #expect(slide.step(at: 2.75) == .read)
        slide.said(playing(112), at: 2.75)
        #expect(slide.step(at: 2.75) == .step(1))
        slide.stepped(1, at: 2.8125)
        // The third time past the place, and there the video is left: at the nearer of the two.
        slide.said(playing(122), at: 2.875)
        #expect(slide.step(at: 2.9375) == .wait(nil))
        #expect(slide.playhead(at: 2.875)?.place(at: 2.875) == 122)
    }

    /// Once it is known how far a step goes, the video was one step before where it is now, and that is how far.
    /// A video that plays at half the speed is stepped by 2.5 s.
    @Test func oneStepBackIsAsFarAsAStepIsKnownToGo() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(100)), at: 0)
        _ = slide.moved(by: 0.01, to: 108 / 634, at: 0.01)
        var time = 0.01, shows = 100.0
        // The steps that go out over a bar that says after each one what `says` holds for it, and nothing new
        // in between.
        func steps(over says: [Double]) -> [Int] {
            var sent: [Int] = []
            for answer in says {
                var next = slide.step(at: time)
                if case let .wait(seconds?) = next { time += seconds; next = slide.step(at: time) }
                if next == .read { slide.said(playing(shows), at: time); next = slide.step(at: time) }
                guard case let .step(count) = next else { break }
                sent.append(count)
                time += 0.005; slide.stepped(count, at: time)
                shows = answer
                time += 0.05; slide.said(playing(shows), at: time)
                time += 0.06
            }
            return sent
        }
        // Three steps to 107.5 s, and the last two say how far one goes.
        #expect(steps(over: [102.5, 105, 107.5, 0]) == [1, 1, 1])
        #expect(slide.stride == 2.5)
        // Ten seconds on the video has played to 112.5 s, and its bar has said nothing new. By the books it has
        // played to 117.5 s, so with the finger at 112 s a step back goes out. It takes the video to 110 s: 2 s
        // past the place, from half a second after it. So the video is stepped forward again.
        time += 10
        _ = slide.moved(by: 0.01, to: 112 / 634, at: time)
        #expect(steps(over: [110, 112.5, 0]) == [-1, 1])
    }

    /// Once it is known how far a step goes, a bar that is found again while a step is read back is the same bar
    /// only where that step took the video. One that stands further on is another.
    @Test func onceItIsKnownHowFarAStepGoesABarFoundFurtherOnIsAnother() throws {
        // Three steps of 5 s, and the last two say how far one goes.
        var (sent, slide, time) = try rests(at: 114, from: 100, over: [105, 110, 115, nil])
        #expect(sent == [1, 1, 1])
        #expect(slide.stride == 5)
        // A second on the finger points at 121 s, and a step goes out that is read back.
        time += 1
        _ = slide.moved(by: 0.01, to: 121 / 634, at: time)
        #expect(slide.step(at: time) == .read)
        slide.said(bar(115), at: time)
        #expect(slide.step(at: time) == .step(1))
        slide.stepped(1, at: time + 0.005)
        var same = slide
        #expect(!same.turned(to: try #require(bar(120)), at: time + 0.03))
        #expect(slide.turned(to: try #require(bar(127)), at: time + 0.03))
    }

    /// A page may show another bar of a video as long after every step: two tabs with the same video that are
    /// turned to and fro. Each bar that is taken up is something else that has moved the video, and under a finger
    /// that points at a place and rests those are followed three times and no more.
    @Test func aBarThatIsTakenUpAfterEveryStepIsNotSteppedForEver() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(100)), at: 0)
        _ = slide.moved(by: 0.01, to: 200 / 634, at: 0.01)
        var time = 0.01, sent = 0, stands = 100.0
        steps: while sent < 50 {
            switch slide.step(at: time) {
            case .read: time += 0.001; slide.said(bar(stands), at: time)
            case let .step(count):
                sent += abs(count)
                time += 0.005; slide.stepped(count, at: time)
                // Before the step is answered the page shows the other bar, far from this one.
                stands = stands == 100 ? 60 : 100
                time += 0.03
                #expect(slide.turned(to: try #require(bar(stands)), at: time))
            case let .wait(seconds?): time += seconds
            case .wait(nil), .over: break steps
            }
        }
        #expect(sent == 4)
    }

    /// A page may keep its bar up to date for a few seconds after a step and let it stand from then on. What such
    /// a bar says after a long rest is new and old at once. Where one step cannot have led from what it said
    /// before a step to what it says after it, the bar was behind its video, and the video was one step before
    /// where it is now.
    @Test func aBarThatWentWithItsVideoForAWhileIsNotTakenAtItsWordAfterALongRest() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(100)), at: 0)
        // A video at twice the speed, so a step goes 10 s, which nobody knows yet. The first takes it to 110 s.
        _ = slide.moved(by: 0.01, to: 112 / 634, at: 0.25)
        #expect(slide.step(at: 0.25) == .read)
        slide.said(playing(100), at: 0.25)
        #expect(slide.step(at: 0.25) == .step(1))
        slide.stepped(1, at: 0.3125)
        slide.said(playing(110), at: 0.375)
        #expect(slide.step(at: 0.5) == .wait(nil))
        // A minute on it has played to 230 s. Its bar went with it for three seconds and says 116 s. The finger
        // points at 205 s, and by the books the video is at 170 s: a step forward goes out.
        _ = slide.moved(by: 0.01, to: 205 / 634, at: 60.375)
        #expect(slide.step(at: 60.375) == .read)
        slide.said(playing(116), at: 60.375)
        #expect(slide.step(at: 60.375) == .step(1))
        slide.stepped(1, at: 60.4375)
        // It takes the video to 240 s: 35 s past the place, and further from it than it was. Back it goes.
        slide.said(playing(240), at: 60.5)
        #expect(slide.step(at: 60.5625) == .read)
        slide.said(playing(240), at: 60.5625)
        #expect(slide.step(at: 60.5625) == .step(-1))
    }

    /// Once it is known how far a step goes, the bar is not asked where the video was before a step: it was one
    /// step before where it is now. A bar that stood further back than that was behind its video.
    @Test func aBarThatStoodFurtherBackThanAStepGoesWasBehindItsVideo() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(100)), at: 0)
        // Three steps of 10 s to 130 s, and the last two say how far one goes.
        _ = slide.moved(by: 0.01, to: 130 / 634, at: 0.25)
        var time = 0.25
        for (was, shows) in [(100.0, 110.0), (110, 120), (120, 130)] {
            #expect(slide.step(at: time) == .read)
            slide.said(playing(was), at: time)
            #expect(slide.step(at: time) == .step(1))
            slide.stepped(1, at: time + 0.0625)
            slide.said(playing(shows), at: time + 0.125)
            time += 0.1875
        }
        #expect(slide.stride == 10)
        #expect(slide.step(at: time) == .wait(nil))
        // A minute on the video has played to 250 s, and its bar, which went with it for three seconds, says
        // 136 s. The finger points at 225 s, and by the books the video is at 190 s: a step forward goes out.
        _ = slide.moved(by: 0.01, to: 225 / 634, at: 60.75)
        #expect(slide.step(at: 60.75) == .read)
        slide.said(playing(136), at: 60.75)
        #expect(slide.step(at: 60.75) == .step(1))
        slide.stepped(1, at: 60.8125)
        // It takes the video to 260 s: 35 s past the place, from 25 s past it. Back it goes, by what is owed.
        slide.said(playing(260), at: 60.875)
        #expect(slide.step(at: 60.9375) == .step(-3))
    }

    /// A video that plays may be taken to be paused: nothing says that it plays. Its bar is then behind it like
    /// any bar that says nothing new, and after a long rest one step cannot have led from what the bar said to
    /// where the video is. The bar is not taken at its word there either.
    @Test func aVideoThatPlaysThoughNothingSaysSoIsNotLeftFarPastThePlace() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(100)), at: 0)
        _ = slide.moved(by: 0.01, to: 107 / 634, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(bar(105), at: 0.065)
        #expect(slide.step(at: 0.2) == .wait(nil))
        // A minute on it has played to 165 s, and its bar still says 105 s. The finger points at 140 s.
        _ = slide.moved(by: 0.01, to: 140 / 634, at: 60.2)
        #expect(slide.step(at: 60.2) == .read)
        slide.said(bar(105), at: 60.2)
        #expect(slide.step(at: 60.2) == .step(1))
        slide.stepped(1, at: 60.205)
        // The step takes it to 170 s: 30 s past the place, from 25 s past it. Back it goes.
        slide.said(bar(170), at: 60.255)
        #expect(slide.step(at: 60.32) == .read)
        slide.said(bar(170), at: 60.32)
        #expect(slide.step(at: 60.32) == .step(-1))
    }

    /// A page may put the video back while the next step is still being read back, so that the bar's answer to
    /// that step goes the other way than the step did. That is something else that has moved the video, as where
    /// the bar says so before a step: it is followed three times, and after that the video is left where it is
    /// until the finger moves.
    @Test func aPageThatPutsTheVideoBackAsAStepIsReadBackIsNotSteppedForEver() throws {
        // The first step is answered, the second finds the video put back, and the third gets no answer.
        var outcome = try rests(at: 200, from: 100, over: Array(repeating: [105, 100, nil], count: 40).flatMap { $0 })
        #expect(outcome.sent == Array(repeating: 1, count: 11))
        // Two steps are answered, the third finds the video put back, and the fourth gets no answer.
        outcome = try rests(at: 200, from: 100, over: Array(repeating: [105, 110, 100, nil], count: 40).flatMap { $0 })
        #expect(outcome.sent == Array(repeating: 1, count: 15))
        // And the other way: the finger points to a place before the video, and the page puts the video forward
        // again, further than it plays in that time.
        outcome = try rests(at: 20, from: 100, over: Array(repeating: [95, 100, nil], count: 40).flatMap { $0 })
        #expect(outcome.sent == Array(repeating: -1, count: 11))
    }

    /// An answer that went the other way than its step says nothing of how far a step goes.
    @Test func nothingIsLearntFromAnAnswerThatWentAgainstItsStep() throws {
        // The second step is answered from where the page put the video back to, 5 s before. With the third that
        // would make two steps of 5 s in a row, and only one of them was a step.
        let outcome = try rests(at: 200, from: 100, over: [105, 100, 105])
        #expect(outcome.sent == [1, 1, 1])
        #expect(outcome.slide.stride == nil)
    }

    /// A step back may leave the video further on than its bar said before the step. No step back leads there, so
    /// the bar was behind its video, and it is not taken at its word though nothing says that the video plays.
    @Test func aBarThatAStepBackLeavesBehindWasBehindItsVideo() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(100)), at: 0)
        _ = slide.moved(by: 0.01, to: 107 / 634, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(bar(105), at: 0.065)
        #expect(slide.step(at: 0.2) == .wait(nil))
        // Half a minute on, a click on the page has put the video at 60 s and it has played to 80 s. Its bar says
        // 63 s. The finger points at 100 s, and by the books the video stands at 105 s: a step back goes out.
        _ = slide.moved(by: 0.01, to: 100 / 634, at: 30.2)
        #expect(slide.step(at: 30.2) == .read)
        slide.said(bar(63), at: 30.2)
        #expect(slide.step(at: 30.2) == .step(-1))
        slide.stepped(-1, at: 30.205)
        // It takes the video to 75 s: 25 s before the place, and from there it goes forward.
        slide.said(bar(75), at: 30.255)
        #expect(slide.step(at: 30.32) == .read)
        slide.said(bar(75), at: 30.32)
        #expect(slide.step(at: 30.32) == .step(1))
    }

    /// Once it is known how far a step goes, nobody needs the bar's word for where the video was: one step before
    /// where it is now. So a bar that was behind its video does no harm, though nothing says that the video plays.
    @Test func onceItIsKnownHowFarAStepGoesTheBarIsNotAskedWhereTheVideoWas() throws {
        // Three steps of 5 s, and the last two say how far one goes.
        var (sent, slide, time) = try rests(at: 114, from: 100, over: [105, 110, 115, nil])
        #expect(sent == [1, 1, 1])
        #expect(slide.stride == 5)
        // Ten seconds on the video has played to 125 s, and its bar still says 115 s. The finger points at 124 s.
        // One step takes the video to 130 s: 6 s past the place, from 1 s past it. So back it goes.
        time += 10
        _ = slide.moved(by: 0.01, to: 124 / 634, at: time)
        sent = steps(of: &slide, from: 115, at: &time, over: [130, 125])
        #expect(sent == [1, -1])
    }

    /// A finger that moves on over a bar that is gone, or over one that threw the video, asks for nothing more.
    /// No step goes to that bar, and the meter stays where the steps got to.
    @Test func aFingerThatMovesOnOverABarThatIsGoneAsksForNothing() throws {
        for mode in [SlideMode.relative, .absolute] {
            var slide = SteppedSlide(edgeMM: 100, mode: mode, sensitivity: 1, at: 0)
            slide.found(try #require(bar(100)), at: 0)
            _ = slide.moved(by: 0.3, to: 0.5, at: 0.01)
            slide.said(bar(100), at: 0.01)
            #expect(slide.step(at: 0.01) == .step(1))
            slide.stepped(1, at: 0.015)
            slide.said(bar(105), at: 0.065)
            var gone = slide, wild = slide
            gone.said(nil, at: 0.125)
            _ = gone.moved(by: 0.3, to: 0.95, at: 0.2)
            #expect(gone.playhead(at: 0.2)?.place(at: 0.2) == 105, "\(mode)")
            wild.said(bar(105), at: 0.125)
            #expect(wild.step(at: 0.125) == .step(1), "\(mode)")
            wild.stepped(1, at: 0.13)
            wild.said(bar(400), at: 0.18)
            _ = wild.moved(by: 0.3, to: 0.95, at: 0.2)
            #expect(wild.playhead(at: 0.2)?.place(at: 0.2) == 400, "\(mode)")
        }
    }

    /// Once the stepping of a slide is over, a finger that moves on asks for nothing more: nobody is left to make
    /// the steps that it would owe, and the meter is not to point where no step goes. That is so where what was
    /// owed was let go, as when the bar takes no more steps or its app has gone behind another, and where a
    /// video that plays has come to its end.
    @Test func aFingerThatMovesOnOnceTheSteppingIsOverAsksForNothing() throws {
        for mode in [SlideMode.relative, .absolute] {
            var slide = SteppedSlide(edgeMM: 100, mode: mode, sensitivity: 1, at: 0)
            slide.found(try #require(bar(100)), at: 0)
            _ = slide.moved(by: 0.3, to: 0.5, at: 0.01)
            slide.said(bar(100), at: 0.01)
            #expect(slide.step(at: 0.01) == .step(1))
            slide.stepped(1, at: 0.015)
            slide.said(bar(105), at: 0.065)
            // The bar takes no more steps, and what is still owed is let go.
            slide.letGo()
            #expect(slide.playhead(at: 0.07)?.place(at: 0.07) == 105, "\(mode)")
            _ = slide.moved(by: 0.3, to: 0.95, at: 0.2)
            #expect(slide.playhead(at: 0.2)?.place(at: 0.2) == 105, "\(mode)")
        }
        // A video that plays comes to its end under a finger that rests, and the slide is over.
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(620)), at: 0)
        _ = slide.moved(by: 0.01, to: 627 / 634, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(playing(625), at: 0.065)
        #expect(slide.step(at: 0.2) == .wait(nil))
        #expect(slide.step(at: 20) == .over)
        let end = try #require(slide.playhead(at: 20)?.place(at: 20))
        _ = slide.moved(by: -0.5, to: 0.3, at: 21)
        #expect(slide.playhead(at: 21)?.place(at: 21) == end)
    }

    /// A finger may move in the moment before the stepping ends: as a video is about to come to its end. What it
    /// asked for then is let go with everything else once the video has ended, and the meter is left where the
    /// video is, not where no step will take it.
    @Test func whatAFingerAskedForAsTheSteppingEndedIsLetGo() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(620)), at: 0)
        _ = slide.moved(by: 0.01, to: 627 / 634, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(playing(625), at: 0.065)
        #expect(slide.step(at: 0.2) == .wait(nil))
        // The video ends 9 s after its bar said 625 s. The finger moves back a moment before that, and the slide
        // is asked what to do a moment after it.
        _ = slide.moved(by: -0.5, to: 0.3, at: 9)
        #expect(slide.playhead(at: 9)?.place(at: 9) != 634)
        #expect(slide.step(at: 9.1) == .over)
        #expect(slide.playhead(at: 9.1)?.place(at: 9.1) == 634)
    }

    /// And one that moves once the video has ended, before the slide has been asked what to do, is shown nothing
    /// new: the meter does not go, for a moment, where no step will take the video.
    @Test func aFingerThatMovesOnceTheVideoHasEndedIsShownNothingNew() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        for mode in [SlideMode.absolute, .relative] {
            var slide = SteppedSlide(edgeMM: 100, mode: mode, sensitivity: 1, at: 0)
            slide.found(try #require(playing(620)), at: 0)
            _ = slide.moved(by: 0.06, to: 627 / 634, at: 0.01)
            #expect(slide.step(at: 0.01) == .step(1))
            slide.stepped(1, at: 0.015)
            slide.said(playing(625), at: 0.065)
            // Ten seconds on the video has ended, and nobody has asked the slide what to do since.
            _ = slide.moved(by: -0.5, to: 0.3, at: 10)
            #expect(slide.playhead(at: 10)?.place(at: 10) == 634, "\(mode)")
            #expect(slide.step(at: 10) == .over)
        }
    }

    /// Until its bar has answered a step, nobody knows where a video is: the bar may have been old when it was
    /// found. So a video that would have ended by now if the bar had been right is still stepped, and a finger
    /// that moves over it is heard.
    @Test func aFingerIsHeardOverAVideoThatMayHaveEndedUntilItsBarHasAnsweredAStep() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(PlayerReading(position: 630, length: 634, isPlaying: true)), at: 0)
        _ = slide.moved(by: -0.5, to: 0.3, at: 10)
        #expect(slide.step(at: 10) == .read)
        slide.said(PlayerReading(position: 630, length: 634, isPlaying: true), at: 10.01)
        #expect(slide.step(at: 10.01) == .step(-1))
    }

    /// A step back is asked for a moment before a video that plays comes to its end, and goes out a moment after
    /// it: the app is asked which page is in front in between, and that takes its time. The step takes the video
    /// back from its end, so the slide goes on, and where the finger went in between is where the video goes.
    @Test func aFingerThatMovesWhileAStepTakesTheVideoBackFromItsEndIsHeard() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(620)), at: 0)
        _ = slide.moved(by: 0.01, to: 627 / 634, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(playing(625), at: 0.065)
        #expect(slide.step(at: 0.2) == .wait(nil))
        // The bar stands at 625 s while the video plays on. At 9 s it is a tenth of a second from its end.
        _ = slide.moved(by: -0.05, to: 600 / 634, at: 9)
        #expect(slide.step(at: 9) == .read)
        slide.said(playing(625), at: 9)
        #expect(slide.step(at: 9) == .step(-1))
        // By where it is taken to be, the video has ended before that step goes out. The finger moves on to 300 s.
        _ = slide.moved(by: -0.5, to: 300 / 634, at: 9.08)
        // What the finger does now is kept until that step has gone out, and the meter stays where it was.
        #expect(slide.playhead(at: 9.08)?.place(at: 9.08) == 599)
        slide.stepped(-1, at: 9.095)
        // It counts as soon as the step has gone out, whether the bar answers that step or not.
        let atOnce = try #require(slide.playhead(at: 9.1)?.place(at: 9.1))
        #expect(abs(atOnce - 300) < 5, "the meter at \(atOnce) s once the step has gone out")
        slide.said(playing(629), at: 9.145)
        let shown = try #require(slide.playhead(at: 9.145)?.place(at: 9.145))
        #expect(abs(shown - 300) < 5, "the meter at \(shown) s")
    }

    /// The same where the finger counts: what it asks for while such a step is on its way is owed like the rest.
    @Test func whatAFingerAsksForWhileAStepTakesTheVideoBackFromItsEndIsOwed() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .relative, sensitivity: 1, at: 0)
        slide.found(try #require(playing(620)), at: 0)
        for move in 1...12 { _ = slide.moved(by: 0.01, to: 0.5, at: 0.05 * Double(move)) }
        #expect(slide.step(at: 0.6) == .read)
        slide.said(playing(620), at: 0.6)
        #expect(slide.step(at: 0.6) == .step(1))
        slide.stepped(1, at: 0.605)
        slide.said(playing(625), at: 0.655)
        #expect(slide.step(at: 0.8) == .wait(nil))
        // Slowly back, as the video comes to within a twentieth of a second of its end: one step back is due.
        for move in 0..<8 { _ = slide.moved(by: -0.01, to: 0.5, at: 9.25 + 0.05 * Double(move)) }
        #expect(slide.step(at: 9.6) == .read)
        slide.said(playing(625), at: 9.6)
        #expect(slide.step(at: 9.6) == .step(-1))
        // The video has ended by where it is taken to be, the step has not gone out yet, and the finger moves on.
        for move in 0..<5 { _ = slide.moved(by: -0.02, to: 0.5, at: 9.66 + 0.01 * Double(move)) }
        slide.stepped(-1, at: 9.71)
        slide.said(playing(629), at: 9.76)
        // More is owed than that one step took: the bar is asked where the video is, for the next one.
        #expect(slide.step(at: 9.9) == .read)
    }

    /// And a finger that turns and pushes on while such a step is on its way has asked for no more than there is
    /// room for from where that step leaves the video. It is not counted against the end that the step takes the
    /// video back from.
    @Test func whatAFingerAsksForAsAStepTakesTheVideoBackFromItsEndIsCountedFromWhereThatStepLeavesIt() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .relative, sensitivity: 1, at: 0)
        slide.found(try #require(playing(620)), at: 0)
        for move in 1...12 { _ = slide.moved(by: 0.01, to: 0.5, at: 0.05 * Double(move)) }
        #expect(slide.step(at: 0.6) == .read)
        slide.said(playing(620), at: 0.6)
        #expect(slide.step(at: 0.6) == .step(1))
        slide.stepped(1, at: 0.605)
        slide.said(playing(625), at: 0.655)
        #expect(slide.step(at: 0.8) == .wait(nil))
        for move in 0..<8 { _ = slide.moved(by: -0.01, to: 0.5, at: 9.25 + 0.05 * Double(move)) }
        #expect(slide.step(at: 9.6) == .read)
        slide.said(playing(625), at: 9.6)
        #expect(slide.step(at: 9.6) == .step(-1))
        // The video has ended by where it is taken to be, and the finger pushes on towards the end.
        _ = slide.moved(by: 0.14, to: 0.5, at: 9.7)
        slide.stepped(-1, at: 9.71)
        slide.said(playing(629), at: 9.76)
        // The step left the video 3 s before the last place that a step goes to, so 3 s are owed and no more. A
        // finger that goes slowly back by 6 s from there has asked for a step back.
        _ = slide.moved(by: -0.04, to: 0.5, at: 10)
        for move in 1...8 { _ = slide.moved(by: -0.01, to: 0.5, at: 10 + 0.05 * Double(move)) }
        #expect(slide.step(at: 10.45) == .read)
    }

    /// Where the finger counts, the meter stretches a little past an end that the finger pushes against. Once the
    /// stepping is over, a finger that moves on asks for nothing more, and it stretches nothing any longer.
    @Test func theMeterIsNotLeftStretchedOnceTheSteppingIsOver() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .relative, sensitivity: 1, at: 0)
        slide.found(try #require(playing(620)), at: 0)
        for move in 1...12 { _ = slide.moved(by: 0.01, to: 0.5, at: 0.05 * Double(move)) }
        #expect(slide.step(at: 0.6) == .read)
        slide.said(playing(620), at: 0.6)
        #expect(slide.step(at: 0.6) == .step(1))
        slide.stepped(1, at: 0.605)
        slide.said(playing(625), at: 0.655)
        // On past the end, by more than the video has left.
        for move in 0..<24 { _ = slide.moved(by: 0.01, to: 0.5, at: 0.7 + 0.01 * Double(move)) }
        #expect(slide.overshoot > 0)
        // The video plays to its end, and the finger comes back a little.
        _ = slide.moved(by: -0.01, to: 0.5, at: 10)
        #expect(slide.step(at: 10) == .over)
        // A finger that rests there holds the stretch, as it does at the end of any slide.
        #expect(slide.overshoot > 0)
        _ = slide.moved(by: 0.01, to: 0.5, at: 10.05)
        #expect(slide.overshoot == 0)
    }

    /// A finger that turns back as a video has ended pushes against no end: it gets no tick for one, and the meter
    /// is not stretched.
    @Test func aFingerThatTurnsBackAsTheVideoHasEndedPushesAgainstNoEnd() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .relative, sensitivity: 1, at: 0)
        slide.found(try #require(playing(620)), at: 0)
        for move in 1...12 { _ = slide.moved(by: 0.01, to: 0.5, at: 0.05 * Double(move)) }
        #expect(slide.step(at: 0.6) == .read)
        slide.said(playing(620), at: 0.6)
        #expect(slide.step(at: 0.6) == .step(1))
        slide.stepped(1, at: 0.605)
        slide.said(playing(625), at: 0.655)
        // A second is still owed, which is less than half a step, and the video plays to its end.
        #expect(slide.step(at: 0.8) == .wait(nil))
        #expect(slide.moved(by: -0.01, to: 0.5, at: 10) == nil)
        #expect(slide.overshoot == 0)
        #expect(slide.step(at: 10) == .over)
    }

    /// The bar is being asked as the video ends by where it is taken to be, and the finger moves on. Where the bar
    /// then tells of a jump, somebody has clicked on the page, and what the finger did counts from there.
    @Test func aFingerThatMovesWhileTheBarIsAskedAsTheVideoEndsIsHeardWhereTheBarTellsOfAJump() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(620)), at: 0)
        _ = slide.moved(by: 0.01, to: 627 / 634, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(playing(625), at: 0.065)
        #expect(slide.step(at: 0.2) == .wait(nil))
        _ = slide.moved(by: -0.05, to: 600 / 634, at: 9)
        #expect(slide.step(at: 9) == .read)
        _ = slide.moved(by: -0.5, to: 300 / 634, at: 9.08)
        slide.said(playing(100), at: 9.1)
        let shown = try #require(slide.playhead(at: 9.1)?.place(at: 9.1))
        #expect(abs(shown - 300) < 5, "the meter at \(shown) s")
    }

    /// Where the bar has nothing new to say then, the video has ended for all that anyone knows. Nothing that the
    /// finger did since is shown, and the slide is over.
    @Test func aFingerThatMovesWhileTheBarIsAskedAsTheVideoEndsIsShownNothingWhereTheBarStands() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(620)), at: 0)
        _ = slide.moved(by: 0.01, to: 627 / 634, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(playing(625), at: 0.065)
        #expect(slide.step(at: 0.2) == .wait(nil))
        _ = slide.moved(by: -0.05, to: 600 / 634, at: 9)
        #expect(slide.step(at: 9) == .read)
        _ = slide.moved(by: -0.5, to: 300 / 634, at: 9.08)
        slide.said(playing(625), at: 9.1)
        // The meter is where the finger asked for before the video ended, until the slide is asked what to do.
        #expect(slide.playhead(at: 9.1)?.place(at: 9.1) == 599)
        #expect(slide.step(at: 9.1) == .over)
        #expect(slide.playhead(at: 9.1)?.place(at: 9.1) == 634)
    }

    /// And where the page in front turns out to show another bar, of a video as long, before a step that was on
    /// its way goes out: that video is stepped to where the finger points now, not to where it pointed before.
    @Test func aFingerThatMovesAsTheVideoEndsIsHeardOverTheBarThatIsTakenUpThen() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(620)), at: 0)
        _ = slide.moved(by: 0.01, to: 627 / 634, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(playing(625), at: 0.065)
        #expect(slide.step(at: 0.2) == .wait(nil))
        _ = slide.moved(by: -0.05, to: 600 / 634, at: 9)
        #expect(slide.step(at: 9) == .read)
        slide.said(playing(625), at: 9)
        #expect(slide.step(at: 9) == .step(-1))
        _ = slide.moved(by: -0.5, to: 300 / 634, at: 9.08)
        // The other video stands at 450 s: back from there is towards 300 s, and forward would be towards 600 s.
        let other = try #require(playing(450))
        let isAnother = slide.turned(to: other, at: 9.09)
        #expect(isAnother)
        #expect(slide.step(at: 9.09) == .step(-1))
    }

    /// A page that is busy now and then may answer a step seconds late: every other question to it comes back
    /// empty and late, and each puts off the time by which the step has to be answered. Two in a row would end
    /// the slide. The video can have ended again by where it is taken to be in the meantime. What the finger does
    /// then counts from where the bar says the step took the video.
    @Test func aFingerThatMovesAsTheVideoEndsOverABusyPageIsHeardOnceItsBarAnswers() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(620)), at: 0)
        _ = slide.moved(by: 0.01, to: 627 / 634, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(playing(625), at: 0.065)
        #expect(slide.step(at: 0.2) == .wait(nil))
        _ = slide.moved(by: -0.05, to: 600 / 634, at: 9)
        #expect(slide.step(at: 9) == .read)
        slide.said(playing(625), at: 9)
        #expect(slide.step(at: 9) == .step(-1))
        slide.stepped(-1, at: 9.02)
        // The step took the video back to 629 s. Questions to its page come back empty and late for five and a
        // half seconds in all, and by then the video has ended once more by where it is taken to be.
        slide.keptWaiting(for: 5.5)
        _ = slide.moved(by: -0.5, to: 300 / 634, at: 14.5)
        slide.said(playing(629), at: 14.52)
        let shown = try #require(slide.playhead(at: 14.52)?.place(at: 14.52))
        #expect(abs(shown - 300) < 5, "the meter at \(shown) s")
    }

    /// What the finger did once the video had ended is let go with the rest when the slide says that it is over.
    /// Whatever the bar says after that, nothing is owed for it.
    @Test func whatAFingerDidOnceTheVideoHadEndedIsLetGoWithTheRest() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(620)), at: 0)
        _ = slide.moved(by: 0.01, to: 627 / 634, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(playing(625), at: 0.065)
        #expect(slide.step(at: 0.2) == .wait(nil))
        _ = slide.moved(by: -0.5, to: 300 / 634, at: 10)
        #expect(slide.step(at: 10) == .over)
        slide.said(playing(100), at: 10.1)
        #expect(slide.playhead(at: 10.1)?.place(at: 10.1) == 100)
    }

    /// What was kept counts once. When the bar answers the step that took the video back, it is not counted again.
    @Test func whatAFingerDidAsTheVideoEndedCountsOnce() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .relative, sensitivity: 1, at: 0)
        slide.found(try #require(playing(620)), at: 0)
        for move in 1...12 { _ = slide.moved(by: 0.01, to: 0.5, at: 0.05 * Double(move)) }
        #expect(slide.step(at: 0.6) == .read)
        slide.said(playing(620), at: 0.6)
        #expect(slide.step(at: 0.6) == .step(1))
        slide.stepped(1, at: 0.605)
        slide.said(playing(625), at: 0.655)
        #expect(slide.step(at: 0.8) == .wait(nil))
        for move in 0..<8 { _ = slide.moved(by: -0.01, to: 0.5, at: 9.25 + 0.05 * Double(move)) }
        #expect(slide.step(at: 9.6) == .read)
        slide.said(playing(625), at: 9.6)
        #expect(slide.step(at: 9.6) == .step(-1))
        // Five moves back are kept. With what was owed before, they come to two steps more than the one on its way.
        for move in 0..<5 { _ = slide.moved(by: -0.02, to: 0.5, at: 9.66 + 0.01 * Double(move)) }
        slide.stepped(-1, at: 9.71)
        let atOnce = try #require(slide.playhead(at: 9.71)?.place(at: 9.71))
        #expect(abs(atOnce - 619) < 0.01, "the meter at \(atOnce) s once the step has gone out")
        slide.said(playing(629), at: 9.76)
        #expect(slide.playhead(at: 9.76)?.place(at: 9.76) == 619)
    }

    /// And it counts in the order that it was done: where the finger points to a place, the last place is the one.
    @Test func whatAFingerDidAsTheVideoEndedCountsInTheOrderThatItWasDone() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(620)), at: 0)
        _ = slide.moved(by: 0.01, to: 627 / 634, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(playing(625), at: 0.065)
        #expect(slide.step(at: 0.2) == .wait(nil))
        _ = slide.moved(by: -0.05, to: 600 / 634, at: 9)
        #expect(slide.step(at: 9) == .read)
        slide.said(playing(625), at: 9)
        #expect(slide.step(at: 9) == .step(-1))
        // The video has ended by where it is taken to be. The finger goes to 500 s, and on to 300 s.
        _ = slide.moved(by: -0.15, to: 500 / 634, at: 9.07)
        _ = slide.moved(by: -0.3, to: 300 / 634, at: 9.08)
        slide.stepped(-1, at: 9.095)
        let shown = try #require(slide.playhead(at: 9.1)?.place(at: 9.1))
        #expect(abs(shown - 300) < 5, "the meter at \(shown) s")
    }

    /// The same before the bar is found: of two places that the finger pointed to, the video goes to the last.
    @Test func whatAFingerDidBeforeTheBarWasFoundCountsInTheOrderThatItWasDone() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        _ = slide.moved(by: 0.15, to: 500 / 634, at: 0.02)
        _ = slide.moved(by: -0.3, to: 300 / 634, at: 0.04)
        slide.found(try #require(bar(400)), at: 0.05)
        #expect(slide.step(at: 0.05) == .step(-1))
    }

    /// The page in front is asked for its bar while a step is on its way, and shows the bar that was stepped,
    /// where it stood. Nothing is known by that about where the video is, so what the finger did as the video
    /// ended is still kept, and the meter stays where it was.
    @Test func whatAFingerDidAsTheVideoEndedIsKeptWhereTheSameBarIsFoundAgain() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(620)), at: 0)
        _ = slide.moved(by: 0.01, to: 627 / 634, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(playing(625), at: 0.065)
        #expect(slide.step(at: 0.2) == .wait(nil))
        _ = slide.moved(by: -0.05, to: 600 / 634, at: 9)
        #expect(slide.step(at: 9) == .read)
        slide.said(playing(625), at: 9)
        #expect(slide.step(at: 9) == .step(-1))
        _ = slide.moved(by: -0.5, to: 300 / 634, at: 9.08)
        let same = try #require(playing(625))
        let isAnother = slide.turned(to: same, at: 9.085)
        #expect(!isAnother)
        #expect(slide.playhead(at: 9.085)?.place(at: 9.085) == 599)
        slide.stepped(-1, at: 9.095)
        let shown = try #require(slide.playhead(at: 9.1)?.place(at: 9.1))
        #expect(abs(shown - 300) < 5, "the meter at \(shown) s")
    }

    /// Where the finger counts, it is the same until the bar has answered a step: a video that would have ended
    /// by now if its bar had been right when it was found is still stepped, and the finger is heard.
    @Test func aFingerThatCountsIsHeardOverAVideoThatMayHaveEndedUntilItsBarHasAnsweredAStep() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .relative, sensitivity: 1, at: 0)
        slide.found(try #require(PlayerReading(position: 630, length: 634, isPlaying: true)), at: 0)
        _ = slide.moved(by: -0.2, to: 0.5, at: 6)
        #expect(slide.step(at: 6) == .read)
        slide.said(PlayerReading(position: 630, length: 634, isPlaying: true), at: 6.01)
        #expect(slide.step(at: 6.01) == .step(-1))
    }

    /// A video that is paused at its end has not played to it, and stays there. A finger that moves over it is
    /// heard at once: nothing is on its way that would say where the video is.
    @Test func aFingerIsHeardOverAVideoThatIsPausedAtItsEnd() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .relative, sensitivity: 1, at: 0)
        slide.found(try #require(bar(626)), at: 0)
        for move in 1...12 { _ = slide.moved(by: 0.01, to: 0.5, at: 0.05 * Double(move)) }
        #expect(slide.step(at: 0.6) == .read)
        slide.said(bar(626), at: 0.6)
        #expect(slide.step(at: 0.6) == .step(1))
        slide.stepped(1, at: 0.605)
        // This page's step goes further than a step is taken to go: to the very end, where the video stays paused.
        slide.said(bar(634), at: 0.655)
        for move in 1...12 { _ = slide.moved(by: -0.01, to: 0.5, at: 1 + 0.05 * Double(move)) }
        #expect(slide.step(at: 1.6) == .read)
        slide.said(bar(634), at: 1.6)
        #expect(slide.step(at: 1.6) == .step(-1))
    }

    /// A step back over a video that has played on can be answered from further on than the bar's answer before.
    /// That is the video's own doing and nothing else's, so it is not one of the three times that something else
    /// moved the video: three are still followed after it.
    @Test func aStepBackOverAVideoThatHasPlayedOnIsNotSomethingElse() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(100)), at: 0)
        _ = slide.moved(by: 0.01, to: 107 / 634, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(playing(105), at: 0.065)
        // Twenty seconds on the video is at 125 s, and its bar still says 105 s. The finger points at 119 s, and one
        // step back takes the video to 120 s: further on than the bar's answer before, and no further than it plays.
        _ = slide.moved(by: 0.01, to: 119 / 634, at: 20.065)
        #expect(slide.step(at: 20.065) == .read)
        slide.said(playing(105), at: 20.065)
        #expect(slide.step(at: 20.065) == .step(-1))
        slide.stepped(-1, at: 20.07)
        slide.said(playing(120), at: 20.12)
        #expect(slide.step(at: 20.2) == .wait(nil))
        // Three times another bar of a video as long is taken up, and each is stepped to where the finger points.
        for (place, time) in [(300.0, 21.0), (500, 22), (200, 23)] {
            #expect(slide.turned(to: try #require(playing(place)), at: time))
            #expect(slide.step(at: time) != .wait(nil))
        }
        // The fourth is left where it is.
        #expect(slide.turned(to: try #require(playing(400)), at: 24))
        #expect(slide.step(at: 24) == .wait(nil))
    }

    /// A video has begun again only where it may have come to its end. One that a step back takes from its middle
    /// to its start has not: the step threw it there, and the slide is over.
    @Test func aStepBackThatTakesAVideoFromItsMiddleToItsStartHasThrownIt() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(100)), at: 0)
        _ = slide.moved(by: 0.01, to: 20 / 634, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(-1))
        slide.stepped(-1, at: 0.015)
        // The first answer of a slide says where the video is, and nothing is judged by it.
        slide.said(bar(95), at: 0.065)
        #expect(slide.step(at: 0.125) == .read)
        slide.said(bar(95), at: 0.125)
        #expect(slide.step(at: 0.125) == .step(-1))
        slide.stepped(-1, at: 0.13)
        slide.said(bar(0), at: 0.18)
        #expect(slide.isWild)
        #expect(slide.step(at: 0.24) == .over)
    }

    /// And only where it stands near its start. One that a step back takes from its last second to its middle has
    /// not begun again either: that is a throw too, whatever a video does that is set to repeat a part of itself.
    @Test func aStepBackThatTakesAVideoFromItsEndToItsMiddleHasThrownIt() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(620)), at: 0)
        // The finger points at the end, and two steps take the video as near to it as steps may: 630 s of 634.
        _ = slide.moved(by: 0.01, to: 1, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(playing(625), at: 0.065)
        #expect(slide.step(at: 0.125) == .read)
        slide.said(playing(625), at: 0.125)
        #expect(slide.step(at: 0.125) == .step(1))
        slide.stepped(1, at: 0.13)
        slide.said(playing(630), at: 0.18)
        #expect(slide.step(at: 0.24) == .wait(nil))
        // In the video's last second the finger moves back and points at 240 s. A step back goes out, and the bar
        // answers it from 300 s: no video gets there by beginning again.
        _ = slide.moved(by: -0.6, to: 240 / 634, at: 4)
        #expect(slide.step(at: 4) == .read)
        slide.said(playing(633), at: 4)
        #expect(slide.step(at: 4) == .step(-1))
        slide.stepped(-1, at: 4.005)
        slide.said(playing(300), at: 4.25)
        #expect(slide.isWild)
        #expect(slide.step(at: 4.31) == .over)
    }

    /// A video of 634 s that is paused at 300 s and stepped to 310 s, on a page where a step goes 10 s. `rest`
    /// after the bar said so, it answers a step back, which the finger asked for by pointing at 303 s, from 300 s.
    private func steppedBack(after rest: Double) throws -> (slide: SteppedSlide, time: Double) {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(300)), at: 0)
        _ = slide.moved(by: 0.01, to: 310 / 634, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(bar(310), at: 0.065)
        #expect(slide.step(at: 0.2) == .wait(nil))
        let time = 0.065 + rest
        _ = slide.moved(by: -0.01, to: 303 / 634, at: time - 0.055)
        #expect(slide.step(at: time - 0.055) == .read)
        slide.said(bar(310), at: time - 0.055)
        #expect(slide.step(at: time - 0.055) == .step(-1))
        slide.stepped(-1, at: time - 0.05)
        slide.said(bar(300), at: time)
        return (slide, time)
    }

    /// A step back after a rest that takes the video before the place is past it like any other. Nothing says
    /// that this video plays, so its bar is taken at its word: the video stands one step before where it stood,
    /// and that is nearer the place, so it is left there. That is so for as long as the video cannot have played
    /// to its end and on to where it is now since its bar last answered. To be at 300 s after beginning again it
    /// has to have played 624 s, which takes 156 s at four times the speed, less the second that a bar may be off.
    @Test func aStepBackAfterARestIsJudgedLikeAnyOther() throws {
        var (slide, time) = try steppedBack(after: 155.5)
        // 3 s before the place, from 7 s after it.
        #expect(slide.step(at: time + 0.065) == .wait(nil))
        #expect(slide.playhead(at: time + 0.065)?.place(at: time + 0.065) == 300)
    }

    /// After a rest in which the video can have played to its end and on to where it is now, nothing says that it
    /// stood still: nothing says that it plays, and of a video that is set to repeat Safari never does. It may
    /// have begun again unseen, and then its bar's word from before the step is as old as the rest is long. So
    /// the video is taken to have been one step before where it is now. A video that did stand still is stepped
    /// twice more for that, and is left where its bar's word would have left it at once.
    @Test func aBarIsNotTakenAtItsWordOnceItsVideoCanHaveBegunAgainUnseen() throws {
        var (slide, time) = try steppedBack(after: 155.9)
        // As one that was at 305 s, it was 2 s from the place and is 3 s from it now: forward it goes.
        #expect(slide.step(at: time + 0.065) == .read)
        slide.said(bar(300), at: time + 0.065)
        #expect(slide.step(at: time + 0.065) == .step(1))
        slide.stepped(1, at: time + 0.07)
        slide.said(bar(310), at: time + 0.12)
        // The bar's word is fresh now: 7 s past the place, from 3 s before it. Back it goes.
        #expect(slide.step(at: time + 0.185) == .read)
        slide.said(bar(310), at: time + 0.185)
        #expect(slide.step(at: time + 0.185) == .step(-1))
        slide.stepped(-1, at: time + 0.19)
        slide.said(bar(300), at: time + 0.24)
        // Past the place for the third time, and there it is left.
        #expect(slide.step(at: time + 0.305) == .wait(nil))
        #expect(slide.playhead(at: time + 0.305)?.place(at: time + 0.305) == 300)
    }

    /// A clip hardly longer than one step: a step back from its end takes it to its start, and that looks like a
    /// clip that has begun again. It is still a step that took the video past the place, and it is judged: the
    /// start is nearer than the end was, so the clip is left there and not sent to and fro.
    @Test func aClipHardlyLongerThanAStepIsNotSentToAndFro() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(0, of: 11)), at: 0)
        // The finger points at 3 s of 11 s, and a step goes 10 s here.
        _ = slide.moved(by: 0.01, to: 3 / 11, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(bar(10, of: 11), at: 0.165)
        #expect(slide.step(at: 0.23) == .read)
        slide.said(bar(10, of: 11), at: 0.23)
        #expect(slide.step(at: 0.23) == .step(-1))
        slide.stepped(-1, at: 0.235)
        slide.said(bar(0, of: 11), at: 0.385)
        #expect(!slide.isWild)
        // 3 s before the place, from 7 s after it.
        #expect(slide.step(at: 0.45) == .wait(nil))
    }

    /// How far a step led is told from what the bar said just before it, and not from its answer to the step
    /// before: a bar that goes with its video says something else by then. Nothing says that this video plays, so
    /// its bar is taken at its word, and that word is the one it gave last.
    @Test func howFarAStepLedIsToldFromWhatTheBarSaidJustBeforeIt() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(100)), at: 0)
        _ = slide.moved(by: 0.01, to: 107 / 634, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(bar(105), at: 0.065)
        #expect(slide.step(at: 0.2) == .wait(nil))
        // A minute on the video has played to 165 s, and its bar says so. The finger points at 171 s. A step goes
        // 10 s on this page and takes the video to 175 s: 4 s past the place, from 6 s before it.
        _ = slide.moved(by: 0.01, to: 171 / 634, at: 60.2)
        #expect(slide.step(at: 60.2) == .read)
        slide.said(bar(165), at: 60.2)
        #expect(slide.step(at: 60.2) == .step(1))
        slide.stepped(1, at: 60.205)
        slide.said(bar(175), at: 60.255)
        #expect(slide.step(at: 60.32) == .wait(nil))
    }

    /// A clip that is set to repeat is taken to be paused in Safari, and its bar may stand while it plays. A step
    /// back that finds such a clip at its start has not taken it there from where the bar said: the clip may have
    /// begun again since, and then nobody knows where it was. So it is not left at its start for being nearer
    /// the place than the bar's old word. It is stepped on to where the finger points.
    @Test func aClipThatMayHaveBegunAgainUnseenIsSteppedOnToWhereTheFingerPoints() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(13, of: 20)), at: 0)
        _ = slide.moved(by: 0.01, to: 0.9, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(bar(18, of: 20), at: 0.065)
        #expect(slide.step(at: 0.2) == .wait(nil))
        // Four seconds on the clip has played to its end and begun again. It is at 2 s, and its bar still says
        // 18 s. The finger points at 8.5 s, and one step back takes the clip to its start.
        _ = slide.moved(by: -0.01, to: 0.425, at: 4.2)
        #expect(slide.step(at: 4.2) == .read)
        slide.said(bar(18, of: 20), at: 4.2)
        #expect(slide.step(at: 4.2) == .step(-1))
        slide.stepped(-1, at: 4.205)
        slide.said(bar(0, of: 20), at: 4.255)
        // Two steps forward take it to 10 s: 1.5 s past the place, and as near as steps of 5 s get.
        #expect(slide.step(at: 4.32) == .read)
        slide.said(bar(0, of: 20), at: 4.32)
        #expect(slide.step(at: 4.32) == .step(1))
        slide.stepped(1, at: 4.325)
        slide.said(bar(5, of: 20), at: 4.375)
        #expect(slide.step(at: 4.44) == .read)
        slide.said(bar(5, of: 20), at: 4.44)
        #expect(slide.step(at: 4.44) == .step(1))
        slide.stepped(1, at: 4.445)
        slide.said(bar(10, of: 20), at: 4.495)
        #expect(slide.step(at: 4.56) == .wait(nil))
        #expect(slide.playhead(at: 4.56)?.place(at: 4.56) == 10)
    }

    /// A bar that answered a moment before a step went out is taken at its word for where the video was, and
    /// that moment is told from when the step went out. The time that a late question took after the step is no
    /// part of it.
    @Test func whenAStepWentOutIsNotPutOffByALateQuestion() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(playing(100)), at: 0)
        _ = slide.moved(by: 0.01, to: 112 / 634, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.said(playing(110), at: 0.065)
        // 0.4 s on the finger points at 116 s, and a step goes out. The first question after it comes back empty
        // and late, a quarter of a second on, and the bar answers at the second.
        _ = slide.moved(by: 0.01, to: 116 / 634, at: 0.465)
        #expect(slide.step(at: 0.465) == .read)
        slide.said(playing(110), at: 0.465)
        #expect(slide.step(at: 0.465) == .step(1))
        slide.stepped(1, at: 0.47)
        slide.keptWaiting(for: 0.25)
        slide.said(playing(120), at: 0.73)
        // 4 s past the place, from 6 s before it by the bar's word. It is left there.
        #expect(slide.step(at: 0.8) == .wait(nil))
    }

    /// A step back that the bar answers from further on has not shown how far a step goes, though a video can
    /// have played that far in the time. The answer went the other way than the step.
    @Test func nothingIsLearntFromAStepBackThatIsAnsweredFromFurtherOn() throws {
        // Steps back from 100 s. The first is answered from 95 s, and the next two each from 1.75 s further on.
        let outcome = try rests(at: 60, from: 100, over: [95, 96.75, 98.5])
        #expect(outcome.sent == [-1, -1, -1])
        #expect(outcome.slide.stride == nil)
    }

    /// How far a step goes is measured only where the bar answered it within 0.6 s of its answer before. Over a
    /// longer time nobody knows how far the video played by itself.
    @Test func aStepIsMeasuredOnlyWithinSixTenthsOfASecondOfTheAnswerBefore() throws {
        for (rest, stride) in [(0.59, 5.0 as Double?), (0.61, nil)] {
            var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
            slide.found(try #require(bar(100)), at: 0)
            _ = slide.moved(by: 0.01, to: 300 / 634, at: 0.01)
            #expect(slide.step(at: 0.01) == .step(1))
            slide.stepped(1, at: 0.015)
            slide.said(bar(105), at: 0.065)
            #expect(slide.step(at: 0.13) == .read)
            slide.said(bar(105), at: 0.13)
            #expect(slide.step(at: 0.13) == .step(1))
            slide.stepped(1, at: 0.135)
            slide.said(bar(110), at: 0.185)
            // The next step goes out 0.4 s on, and its answer comes so long after the answer before.
            #expect(slide.step(at: 0.585) == .read)
            slide.said(bar(110), at: 0.585)
            #expect(slide.step(at: 0.585) == .step(1))
            slide.stepped(1, at: 0.59)
            slide.said(bar(115), at: 0.185 + rest)
            #expect(slide.stride == stride, "\(rest)")
        }
    }

    /// Over a video that plays, a bar is taken at its word for where the video was before a step only if it had
    /// answered within 0.6 s of that step going out. One that has said nothing for longer may be behind its video.
    @Test func aBarOverAVideoThatPlaysIsTakenAtItsWordForSixTenthsOfASecond() throws {
        func playing(_ position: Double) -> PlayerReading? { PlayerReading(position: position, length: 634, isPlaying: true) }
        for (rest, next) in [(0.59, SteppedSlide.Step.wait(nil)), (0.61, .read)] {
            var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
            slide.found(try #require(playing(100)), at: 0)
            _ = slide.moved(by: 0.01, to: 112 / 634, at: 0.01)
            #expect(slide.step(at: 0.01) == .step(1))
            slide.stepped(1, at: 0.015)
            // A step goes 10 s here.
            slide.said(playing(110), at: 0.065)
            // The finger points at 116 s, and the next step goes out so long after that answer.
            let out = 0.065 + rest
            _ = slide.moved(by: 0.01, to: 116 / 634, at: out - 0.005)
            #expect(slide.step(at: out - 0.005) == .read)
            slide.said(playing(110), at: out - 0.005)
            #expect(slide.step(at: out - 0.005) == .step(1))
            slide.stepped(1, at: out)
            slide.said(playing(120), at: out + 0.05)
            // 4 s past the place. By the bar's word the video was 6 s before it, and is left where it is. As one
            // that was a step of 5 s before where it is now, it was 1 s before the place, and is taken back.
            #expect(slide.step(at: out + 0.12) == next, "\(rest)")
        }
    }

    /// One step can have led from what the bar said to what it says now if that is no further than 21.5 s: a step
    /// of 5 s at four times the speed, and the second and a half that a bar may be off. From further back no
    /// step leads here, and the bar was behind its video.
    @Test func aBarIsTakenAtItsWordOnlyAsFarAsOneStepCanHaveLed() throws {
        for (answer, next) in [(121.0, SteppedSlide.Step.wait(nil)), (122.0, .read)] {
            var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
            slide.found(try #require(bar(90)), at: 0)
            _ = slide.moved(by: 0.01, to: 112 / 634, at: 0.01)
            #expect(slide.step(at: 0.01) == .step(1))
            slide.stepped(1, at: 0.015)
            slide.said(bar(100), at: 0.065)
            #expect(slide.step(at: 0.13) == .read)
            slide.said(bar(100), at: 0.13)
            #expect(slide.step(at: 0.13) == .step(1))
            slide.stepped(1, at: 0.135)
            // By the bar's word the video was 12 s before the place, which is further than it is past it now. As
            // one that was 5 s before where it is now, it was nearer, and a step back goes out.
            slide.said(bar(answer), at: 0.185)
            #expect(slide.step(at: 0.25) == next, "\(answer)")
        }
    }

    /// While a step is read back and nobody knows how far one goes, a bar that is found again is the same bar up
    /// to 20 s from where it stood, the way the step went: a step of 5 s at four times the speed. With the second
    /// and a half that a bar may be off, that is up to 21 s, and at 22 s it is another.
    @Test func aBarFoundAgainIsTheSameBarAsFarAsAStepGoesAtTheFastest() throws {
        for (aim, count, same, other) in [(330.0, 1, 321.0, 322.0), (270.0, -1, 279.0, 278.0)] {
            var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
            slide.found(try #require(bar(300)), at: 0)
            _ = slide.moved(by: 0.01, to: aim / 634, at: 0.01)
            slide.said(bar(300), at: 0.01)
            #expect(slide.step(at: 0.01) == .step(count))
            slide.stepped(count, at: 0.015)
            var further = slide
            #expect(!slide.turned(to: try #require(bar(same)), at: 0.03), "\(same)")
            #expect(further.turned(to: try #require(bar(other)), at: 0.03), "\(other)")
        }
    }

    /// What is let go is not owed again when the bar answers a step that was still on its way: the place the
    /// finger pointed at went with it.
    @Test func whatIsLetGoIsNotOwedAgainOnceTheBarAnswers() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
        slide.found(try #require(bar(100)), at: 0)
        _ = slide.moved(by: 0.01, to: 0.8, at: 0.01)
        #expect(slide.step(at: 0.01) == .step(1))
        slide.stepped(1, at: 0.015)
        slide.letGo()
        slide.said(bar(105), at: 0.065)
        #expect(slide.playhead(at: 0.065)?.place(at: 0.065) == 105)
        #expect(slide.step(at: 0.2) == .wait(nil))
    }

    /// A bar that is late to say where a step took the video may say it only once the next step has gone out. What
    /// it says then is one step's worth, and two have gone out: steps that were not each answered by itself teach
    /// nothing about how far one goes.
    @Test func anAnswerThatCameLateTeachesNoStride() throws {
        for known in [false, true] {
            var slide = SteppedSlide(edgeMM: 100, mode: .absolute, sensitivity: 1, at: 0)
            let length = 7200.0
            slide.found(try #require(bar(100, of: length)), at: 0)
            _ = slide.moved(by: 0.01, to: 0.9, at: 0.01)
            var time = 0.01, shows = 100.0
            /// Whether one step is asked for that is read back, once the bar has said what it shows now.
            func oneStepIsDue() -> Bool {
                if slide.step(at: time) == .read { slide.said(bar(shows, of: length), at: time) }
                return slide.step(at: time) == .step(1)
            }
            // Steps of 10 s that are each answered: one, or enough to know how far they go.
            for _ in 0..<(known ? 3 : 1) {
                #expect(oneStepIsDue(), "known \(known)")
                time += 0.005; slide.stepped(1, at: time)
                shows += 10
                time += 0.05; slide.said(bar(shows, of: length), at: time); time += 0.06
            }
            #expect(slide.stride == (known ? 10 : nil))
            // After a rest, one that the bar does not answer in time.
            time += 0.4
            #expect(oneStepIsDue(), "known \(known)")
            time += 0.005; slide.stepped(1, at: time)
            // The next goes out, and only then does the bar say where the one before it took the video.
            time += 0.41
            #expect(oneStepIsDue(), "known \(known)")
            time += 0.005; slide.stepped(1, at: time)
            shows += 10
            time += 0.05; slide.said(bar(shows, of: length), at: time)
            #expect(slide.stride == (known ? 10 : nil), "known \(known)")
        }
    }

    /// Something else may move the video while the finger rests: a click on the page's own bar, a chapter, an
    /// advertisement that is skipped. The bar is asked before the next step and says so. What it told of before the
    /// step is not what the step did, and the step is no throw for it.
    @Test func aJumpThatTheBarToldOfBeforeAStepWasNotThatSteps() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .relative, sensitivity: 1, at: 0)
        slide.found(try #require(bar(100)), at: 0)
        _ = slide.moved(by: 0.06, to: 0.3, at: 0.3)
        slide.said(bar(100), at: 0.3)
        #expect(slide.step(at: 0.3) == .step(1))
        slide.stepped(1, at: 0.305)
        slide.said(bar(105), at: 0.35)
        // Somebody clicks at 400 s. The finger, which has rested, goes on 10 mm two seconds later.
        _ = slide.moved(by: 0.10, to: 0.4, at: 2.8)
        #expect(slide.step(at: 2.8) == .read)
        slide.said(bar(402), at: 2.8)
        #expect(slide.step(at: 2.8) == .step(1))
        slide.stepped(1, at: 2.805)
        slide.said(bar(407), at: 2.85)
        #expect(!slide.isWild)
        #expect(slide.playhead(at: 2.85)?.place(at: 2.85) == 407)
        // That step came long after the bar had last answered one, so nothing is learnt from it either.
        #expect(slide.stride == nil)
    }

    /// The bar counts in whole seconds, so a video may be most of a second further on than its bar says. One that
    /// was in its last second, and is at its start a moment later, has begun again and was not thrown there.
    @Test func aVideoThatBeginsAgainFromItsLastSecondWasNotThrown() {
        var thrown: [String] = []
        for tenth in stride(from: 6280.0, through: 6295, by: 0.5) {
            var page = Page(video: tenth / 10, bar: 100)
            (page.isPlaying, page.repeats) = (true, true)
            if run(Finger(moves: [(0.008, 1, 0.5)], liftedAt: 3), over: page, mode: .absolute).slide.isWild { thrown.append("\(tenth / 10)") }
            for turn in [0.05, 0.1, 0.15, 0.2] {
                var page = Page(video: tenth / 10, bar: 100)
                (page.isPlaying, page.repeats) = (true, true)
                if run(Finger.slides(6, at: 100).then(.slides(-12, at: 100), after: turn), over: page).slide.isWild { thrown.append("\(tenth / 10), back after \(turn)") }
            }
        }
        #expect(thrown.isEmpty, "taken for thrown from \(thrown)")
    }

    /// A slide may end before its steps are all made: its app goes behind another, or its page is too slow. What is
    /// still owed then is let go, and the meter is left where the steps got to.
    @Test func whatIsStillOwedCanBeLetGo() throws {
        var slide = SteppedSlide(edgeMM: 100, mode: .relative, sensitivity: 1, at: 0)
        slide.found(try #require(bar(100)), at: 0)
        _ = slide.moved(by: 0.6, to: 0.8, at: 0.3)
        slide.said(bar(100), at: 0.3)
        #expect(slide.step(at: 0.3) == .step(1))
        slide.stepped(1, at: 0.3)
        slide.said(bar(105), at: 0.35)
        #expect((slide.playhead(at: 0.35)?.place(at: 0.35) ?? 0) > 110)
        slide.letGo()
        #expect(slide.playhead(at: 0.35)?.place(at: 0.35) == 105)
        #expect(slide.step(at: 0.46) == .wait(nil))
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
        // Ten minutes, as the pages say.
        #expect(memory.isDeaf(7, at: 200 + 599))
        #expect(!memory.isDeaf(7, at: 200 + 601))
        memory.gaveUp(on: 120, in: 7, neverAnsweredAt: 1000)
        #expect(memory.isDeaf(7, at: 1000 + 599))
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
        // However many more of its bars do not answer after that.
        memory.gaveUp(on: 90, in: 7, neverAnsweredAt: 400)
        #expect(!memory.isDeaf(7, at: 401))
        // A bar that threw its video is no sign of a browser that takes no steps.
        var wild = BarMemory()
        wild.gaveUp(on: 634, in: 7)
        wild.gaveUp(on: 300, in: 7)
        #expect(!wild.isDeaf(7, at: 0))
    }

    /// A page that is busy after every step ends every slide over its video after one, and no key is pressed for
    /// it. After two such slides in a row its bar is left to the keys.
    @Test func aBarWhosePageWasTooSlowTwiceRunningIsNoUse() {
        var memory = BarMemory()
        memory.wasSlow(on: 634, in: 7)
        #expect(!memory.isUseless(634, in: 7))
        memory.wasSlow(on: 634, in: 7)
        #expect(memory.isUseless(634, in: 7))
        // That says nothing about its browser, with two such bars either: they took steps, slowly.
        memory.wasSlow(on: 300, in: 7)
        memory.wasSlow(on: 300, in: 7)
        #expect(memory.isUseless(300, in: 7))
        #expect(!memory.isDeaf(7, at: 1))
        // A slide in between that came to its end, and the count begins again.
        memory = BarMemory()
        memory.wasSlow(on: 634, in: 7)
        memory.keptUp(on: 634, in: 7)
        memory.wasSlow(on: 634, in: 7)
        #expect(!memory.isUseless(634, in: 7))
        // That is one bar's count and no other's: this one was too slow before and after.
        memory = BarMemory()
        memory.wasSlow(on: 634, in: 7)
        memory.wasSlow(on: 300, in: 7)
        memory.keptUp(on: 634, in: 7)
        memory.wasSlow(on: 300, in: 7)
        #expect(memory.isUseless(300, in: 7))
        memory = BarMemory()
        memory.wasSlow(on: 634, in: 7)
        // Another video is another bar, and so is one in another process.
        memory.wasSlow(on: 300, in: 7)
        memory.wasSlow(on: 634, in: 8)
        #expect(!memory.isUseless(300, in: 7))
        #expect(!memory.isUseless(634, in: 8))
        memory.wasSlow(on: 635, in: 7)
        #expect(memory.isUseless(634, in: 7))
        // And of these no more are kept than of the others.
        memory = BarMemory()
        for length in 0..<40 { memory.wasSlow(on: Double(1000 + 10 * length), in: 7) }
        memory.wasSlow(on: 1000, in: 7)
        #expect(!memory.isUseless(1000, in: 7))
        memory.wasSlow(on: 1390, in: 7)
        #expect(memory.isUseless(1390, in: 7))
    }

    @Test func itDoesNotGrowWithoutEnd() {
        var memory = BarMemory()
        for length in 1...100 { memory.gaveUp(on: Double(length) * 10, in: 7) }
        #expect(!memory.isUseless(10, in: 7))
        #expect(memory.isUseless(1000, in: 7))
    }
}
