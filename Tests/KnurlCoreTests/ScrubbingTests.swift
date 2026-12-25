import Foundation
import Testing
@testable import KnurlCore

private func player(_ id: String) throws -> Player { try #require(Player.all.first { $0.id == id }) }

private func reading(_ position: Double, of length: Double, playing: Bool = true) throws -> PlayerReading {
    try #require(PlayerReading(position: position, length: length, isPlaying: playing))
}

// MARK: The table

@Suite struct ThePlayers {
    @Test func eachIsInTheTableOnce() {
        #expect(Player.all.map(\.id) == ["com.apple.Music", "com.spotify.client", "com.apple.TV",
                                         "com.apple.QuickTimePlayerX", "org.videolan.vlc"])
    }

    @Test func everyCodeIsFourPlainCharacters() {
        for player in Player.all {
            for code in [player.position.code, player.length.code, player.playing.code] {
                #expect(code.utf8.count == 4)
                #expect(code.utf8.allSatisfy { $0 > 0x20 && $0 < 0x7F })
            }
        }
    }

    @Test func nobodyIsToldMoreOftenThanAHandCanUse() {
        for player in Player.all { #expect((0.05...0.5).contains(player.interval)) }
    }

    /// What docs/how-it-works.md says: music four times a second, a picture ten times.
    @Test func howOftenEachIsTold() {
        #expect(Player.all.map(\.interval) == [0.25, 0.25, 0.25, 0.1, 0.1])
    }

    /// The self-test reads the other rows again from the dictionaries of the players on the Mac it runs on, and this
    /// one from none: VLC 3.0 keeps an older kind. These are the words of its vlc.scriptSuite.
    @Test func whatVLCIsAskedIsWhatItsSourceSays() throws {
        let vlc = try player("org.videolan.vlc")
        #expect([vlc.position, vlc.length, vlc.playing].map(\.code) == ["AACT", "AADU", "AAPL"])
        #expect([vlc.position, vlc.length, vlc.playing].map(\.kind) == [.integer, .integer, .boolean])
        #expect([vlc.position, vlc.length, vlc.playing].allSatisfy { $0.owner == .app })
    }

    @Test func onlySpotifyIsInDoubtAboutItsUnit() {
        #expect(Player.all.filter(\.lengthMayBeMilliseconds).map(\.id) == ["com.spotify.client"])
    }

    /// The word of Music, Spotify and TV for playing. Paused is `kPSp`.
    @Test func theWordForPlaying() { #expect(Player.playingState == "kPSP") }
}

// MARK: What a player answers

@Suite struct APlayersAnswer {
    @Test func aTrackIsReadInSeconds() throws {
        let song = try reading(42.5, of: 185)
        #expect(song.position == 42.5)
        #expect(song.length == 185)
        #expect(song.isPlaying)
        let paused = try reading(42.5, of: 185, playing: false)
        #expect(!paused.isPlaying)
    }

    /// Spotify's dictionary says seconds and people report milliseconds. Either is read as the same song.
    @Test func aLengthInMillisecondsIsReadAsTheSameSong() {
        for length in [185.04, 185_040] {
            let song = PlayerReading(position: 42.5, length: length, isPlaying: true, mayBeMilliseconds: true)
            #expect(song?.length == 185.04)
        }
        // The longest song, a one-second jingle, and a podcast of three hours.
        #expect(PlayerReading(position: 0, length: 9_999, isPlaying: true, mayBeMilliseconds: true)?.length == 9_999)
        #expect(PlayerReading(position: 0, length: 10_000, isPlaying: true, mayBeMilliseconds: true)?.length == 10)
        #expect(PlayerReading(position: 0, length: 10_800_000, isPlaying: true, mayBeMilliseconds: true)?.length == 10_800)
    }

    /// The position is in seconds, so a playhead past the end says which unit the length was in.
    @Test func aPlayheadPastTheEndSaysThatTheLengthWasInSeconds() {
        #expect(PlayerReading(position: 600, length: 10_800, isPlaying: true, mayBeMilliseconds: true)?.length == 10_800)
    }

    @Test func onlyAPlayerInDoubtIsReadInMilliseconds() {
        #expect(PlayerReading(position: 0, length: 14_400, isPlaying: true)?.length == 14_400)
    }

    @Test func nothingLoadedAndNoLengthAreNothingToScrub() {
        #expect(PlayerReading(position: 0, length: 0, isPlaying: true) == nil)    // a radio station
        #expect(PlayerReading(position: -1, length: 185, isPlaying: false) == nil) // VLC with nothing loaded
        #expect(PlayerReading(position: 12, length: -1, isPlaying: true) == nil)
        #expect(PlayerReading(position: .nan, length: 185, isPlaying: true) == nil)
        #expect(PlayerReading(position: 12, length: .infinity, isPlaying: true) == nil)
    }

    /// Eleven days are longer than anything anybody plays. A number that says more is not a length.
    @Test func aLengthThatNothingHasIsNoLength() {
        #expect(PlayerReading(position: 0, length: 1_000_000, isPlaying: true)?.length == 1_000_000)
        #expect(PlayerReading(position: 0, length: 1_000_001, isPlaying: true) == nil)
        for absurd in [1e19, .greatestFiniteMagnitude] {
            #expect(PlayerReading(position: 0, length: absurd, isPlaying: true) == nil)
            #expect(PlayerReading(position: 0, length: absurd, isPlaying: true, mayBeMilliseconds: true) == nil)
        }
        // Eleven days in milliseconds, for a player in doubt.
        #expect(PlayerReading(position: 0, length: 1e9, isPlaying: true, mayBeMilliseconds: true)?.length == 1_000_000)
    }

    /// A playhead a moment past the end is a rounding. One far past it means that the numbers are not what the
    /// table takes them for, and sending the player anywhere on their word would throw the user out of the track.
    @Test func anotherTrackIsToldByItsLength() throws {
        let song = try reading(178, of: 185.04)
        for same in [185.04, 184.5, 185] { #expect(!song.isOfAnotherTrack(same)) }
        for other in [3, 95, 183.9, 186.1, 240, 7200] { #expect(song.isOfAnotherTrack(other)) }
        // Spotify, whichever unit it means.
        #expect(!song.isOfAnotherTrack(185_040, mayBeMilliseconds: true))
        #expect(!song.isOfAnotherTrack(185, mayBeMilliseconds: true))
        #expect(song.isOfAnotherTrack(95_000, mayBeMilliseconds: true))
        #expect(song.isOfAnotherTrack(240, mayBeMilliseconds: true))
        // What has no length is not this song: a radio station, or whatever stands between two songs.
        for nothing in [0, -1, .nan, .infinity] as [Double] {
            #expect(song.isOfAnotherTrack(nothing))
            #expect(song.isOfAnotherTrack(nothing, mayBeMilliseconds: true))
        }
        #expect(try reading(0.2, of: 0.5).isOfAnotherTrack(0))
    }

    @Test func numbersThatDoNotFitTogetherAreRefused() {
        #expect(PlayerReading(position: 185.4, length: 185, isPlaying: true)?.position == 185)
        #expect(PlayerReading(position: 42_500, length: 185, isPlaying: true) == nil)
        #expect(PlayerReading(position: 42_500, length: 185_040, isPlaying: true, mayBeMilliseconds: true)?.length == 185_040)
    }
}

// MARK: What a slide scrubs

@Suite struct WhatASlideScrubs {
    private let music: Player, spotify: Player, quickTime: Player
    private let playing: PlayerReading, paused: PlayerReading

    init() throws {
        music = try player("com.apple.Music")
        spotify = try player("com.spotify.client")
        quickTime = try player("com.apple.QuickTimePlayerX")
        playing = try reading(10, of: 100)
        paused = try reading(20, of: 100, playing: false)
    }

    private func scene(pinned: Player? = nil, front: Player? = nil, running: [Player], sounding: [Player] = []) -> ScrubScene {
        ScrubScene(pinned: pinned?.id, front: front?.id ?? "com.apple.Notes", running: Set(running.map(\.id)), sounding: Set(sounding.map(\.id)))
    }

    /// Who was asked, in order, and what came of it. A player with no answer here says that nothing is loaded.
    private func choose(_ scene: ScrubScene, _ answers: [(Player, PlayerAnswer)] = []) -> (choice: ScrubChoice, asked: [Player]) {
        var asked: [Player] = []
        let choice = scene.choose { player in
            asked.append(player)
            return answers.first { $0.0 == player }?.1 ?? .nothingLoaded
        }
        return (choice, asked)
    }

    @Test func thePinnedPlayerIsTheOnlyOneAsked() {
        let scene = scene(pinned: spotify, front: quickTime, running: [music, spotify, quickTime], sounding: [music])
        let (choice, asked) = choose(scene, [(spotify, .reading(paused)), (music, .reading(playing)), (quickTime, .reading(playing))])
        #expect(choice == .scrub(spotify, paused))
        #expect(asked == [spotify])
    }

    @Test func aPinnedPlayerThatIsNotOpenIsNamedAndNobodyIsAsked() {
        let (choice, asked) = choose(scene(pinned: spotify, running: [music], sounding: [music]))
        #expect(choice == .notOpen(spotify))
        #expect(asked.isEmpty)
    }

    @Test func aPinnedPlayerThatMayNotBeControlledIsNamed() {
        let scene = scene(pinned: spotify, running: [music, spotify])
        #expect(choose(scene, [(spotify, .notAllowed), (music, .reading(playing))]).choice == .notConnected(spotify))
        #expect(choose(scene).choice == .nothing)
        #expect(choose(scene, [(spotify, .silent)]).choice == .nothing)
    }

    /// Whoever pinned one wants that one moved, and no other in its place.
    @Test func aPinnedPlayerWithNothingToScrubGivesWayToNobody() {
        let scene = scene(pinned: spotify, front: quickTime, running: [music, spotify, quickTime], sounding: [music])
        for word in [PlayerAnswer.nothingLoaded, .silent, .notAllowed] {
            let (choice, asked) = choose(scene, [(spotify, word), (music, .reading(playing)), (quickTime, .reading(playing))])
            #expect(choice == (word == .notAllowed ? .notConnected(spotify) : .nothing))
            #expect(asked == [spotify])
        }
    }

    @Test func aPinnedPlayerNobodyKnowsIsLikeNone() {
        let scene = ScrubScene(pinned: "com.example.player", front: nil, running: [music.id], sounding: [music.id])
        #expect(choose(scene, [(music, .reading(playing))]).choice == .scrub(music, playing))
    }

    /// The video in front is what the user is looking at, playing or paused, whatever plays behind it.
    @Test func theAppInFrontComesFirst() {
        let scene = scene(front: quickTime, running: [music, quickTime], sounding: [music])
        let (choice, asked) = choose(scene, [(quickTime, .reading(paused)), (music, .reading(playing))])
        #expect(choice == .scrub(quickTime, paused))
        #expect(asked == [quickTime])
    }

    @Test func aPlayerInFrontWithNothingLoadedGivesWayToTheMusicBehind() {
        let scene = scene(front: quickTime, running: [music, quickTime], sounding: [music])
        for front in [PlayerAnswer.nothingLoaded, .notAllowed, .silent] {
            let (choice, asked) = choose(scene, [(quickTime, front), (music, .reading(playing))])
            #expect(choice == .scrub(music, playing))
            #expect(asked == [quickTime, music])
        }
    }

    @Test func behindAnotherAppTheOneMakingSoundIsAskedFirst() {
        let scene = scene(running: [music, spotify], sounding: [spotify])
        let (choice, asked) = choose(scene, [(music, .reading(playing)), (spotify, .reading(playing))])
        #expect(choice == .scrub(spotify, playing))
        #expect(asked == [spotify])
    }

    /// Sound is a hint. Music that plays on a speaker in another room makes none here, and a player that was
    /// paused a moment ago may still count as making some.
    @Test func soundIsAHintAndThePlayersWordCounts() {
        let elsewhere = scene(running: [music, spotify])
        #expect(choose(elsewhere, [(spotify, .reading(playing))]).choice == .scrub(spotify, playing))
        let stale = scene(running: [music, spotify], sounding: [music])
        #expect(choose(stale, [(music, .reading(paused)), (spotify, .reading(playing))]).choice == .scrub(spotify, playing))
    }

    /// Nothing on the screen or in the room would show that it moved.
    @Test func aPausedPlayerBehindAnotherAppIsLeftAlone() {
        #expect(choose(scene(running: [music]), [(music, .reading(paused))]).choice == .nothing)
    }

    @Test func onlyAPlayerThatIsHeardOrInFrontIsWorthNaming() {
        let heard = scene(running: [music, spotify], sounding: [spotify])
        #expect(choose(heard, [(spotify, .notAllowed)]).choice == .notConnected(spotify))
        let front = scene(front: quickTime, running: [quickTime])
        #expect(choose(front, [(quickTime, .notAllowed)]).choice == .notConnected(quickTime))
        #expect(choose(scene(running: [music]), [(music, .notAllowed)]).choice == .nothing)
    }

    /// Of two that may not be controlled the one that would have been first is named.
    @Test func thePlayerThatIsNamedIsTheOneThatWouldHaveMoved() {
        let both = [(quickTime, PlayerAnswer.notAllowed), (music, .notAllowed), (spotify, .notAllowed)]
        #expect(choose(scene(front: quickTime, running: [music, quickTime], sounding: [music]), both).choice == .notConnected(quickTime))
        #expect(choose(scene(running: [music, spotify], sounding: [music, spotify]), both).choice == .notConnected(music))
    }

    @Test func aPlayerThatDoesNotRunIsNeverAsked() {
        let (choice, asked) = choose(scene(front: music, running: [], sounding: [spotify]))
        #expect(choice == .nothing)
        #expect(asked.isEmpty)
    }
}

// MARK: How far

/// A finger that starts and stops gently, in frames 8.2 ms apart, which is what a MacBook Air M4 sends.
private struct Hand {
    var time = 100.0
    static let frame = 0.0082

    /// The place the slide ends at, in seconds, having begun at `start`.
    mutating func slide(_ slide: inout ScrubSlide, mm: Double, in seconds: Double, edge: Double) {
        let frames = max(2, Int((seconds / Self.frame).rounded()))
        var before = 0.0
        for frame in 1...frames {
            let u = Double(frame) / Double(frames)
            let along = mm * (10 * pow(u, 3) - 15 * pow(u, 4) + 6 * pow(u, 5))
            time += Self.frame
            _ = slide.moved(by: (along - before) / edge, to: along / edge, at: time)
            before = along
        }
    }
}

@Suite struct HowFarASlideScrubs {
    /// The usable part of the bottom and the right edge of a MacBook Air (13-inch, M4), in millimetres.
    private let bottom = 103.6, right = 63.0

    private func scrubbed(_ mm: Double, in seconds: Double, of length: Double, edge: Double, sensitivity: Double = 1) throws -> Double {
        var hand = Hand()
        var slide = ScrubSlide(edgeMM: edge, mode: .relative, sensitivity: sensitivity, at: hand.time)
        slide.answered(try reading(0, of: length, playing: false), by: Player.all[0], at: hand.time)
        hand.slide(&slide, mm: mm, in: seconds, edge: edge)
        return try #require(slide.playhead).place(at: hand.time)
    }

    /// The table in docs/how-it-works.md: seconds moved by a nudge, a careful slide, an ordinary one, and the
    /// whole edge slowly and quickly.
    @Test func theTableOnTheRulesPage() throws {
        let slides: [(mm: Double, seconds: Double)] = [(5, 0.4), (20, 1), (32, 0.31), (103.6, 4), (103.6, 0.5)]
        let table: [(length: Double, moves: [Double])] = [
            (180, [2.5, 10, 43, 56, 170]),
            (2400, [2.5, 10, 181, 62, 886]),
            (7200, [2.5, 10, 293, 65, 1520]),
        ]
        for (length, moves) in table {
            for (slide, expected) in zip(slides, moves) {
                let moved = try scrubbed(slide.mm, in: slide.seconds, of: length, edge: bottom)
                #expect(abs(moved - expected) <= max(0.5, expected * 0.06), "\(slide) in \(length) s: \(moved)")
            }
        }
    }

    @Test func aSlowFingerIsAsFineInAFilmAsInASong() throws {
        let song = try scrubbed(20, in: 2, of: 180, edge: bottom), film = try scrubbed(20, in: 2, of: 7200, edge: bottom)
        #expect(abs(song - film) < 0.5)
        #expect(abs(film - 10) < 0.5)
    }

    @Test func aQuickSlideAlongTheWholeEdgeCoversASong() {
        #expect(ScrubFeel.reach(of: 180) == 180)
        #expect(ScrubFeel.reach(of: 400) == 400)
        #expect(ScrubFeel.reach(of: 1600) == 800)
        for edge in [bottom, right] {
            #expect(abs(ScrubFeel.secondsPerMM(at: 250, length: 180, edgeMM: edge) * edge - 180) < 1e-9)
            #expect(abs(ScrubFeel.secondsPerMM(at: 900, length: 180, edgeMM: edge) * edge - 180) < 1e-9)
        }
    }

    @Test func fasterNeverMovesLess() {
        for length in [5.0, 60, 180, 2400, 7200, 36_000] {
            var before = 0.0
            for speed in stride(from: 0.0, through: 600, by: 5) {
                let gain = ScrubFeel.secondsPerMM(at: speed, length: length, edgeMM: bottom)
                #expect(gain >= before)
                before = gain
            }
        }
    }

    /// Half a second a millimetre would run a ten-second clip from end to end in a fifth of the edge.
    @Test func aShortClipNeedsTheWholeEdge() {
        for speed in [0.0, 100, 900] {
            #expect(abs(ScrubFeel.secondsPerMM(at: speed, length: 10, edgeMM: bottom) * bottom - 10) < 1e-9)
        }
    }

    @Test func sensitivityMultipliesIt() throws {
        let once = try scrubbed(20, in: 1, of: 7200, edge: bottom)
        let thrice = try scrubbed(20, in: 1, of: 7200, edge: bottom, sensitivity: 3)
        let quarter = try scrubbed(20, in: 1, of: 7200, edge: bottom, sensitivity: 0.25)
        #expect(abs(thrice - 3 * once) < 0.01)
        #expect(abs(quarter - once / 4) < 0.01)
    }

    @Test func thePlaceOnTheEdgeIsThePlaceInTheTrackInAbsoluteMode() throws {
        var slide = ScrubSlide(edgeMM: bottom, mode: .absolute, sensitivity: 3, at: 0)
        slide.answered(try reading(12, of: 7200, playing: false), by: Player.all[0], at: 0)
        #expect(slide.playhead?.place(at: 0) == 12) // nothing jumps before the finger has moved
        _ = slide.moved(by: 0.01, to: 0.5, at: 0.1)
        #expect(slide.playhead?.place(at: 0.1) == 3600)
        _ = slide.moved(by: -0.25, to: 0.25, at: 0.2)
        #expect(slide.playhead?.place(at: 0.2) == 1800)
    }

    /// A finger that rested on the pad wandered up to half a millimetre in the touches saved on 19 December 2026.
    @Test func aFingerThatRestsMovesNothing() throws {
        var slide = ScrubSlide(edgeMM: bottom, mode: .relative, sensitivity: 1, at: 0)
        slide.answered(try reading(60, of: 180, playing: false), by: Player.all[0], at: 0)
        var at = 0.0, time = 0.0
        for step in 0..<600 {
            let to = 0.24 * sin(Double(step) / 9)
            time += Hand.frame
            _ = slide.moved(by: (to - at) / bottom, to: 0.5 + to / bottom, at: time)
            at = to
            #expect(slide.step(at: time) == .wait(nil))
        }
        #expect(slide.playhead?.place(at: time) == 60)
    }

    /// To either side, and all the way: half a millimetre is nothing, and a hair more is a move.
    @Test func halfAMillimetreIsNoMove() throws {
        for way in [1.0, -1] {
            var slide = ScrubSlide(edgeMM: bottom, mode: .relative, sensitivity: 1, at: 0)
            slide.answered(try reading(60, of: 180, playing: false), by: Player.all[0], at: 0)
            _ = slide.moved(by: way * 0.499 / bottom, to: 0.5, at: 1)
            #expect(slide.playhead?.place(at: 1) == 60)
            _ = slide.moved(by: way * 0.002 / bottom, to: 0.5, at: 2)
            #expect(abs((slide.playhead?.place(at: 2) ?? 0) - (60 + way * 0.2505)) < 0.001)
        }
    }

    /// Half a millimetre at a time adds up: a finger that creeps gets there all the same.
    @Test func nothingIsLostOnASlowFinger() throws {
        var slide = ScrubSlide(edgeMM: bottom, mode: .relative, sensitivity: 1, at: 0)
        slide.answered(try reading(0, of: 180, playing: false), by: Player.all[0], at: 0)
        for step in 1...1000 { _ = slide.moved(by: 0.02 / bottom, to: 0, at: Double(step) * Hand.frame) }
        let place = try #require(slide.playhead).place(at: 9)
        #expect(abs(place - 10) <= 0.25)
    }

    @Test func aFlickAfterARestStartsSlowly() {
        var speed = SlideSpeed(at: 0)
        #expect(speed.moved(to: 1, at: 0.01) == 100)
        // Two seconds without a sign of movement, then a frame of 2 mm: that is not yet a fast finger.
        #expect(speed.moved(to: 3, at: 2.01) < 2)
        var time = 2.01, along = 3.0
        var last = 0.0
        for _ in 0..<12 {
            time += 0.01
            along += 2
            last = speed.moved(to: along, at: time)
        }
        #expect(abs(last - 200) < 1)
        #expect(abs(speed.moved(to: along - 12, at: time + 0.06) - 200) < 1) // backwards is as fast
    }

    /// Frames come unevenly, and a finger's reading jumps about. One frame alone would say 100 and 300 in turn.
    @Test func speedIsTakenOverSeveralFrames() {
        var speed = SlideSpeed(at: 0)
        var time = 0.0, along = 0.0
        for frame in 1...40 {
            time += 0.01
            along += frame.isMultiple(of: 2) ? 3 : 1
            let read = speed.moved(to: along, at: time)
            if frame > 10 { #expect(abs(read - 200) < 25) }
        }
    }
}

// MARK: The playhead

@Suite struct ThePlayheadUnderAFinger {
    private func playhead(_ position: Double, of length: Double, playing: Bool = true, earliest: Double = 0) throws -> Playhead {
        Playhead(try reading(position, of: length, playing: playing), earliest: earliest, at: 100)
    }

    @Test func aTrackThatPlaysRunsOnUnderTheFinger() throws {
        var head = try playhead(60, of: 180)
        #expect(head.place(at: 102) == 62)
        #expect(head.move(by: 10, at: 102) == 0)
        #expect(head.place(at: 102) == 72)
        #expect(head.place(at: 105) == 75)
        let paused = try playhead(60, of: 180, playing: false)
        #expect(paused.place(at: 105) == 60)
    }

    @Test func itNeverGoesBeforeTheStart() throws {
        var head = try playhead(5, of: 180, playing: false)
        #expect(head.move(by: -8, at: 100) == -3)
        #expect(head.place(at: 100) == 0)
        #expect(head.share(at: 100) == 0)
        // VLC takes no order to go to 0.
        var vlc = try playhead(5, of: 180, playing: false, earliest: 1)
        #expect(vlc.move(by: -8, at: 100) == -4)
        #expect(vlc.place(at: 100) == 1)
        #expect(vlc.share(at: 100) == 0)
        // Nor does a slide back move one forward that is still nearer the start than that.
        var fresh = try playhead(0, of: 180, playing: false, earliest: 1)
        #expect(fresh.move(by: -3, at: 100) == -3)
        #expect(fresh.place(at: 100) == 0)
    }

    /// At the very end a player goes on to the next track, and there is no sliding back from there.
    @Test func itStopsShortOfTheEnd() throws {
        var head = try playhead(170, of: 180, playing: false)
        #expect(head.move(by: 30, at: 100) == 22)
        #expect(head.place(at: 100) == 178)
        #expect(head.share(at: 100) == 1)
        var clip = try playhead(1, of: 5, playing: false)
        #expect(clip.move(by: 30, at: 100) == 26.5)
        #expect(clip.place(at: 100) == 4.5)
    }

    /// Somebody who slides on in the last second of a track is not thrown back by it.
    @Test func aForwardSlideNeverGoesBack() throws {
        var head = try playhead(179, of: 180, playing: false)
        #expect(head.move(by: 5, at: 100) == 5)
        #expect(head.place(at: 100) == 179)
        #expect(head.move(by: -4, at: 100) == 0)
        #expect(head.place(at: 100) == 175)
        head.put(at: 500, at: 100)
        #expect(head.place(at: 100) == 178)
        head.put(at: -3, at: 100)
        #expect(head.place(at: 100) == 0)
    }

    @Test func itKnowsWhenTheTrackHasRunOut() throws {
        let head = try playhead(170, of: 180)
        #expect(!head.hasRunOut(at: 109.9))
        #expect(head.hasRunOut(at: 110))
        #expect(head.place(at: 200) == 180)
        let paused = try playhead(180, of: 180, playing: false)
        #expect(!paused.hasRunOut(at: 1000))
    }

    @Test func timesReadLikeAPlayersOwn() {
        let times: [(Double, String)] = [(0, "0:00"), (9.99, "0:09"), (42, "0:42"), (60, "1:00"), (725, "12:05"),
                                         (3599.9, "59:59"), (3600, "1:00:00"), (5025, "1:23:45"), (36_061, "10:01:01"), (-3, "0:00")]
        for (seconds, text) in times { #expect(Playhead.text(seconds) == text) }
    }

    /// Whatever it is given. The meter shows it in the app itself, and a number too large would end the app.
    @Test func noTimeIsTooLongToRead() {
        for absurd in [1e19, .greatestFiniteMagnitude, .infinity] { #expect(Playhead.text(absurd) == "277:46:40") }
        #expect(Playhead.text(.nan) == "0:00")
        #expect(Playhead.text(-.infinity) == "0:00")
    }
}

// MARK: When the player is told

@Suite struct WhenThePlayerIsTold {
    private let bottom = 103.6

    private func slide(_ id: String = "com.apple.Music", from place: Double = 60, of length: Double = 180, playing: Bool = false) throws -> ScrubSlide {
        var slide = ScrubSlide(edgeMM: bottom, mode: .relative, sensitivity: 1, at: 0)
        slide.answered(try reading(place, of: length, playing: playing), by: try player(id), at: 0)
        return slide
    }

    /// Ten millimetres, slowly: five seconds of track.
    private func nudge(_ slide: inout ScrubSlide, at time: Double) { _ = slide.moved(by: 10 / bottom, to: 0.5, at: time) }

    @Test func aFingerThatHasNotMovedSendsNothing() throws {
        var slide = try slide()
        #expect(slide.step(at: 1) == .wait(nil))
        slide.lifted(at: 2)
        #expect(slide.step(at: 2) == .over)
    }

    @Test func theFirstMoveGoesOutAtOnceAndTheNextWaits() throws {
        var slide = try slide()
        let interval = try player("com.apple.Music").interval
        nudge(&slide, at: 1)
        #expect(slide.step(at: 1) == .send(65))
        #expect(slide.step(at: 1.01) == .wait(nil))
        nudge(&slide, at: 1.1)
        guard case let .wait(wait?) = slide.step(at: 1.1) else { Issue.record("sent too soon"); return }
        #expect(abs(wait - (interval - 0.1)) < 1e-9)
        nudge(&slide, at: 2)
        guard case let .send(place) = slide.step(at: 2) else { Issue.record("not sent"); return }
        #expect(place > 70) // both of them at once, and only the newest place
        #expect(slide.step(at: 9) == .wait(nil))
    }

    @Test func theLastPlaceOfASlideAlwaysArrivesAndWaitsForNoClock() throws {
        var slide = try slide()
        nudge(&slide, at: 1)
        #expect(slide.step(at: 1) == .send(65))
        _ = slide.moved(by: -20 / bottom, to: 0.5, at: 2)
        #expect(slide.step(at: 1.05) != .over)
        slide.lifted(at: 1.06)
        #expect(slide.step(at: 1.06) == .send(55))
        #expect(slide.step(at: 1.07) == .over)
    }

    /// A track that plays has gone on since the last message. Sending the same place again would jump it back.
    @Test func liftingAFingerThatRestedSendsNothing() throws {
        var slide = try slide(playing: true)
        nudge(&slide, at: 1)
        #expect(slide.step(at: 1) == .send(66))
        slide.lifted(at: 6)
        #expect(slide.step(at: 6) == .over)
    }

    @Test func aPlaceIsWorkedOutWhenItIsSent() throws {
        var slide = try slide(playing: true)
        nudge(&slide, at: 1)
        #expect(slide.step(at: 1.5) == .send(66.5))
    }

    /// A quick flick can be over before the player has answered where it is.
    @Test func whatTheFingerDidBeforeTheAnswerCounts() throws {
        var early = ScrubSlide(edgeMM: bottom, mode: .relative, sensitivity: 1, at: 0)
        for step in 1...20 { _ = early.moved(by: 1 / bottom, to: 0.5, at: Double(step) * 0.05) }
        #expect(early.playhead == nil)
        early.lifted(at: 1)
        early.answered(try reading(60, of: 180, playing: false), by: try player("com.apple.Music"), at: 1.2)
        #expect(early.step(at: 1.2) == .send(70))
        #expect(early.step(at: 1.3) == .over)

        var absolute = ScrubSlide(edgeMM: bottom, mode: .absolute, sensitivity: 1, at: 0)
        _ = absolute.moved(by: 0.1, to: 0.4, at: 0.1)
        _ = absolute.moved(by: 0.1, to: 0.5, at: 0.2)
        absolute.answered(try reading(60, of: 180, playing: false), by: try player("com.apple.Music"), at: 0.3)
        #expect(absolute.step(at: 0.3) == .send(90))
    }

    /// The next track has begun by then, and a place in this one means nothing there.
    /// The player was slow, or an earlier slide was still waiting for it. By now the finger is somewhere else.
    @Test func anAnswerLongAfterTheFingerHasLiftedMovesNothing() throws {
        let music = try player("com.apple.Music"), song = try reading(60, of: 180)
        for (answered, counts) in [(0.4, true), (1.1, true), (1.3, false), (5, false)] {
            var flick = ScrubSlide(edgeMM: bottom, mode: .relative, sensitivity: 1, at: 0)
            _ = flick.moved(by: 0.2, to: 0.5, at: 0.1)
            flick.lifted(at: 0.2)
            #expect(flick.isTooLate(at: answered) == !counts)
            flick.answered(song, by: music, at: answered)
            #expect((flick.playhead != nil) == counts)
            #expect((flick.step(at: answered) != .over) == counts)
        }
        var resting = ScrubSlide(edgeMM: bottom, mode: .relative, sensitivity: 1, at: 0)
        #expect(!resting.isTooLate(at: 60)) // a finger that is still down waits for as long as it likes
        resting.answered(song, by: music, at: 60)
        #expect(resting.playhead != nil)
    }

    /// How-it-works says a second.
    @Test func theAnswerCountsForASecond() throws {
        let music = try player("com.apple.Music"), song = try reading(60, of: 180)
        for (answered, counts) in [(1.199, true), (1.201, false)] {
            var flick = ScrubSlide(edgeMM: bottom, mode: .relative, sensitivity: 1, at: 0)
            nudge(&flick, at: 0.1)
            flick.lifted(at: 0.2)
            flick.answered(song, by: music, at: answered)
            #expect((flick.playhead != nil) == counts)
        }
    }

    /// The player was read in time and then took a while to say that it is still at the same track.
    @Test func aFlickThatHasMovedNothingWithinASecondMovesNothing() throws {
        let music = try player("com.apple.Music"), song = try reading(60, of: 180, playing: false)
        for (asked, moves) in [(0.7, true), (1.19, true), (1.21, false), (3, false)] {
            var flick = ScrubSlide(edgeMM: bottom, mode: .relative, sensitivity: 1, at: 0)
            nudge(&flick, at: 0.1)
            flick.lifted(at: 0.2)
            flick.answered(song, by: music, at: 0.6)
            #expect((flick.step(at: asked) != .over) == moves, "\(asked)")
        }
        // One that the player has followed still arrives, however long the order before took.
        var followed = try slide()
        nudge(&followed, at: 1)
        #expect(followed.step(at: 1) == .send(65))
        _ = followed.moved(by: 0.5 / bottom, to: 0.5, at: 1.1)
        _ = followed.moved(by: 0.5 / bottom, to: 0.5, at: 1.2)
        followed.lifted(at: 1.2)
        #expect(followed.step(at: 3) != .over)
        #expect(followed.step(at: 3.1) == .over)
    }

    /// Somebody pauses it with a key, or a film comes to its end and stands there.
    @Test func aTrackThatIsPausedUnderTheFingerStandsStill() throws {
        var slide = try slide(playing: true)
        slide.heard(isPlaying: true, at: 2)
        #expect(slide.playhead?.place(at: 3) == 63)
        slide.heard(isPlaying: false, at: 3)
        #expect(slide.playhead?.isPlaying == false)
        #expect(slide.playhead?.place(at: 6) == 63)
        nudge(&slide, at: 6)
        #expect(slide.step(at: 6) == .send(68))
        slide.heard(isPlaying: true, at: 7)
        #expect(slide.playhead?.place(at: 9) == 70)

        var film = try self.slide("com.apple.QuickTimePlayerX", from: 170, playing: true)
        film.heard(isPlaying: false, at: 15)
        _ = film.moved(by: -10 / bottom, to: 0.5, at: 16)
        #expect(film.step(at: 16) == .send(175))

        var unread = ScrubSlide(edgeMM: bottom, mode: .relative, sensitivity: 1, at: 0)
        unread.heard(isPlaying: true, at: 1)
        #expect(unread.playhead == nil)
    }

    @Test func aTrackThatRanOutUnderTheFingerIsLeftAlone() throws {
        var slide = try slide(from: 170, playing: true)
        nudge(&slide, at: 5)
        #expect(slide.step(at: 5) == .send(178))
        _ = slide.moved(by: -50 / bottom, to: 0.1, at: 8)
        #expect(slide.step(at: 8) == .wait(nil))
        #expect(slide.playhead?.place(at: 8) == 180)
        slide.lifted(at: 8.1)
        #expect(slide.step(at: 8.1) == .over)
    }

    @Test func aPlaceThatWaitedUntilTheTrackRanOutIsNotSent() throws {
        var slide = try slide(from: 170, playing: true)
        nudge(&slide, at: 5)
        #expect(slide.step(at: 6.9) == .send(178 + 1.9))
        nudge(&slide, at: 6.95)
        #expect(slide.step(at: 6.95) != .wait(nil))
        #expect(slide.step(at: 7.2) == .wait(nil)) // it ended at 7
    }

    @Test func aPlayerThatTakesNoOrderToGoToTheStartIsSentNextToIt() throws {
        var slide = try slide("org.videolan.vlc", from: 5)
        for step in 1...5 { _ = slide.moved(by: -10 / bottom, to: 0, at: Double(step)) }
        #expect(slide.step(at: 6) == .send(1))
    }

    /// It goes to the nearest whole second, and half a second short of the end that is the end itself.
    @Test func aPlayerThatCountsInWholeSecondsIsNotSentToTheEndOfAShortClip() throws {
        func farthest(of length: Double, from place: Double = 1) throws -> Double? {
            var slide = try slide("org.videolan.vlc", from: place, of: length)
            for step in 1...3 { _ = slide.moved(by: 1, to: 1, at: Double(step)) }
            guard case let .send(place) = slide.step(at: 4) else { return nil }
            return place
        }
        #expect(try farthest(of: 5) == 4)
        #expect(try farthest(of: 180) == 178)
        for length in [1.0, 2, 3, 4, 5, 6, 9, 10, 15, 19, 20] {
            // One that stands at the end already is not thrown back, and that is another rule.
            for start in [0.0, 1] where start < length {
                guard let place = try farthest(of: length, from: start) else { continue }
                #expect(place.rounded() < length, "a clip of \(length) s from \(start) s: sent to \(place) s")
            }
        }
    }

    @Test func itTicksAtEveryTenthAndAtTheEnds() throws {
        var slide = try slide(from: 0)
        var ticks: [TickGate.Tick] = []
        for step in 1...400 {
            if let tick = slide.moved(by: 1 / bottom, to: 0.5, at: Double(step) * 0.05) { ticks.append(tick) }
        }
        #expect(ticks == Array(repeating: .detent, count: 9) + [.limit])
    }

    /// A third of the way into a track, the ticks for the first three tenths have not been earned.
    @Test func aSlideThatBeginsInTheMiddleDoesNotTickForWhereItBegins() throws {
        var slide = try slide(from: 62)
        #expect(slide.moved(by: 1 / bottom, to: 0.5, at: 1) == nil)
        var early = ScrubSlide(edgeMM: bottom, mode: .relative, sensitivity: 1, at: 0)
        _ = early.moved(by: 1 / bottom, to: 0.5, at: 1)
        early.answered(try reading(62, of: 180, playing: false), by: try player("com.apple.Music"), at: 2)
        #expect(early.moved(by: 1 / bottom, to: 0.5, at: 3) == nil)
    }

    @Test func pushingPastAnEndStretchesAndComingBackDoesNot() throws {
        var slide = try slide(from: 2)
        _ = slide.moved(by: -10 / bottom, to: 0.4, at: 1)
        #expect(slide.playhead?.place(at: 1) == 0)
        #expect(slide.overshoot < 0)
        let before = slide.overshoot
        _ = slide.moved(by: -10 / bottom, to: 0.3, at: 2)
        #expect(slide.overshoot < before)
        for step in 0..<9 { _ = slide.moved(by: -10 / bottom, to: 0.2, at: 3 + Double(step)) }
        #expect(slide.overshoot == -0.3)
        _ = slide.moved(by: 10 / bottom, to: 0.3, at: 20)
        #expect(slide.overshoot == 0)
        #expect(slide.playhead?.place(at: 20) == 5) // the push past the end is not owed back
    }
}

/// Fingers, tracks and players at random, driven as strictly as a slide can be: one message is under way at a time,
/// and after a wait nobody comes back before its time is up or the finger has moved or lifted.
@Suite struct RandomSlides {
    @Test func everySlideEndsWhereTheFingerLeftIt() throws {
        var sent = 0, faults: [String] = []
        for seed in 1...3000 {
            var random = RandomTouches.Generator(state: UInt64(seed) &* 7919)
            let player = Player.all.randomElement(using: &random)!
            let length = pow(10, Double.random(in: 0...4.2, using: &random))
            let start = try reading(.random(in: 0...length, using: &random), of: length, playing: .random(using: &random))
            let sensitivity = Double.random(in: KnurlSettings.Limits.sensitivity, using: &random)
            let answers = Double.random(in: 0...0.5, using: &random), lifts = Double.random(in: 0...2, using: &random)
            var slide = ScrubSlide(edgeMM: 103.6, mode: .random(using: &random) ? .relative : .absolute, sensitivity: sensitivity, at: 0)
            var time = 0.0, along = 0.0, speed = 0.0
            var isAnswered = false, isLifted = false, isWaiting = false, isOver = false
            var nextStep = Double.infinity, lastSent = -Double.infinity, lastMove = -Double.infinity
            func fault(_ what: String) { faults.append("seed \(seed), \(player.id), \(length) s, at \(time): \(what)") }

            while !isOver, time < 6 {
                time += .random(in: 0.002...0.02, using: &random)
                if !isAnswered, time >= answers {
                    isAnswered = true
                    slide.answered(start, by: player, at: time)
                    if abs(along) * 103.6 > ScrubSlide.slackMM { lastMove = time }
                    nextStep = time
                }
                if !isLifted {
                    if Int.random(in: 0..<20, using: &random) == 0 { speed = .random(in: -6...6, using: &random) * .random(in: 0...1, using: &random) }
                    let before = slide.playhead
                    along += speed * 0.01
                    _ = slide.moved(by: speed * 0.01, to: (0.5 + along).clamped(to: 0...1), at: time)
                    if before != nil, slide.playhead != before { lastMove = time }
                    if time >= lifts {
                        isLifted = true
                        slide.lifted(at: time)
                    }
                    if isWaiting, isLifted || lastMove == time { nextStep = time }
                }
                guard time >= nextStep else { continue }
                switch slide.step(at: time) {
                case let .send(place):
                    sent += 1
                    if !(0...length).contains(place) { fault("sent to \(place)") }
                    if place != slide.playhead?.place(at: time) { fault("sent to \(place) and shown elsewhere") }
                    if slide.playhead?.hasRunOut(at: time) != false { fault("sent though the track has run out") }
                    if !isLifted, time < lastSent + player.interval - 1e-9 { fault("sent \(time - lastSent) s after the last") }
                    lastSent = time
                    isWaiting = false
                    nextStep = time + .random(in: 0...0.3, using: &random)
                case let .wait(seconds):
                    if isLifted { fault("waits though the finger has lifted") }
                    if seconds == nil, lastMove > lastSent, slide.playhead?.hasRunOut(at: time) != true { fault("waits for the finger with a place unsent") }
                    isWaiting = true
                    nextStep = time + (seconds ?? .infinity)
                case .over:
                    isOver = true
                }
            }
            if !isOver { fault("not over") }
            if lastMove > lastSent, slide.playhead?.hasRunOut(at: time) != true { fault("the last move was never sent") }
        }
        #expect(faults.isEmpty, "\(faults.count), such as \(faults.prefix(3))")
        #expect(sent > 3000)
    }
}

// MARK: Settings

@Suite struct PlaybackSettings {
    @Test func noEdgeScrubsUntilItIsSetTo() {
        let settings = KnurlSettings()
        #expect(PadEdge.allCases.allSatisfy { settings[$0] != .playback })
        #expect(settings.playbackPlayer == nil)
    }

    @Test func anEdgeAndAPinnedPlayerAreKept() throws {
        var settings = KnurlSettings()
        settings.bottomEdge = .playback
        settings.playbackPlayer = "com.spotify.client"
        let kept = try JSONDecoder().decode(KnurlSettings.self, from: JSONEncoder().encode(settings))
        #expect(kept == settings)
        #expect(kept.engineConfig(geometry: .fallback).activeEdges.contains(.bottom))
    }

    @Test func settingsFromBeforeAndDamagedOnesStillLoad() throws {
        let old = try JSONDecoder().decode(KnurlSettings.self, from: Data(#"{"bottomEdge":"off"}"#.utf8))
        #expect(old.playbackPlayer == nil)
        let odd = try JSONDecoder().decode(KnurlSettings.self, from: Data(#"{"bottomEdge":"playback","playbackPlayer":7}"#.utf8))
        #expect(odd.bottomEdge == .playback)
        #expect(odd.playbackPlayer == nil)
    }
}
