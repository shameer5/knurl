import Foundation
import Testing
@testable import KnurlCore

/// A fake trackpad: replays touches into the engine at 100 Hz and collects what comes out.
/// Fallback geometry is 122 × 74 mm, so the default 8 mm right edge zone starts at x ≈ 0.934.
struct FakePad {
    let engine: GestureEngine
    var time = 100.0
    var events: [EngineEvent] = []

    init(staleBefore: Double = -.infinity, _ tweak: (inout EngineConfig) -> Void = { _ in }) {
        var config = EngineConfig()
        config.activeEdges = [.left, .right, .top]
        config.activeCorners = [.topLeft, .topRight]
        tweak(&config)
        engine = GestureEngine(config: config, staleBefore: staleBefore)
    }

    /// Changes the config the way a settings change does.
    mutating func reconfigure(_ tweak: (inout EngineConfig) -> Void) {
        var config = engine.config
        tweak(&config)
        events += engine.update(config)
    }

    mutating func frame(_ touches: [TouchSample]) {
        events += engine.process(touches, time: time)
        time += 0.01
    }

    mutating func drag(id: Int32 = 1, from a: (Double, Double), to b: (Double, Double),
                       seconds: Double, lift: Bool = true, majorAxisMM: Double = 8) {
        let steps = max(1, Int((seconds / 0.01).rounded()))
        for step in 0...steps {
            let f = Double(step) / Double(steps)
            frame([TouchSample(id: id, x: a.0 + (b.0 - a.0) * f, y: a.1 + (b.1 - a.1) * f, majorAxisMM: majorAxisMM)])
        }
        if lift { frame([]) }
    }

    mutating func tap(id: Int32 = 1, at point: (Double, Double), seconds: Double = 0.08) {
        drag(id: id, from: point, to: point, seconds: seconds)
    }

    mutating func wait(_ seconds: Double) {
        for _ in 0..<Int((seconds / 0.01).rounded()) { frame([]) }
    }

    var began: [PadEdge] {
        events.compactMap { if case let .slideBegan(edge, _) = $0 { edge } else { nil } }
    }

    var totalDelta: Double {
        events.reduce(0) { sum, event in
            if case let .slideChanged(_, delta, _) = event { sum + delta } else { sum }
        }
    }

    var triggers: [PadCorner] {
        events.compactMap { if case let .cornerTriggered(corner) = $0 { corner } else { nil } }
    }
}

private let topRight = (0.97, 0.95)
private let topLeft = (0.03, 0.95)

@Suite struct EdgeSlides {
    @Test func rightEdgeSlideUpReportsTravelAsShareOfRange() {
        var pad = FakePad()
        pad.drag(from: (0.97, 0.20), to: (0.97, 0.70), seconds: 0.5)
        #expect(pad.began == [.right])
        // The slide begins once the finger has settled, 70 ms in at y ≈ 0.27; the rest counts: (0.70 − 0.27) / 0.85.
        #expect(abs(pad.totalDelta - 0.50) < 0.02)
        #expect(pad.events.last == .slideEnded(.right))
    }

    @Test func slidingDownIsNegative() {
        var pad = FakePad()
        pad.drag(from: (0.03, 0.80), to: (0.03, 0.30), seconds: 0.5)
        #expect(pad.began == [.left])
        #expect(pad.totalDelta < -0.4)
    }

    @Test func topEdgeSlidesHorizontally() {
        var pad = FakePad()
        pad.drag(from: (0.30, 0.97), to: (0.70, 0.97), seconds: 0.5)
        #expect(pad.began == [.top])
        #expect(pad.totalDelta > 0.3)
    }

    @Test func movingInFromTheEdgeIsOrdinaryPointing() {
        var pad = FakePad()
        pad.drag(from: (0.97, 0.30), to: (0.60, 0.50), seconds: 0.3)
        #expect(pad.events.isEmpty)
    }

    @Test func slowDriftOfARestingPalmNeverActivates() {
        var pad = FakePad()
        pad.drag(from: (0.97, 0.30), to: (0.97, 0.38), seconds: 4) // 5.9 mm over 4 s
        #expect(pad.events.isEmpty)
    }

    @Test func restingThenSlidingBrisklyStillActivates() {
        var pad = FakePad()
        pad.drag(from: (0.97, 0.30), to: (0.97, 0.30), seconds: 1.2, lift: false)
        pad.drag(from: (0.97, 0.30), to: (0.97, 0.70), seconds: 0.4)
        #expect(pad.began == [.right])
    }

    @Test func palmSizedContactIsIgnored() {
        var pad = FakePad()
        pad.drag(from: (0.97, 0.20), to: (0.97, 0.70), seconds: 0.5, majorAxisMM: 30)
        #expect(pad.events.isEmpty)
    }

    @Test func secondFingerOnThePadBlocksASlide() {
        var pad = FakePad()
        for step in 0...50 {
            pad.frame([TouchSample(id: 1, x: 0.97, y: 0.20 + 0.01 * Double(step)),
                       TouchSample(id: 2, x: 0.50, y: 0.50)])
        }
        pad.frame([])
        #expect(pad.events.isEmpty)
    }

    @Test func fingerThatLandsWhileAnotherRestsIsNotACandidate() {
        var pad = FakePad()
        pad.frame([TouchSample(id: 2, x: 0.50, y: 0.50)])
        for step in 0...50 {
            pad.frame([TouchSample(id: 2, x: 0.50, y: 0.50),
                       TouchSample(id: 1, x: 0.97, y: 0.20 + 0.01 * Double(step))])
        }
        #expect(pad.events.isEmpty)
    }

    @Test func extraFingerAfterActivationDoesNotEndTheSlide() {
        var pad = FakePad()
        pad.drag(from: (0.97, 0.20), to: (0.97, 0.40), seconds: 0.2, lift: false)
        for step in 0...20 {
            pad.frame([TouchSample(id: 1, x: 0.97, y: 0.40 + 0.01 * Double(step)),
                       TouchSample(id: 2, x: 0.40, y: 0.10)])
        }
        #expect(pad.began == [.right])
        #expect(!pad.events.contains(.slideEnded(.right)))
        #expect(pad.totalDelta > 0.3)
    }

    @Test func inactiveEdgeDoesNothing() {
        var pad = FakePad { $0.activeEdges = [.right] }
        pad.drag(from: (0.03, 0.20), to: (0.03, 0.70), seconds: 0.5)
        #expect(pad.events.isEmpty)
    }

    @Test func typingGuardVetoesTheSlide() {
        var pad = FakePad()
        pad.engine.typingGuard = { true }
        pad.drag(from: (0.97, 0.20), to: (0.97, 0.70), seconds: 0.5)
        #expect(pad.events.isEmpty)
    }

    @Test func positionRunsZeroToOneAlongTheEdge() {
        var pad = FakePad()
        pad.drag(from: (0.97, 0.05), to: (0.97, 0.95), seconds: 0.6)
        let positions: [Double] = pad.events.compactMap { if case let .slideChanged(_, _, p) = $0 { p } else { nil } }
        #expect(positions.last == 1)
        #expect((positions.first ?? 1) < 0.2)
    }
}

@Suite struct CornerStarts {
    @Test func slidingDownFromTheTopRightCornerIsARightEdgeSlideNotATap() {
        var pad = FakePad()
        pad.drag(from: topRight, to: (0.97, 0.50), seconds: 0.4)
        #expect(pad.began == [.right])
        #expect(pad.triggers.isEmpty)
    }

    @Test func slidingLeftFromTheTopRightCornerIsATopEdgeSlide() {
        var pad = FakePad()
        pad.drag(from: topRight, to: (0.50, 0.95), seconds: 0.4)
        #expect(pad.began == [.top])
    }
}

@Suite struct CornerTaps {
    @Test func doubleTapFiresOnce() {
        var pad = FakePad()
        pad.tap(at: topRight)
        pad.wait(0.12)
        pad.tap(at: topRight)
        #expect(pad.events == [.cornerTriggered(.topRight)])
    }

    @Test func singleTapDoesNothingWhenDoubleIsRequired() {
        var pad = FakePad()
        pad.tap(at: topRight)
        pad.wait(1)
        #expect(pad.events.isEmpty)
    }

    @Test func singleTapFiresWhenConfiguredForOne() {
        var pad = FakePad { $0.cornerTapsRequired = 1 }
        pad.tap(at: topLeft)
        #expect(pad.events == [.cornerTriggered(.topLeft)])
    }

    @Test func tapsTooFarApartDoNotCombine() {
        var pad = FakePad()
        pad.tap(at: topRight)
        pad.wait(0.8)
        pad.tap(at: topRight)
        #expect(pad.events.isEmpty)
    }

    @Test func tapsInDifferentCornersDoNotCombine() {
        var pad = FakePad()
        pad.tap(at: topRight)
        pad.wait(0.1)
        pad.tap(at: topLeft)
        #expect(pad.events.isEmpty)
    }

    @Test func longPressIsNotATap() {
        var pad = FakePad { $0.cornerTapsRequired = 1 }
        pad.tap(at: topRight, seconds: 0.6)
        #expect(pad.events.isEmpty)
    }

    @Test func tapOutsideACornerDoesNothing() {
        var pad = FakePad { $0.cornerTapsRequired = 1 }
        pad.tap(at: (0.5, 0.5))
        #expect(pad.events.isEmpty)
    }

    @Test func tapsWhileTypingAreIgnored() {
        var pad = FakePad { $0.cornerTapsRequired = 1 }
        pad.engine.typingGuard = { true }
        pad.tap(at: topRight)
        #expect(pad.events.isEmpty)
        // The tap was never counted, so the click macOS makes from it must pass through untouched.
        #expect(pad.engine.mouseDown(time: pad.time).swallow == false)
    }

    @Test func tripleTapFiresOnlyOnce() {
        var pad = FakePad()
        for _ in 0..<3 {
            pad.tap(at: topRight)
            pad.wait(0.1)
        }
        #expect(pad.triggers == [.topRight])
    }
}

@Suite struct CornerClicks {
    @Test func twoPhysicalPressesWithoutLiftingFireAndAreSwallowed() {
        var pad = FakePad()
        pad.frame([TouchSample(id: 1, x: topRight.0, y: topRight.1)])
        let first = pad.engine.mouseDown(time: pad.time)
        #expect(first.swallow)
        #expect(first.events.isEmpty)
        #expect(pad.engine.mouseUp())
        let second = pad.engine.mouseDown(time: pad.time + 0.15)
        #expect(second.swallow)
        #expect(second.events == [.cornerTriggered(.topRight)])
        #expect(pad.engine.mouseUp())
        pad.frame([]) // lifting afterwards must not count as another tap
        #expect(pad.events.isEmpty)
    }

    @Test func tapToClickEchoIsSwallowedButNotCounted() {
        var pad = FakePad()
        pad.tap(at: topRight)
        let echo = pad.engine.mouseDown(time: pad.time + 0.05)
        #expect(echo.swallow)
        #expect(echo.events.isEmpty)
        #expect(pad.engine.mouseUp())
        pad.wait(0.1)
        pad.tap(at: topRight)
        #expect(pad.events == [.cornerTriggered(.topRight)])
    }

    @Test func clickElsewhereIsLeftAlone() {
        var pad = FakePad()
        pad.frame([TouchSample(id: 1, x: 0.5, y: 0.5)])
        #expect(!pad.engine.mouseDown(time: pad.time).swallow)
        #expect(!pad.engine.mouseUp())
    }

    @Test func clickByAFingerThatWanderedIntoTheCornerIsLeftAlone() {
        var pad = FakePad()
        pad.drag(from: (0.5, 0.5), to: topRight, seconds: 0.3, lift: false)
        #expect(!pad.engine.mouseDown(time: pad.time).swallow)
    }

    @Test func nothingIsSwallowedWhenNoCornerIsActive() {
        var pad = FakePad { $0.activeCorners = [] }
        pad.frame([TouchSample(id: 1, x: topRight.0, y: topRight.1)])
        #expect(!pad.engine.mouseDown(time: pad.time).swallow)
    }
}

@Suite struct SettingsMapping {
    @Test func disabledSettingsActivateNothing() {
        var settings = KnurlSettings()
        settings.enabled = false
        let config = settings.engineConfig(geometry: .fallback)
        #expect(config.activeEdges.isEmpty)
        #expect(config.activeCorners.isEmpty)
    }

    @Test func defaultsMapEdgesAndCorners() {
        let config = KnurlSettings().engineConfig(geometry: .fallback)
        #expect(config.activeEdges == [.left, .right, .top])
        #expect(config.activeCorners == [.topLeft, .topRight])
    }

    @Test func settingsFromAnOlderBuildStillDecode() throws {
        let old = #"{"enabled":false,"rightEdge":"brightness"}"#
        let settings = try JSONDecoder().decode(KnurlSettings.self, from: Data(old.utf8))
        #expect(settings.enabled == false)
        #expect(settings.rightEdge == .brightness)
        #expect(settings.edgeWidthMM == KnurlSettings().edgeWidthMM)
    }

    @Test func settingsRoundTrip() throws {
        var settings = KnurlSettings()
        settings.topLeftCorner = .shortcut(KeyCombo(keyCode: 21, modifiers: 1 << 20, label: "⌘4"))
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(KnurlSettings.self, from: data) == settings)
    }

    @Test func aShortcutNameAndMicMuteSurviveSaving() throws {
        var settings = KnurlSettings()
        settings.bottomLeftCorner = .runShortcut("Start Focus")
        settings.bottomRightCorner = .micMute
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(KnurlSettings.self, from: data) == settings)
    }
}

@Suite struct CornerChoices {
    static let oneOfEach: [CornerAction] = [
        .none, .mute, .micMute, .playPause, .nextTrack, .previousTrack, .missionControl, .lockScreen, .closeWindow,
        .shortcut(KeyCombo(keyCode: 40, modifiers: 1 << 20, label: "⌘K")), .runShortcut("Start Focus"),
        .openApp("com.apple.Safari"),
    ]

    @Test func choosingAnActionsOwnKindAgainKeepsItsDetail() {
        #expect(Set(Self.oneOfEach.map(\.kind)) == Set(CornerAction.Kind.allCases))
        for action in Self.oneOfEach {
            #expect(action.kind.action(keeping: action) == action)
        }
    }

    @Test func aChoiceThatNeedsADetailIsNoActionUntilItHasOne() {
        #expect(CornerAction.Kind.runShortcut.action() == nil)
        #expect(CornerAction.Kind.runShortcut.action(keeping: .mute) == nil)
        #expect(CornerAction.Kind.shortcut.action(keeping: .runShortcut("Start Focus")) == nil)
    }

    @Test func aPlainChoiceReplacesWhateverWasThere() {
        #expect(CornerAction.Kind.micMute.action(keeping: .runShortcut("Start Focus")) == .micMute)
        #expect(CornerAction.Kind.none.action(keeping: .micMute) == CornerAction.none)
    }
}

@Suite struct HandFitting {
    static let pad = PadGeometry(widthMM: 120, heightMM: 80)

    /// A finger at a point given in millimetres from the left and from the front of the pad.
    static func finger(_ id: Int32 = 1, _ xMM: Double, _ yMM: Double, major: Double = 9) -> RawTouch {
        RawTouch(id: id, state: 4, x: xMM / pad.widthMM, y: yMM / pad.heightMM, size: 1, majorAxisMM: major, minorAxisMM: 7)
    }

    /// One finger gliding through the points in straight lines, a frame per millimetre, then lifting.
    static func glide(_ points: [(Double, Double)], major: Double = 9) -> [[RawTouch]] {
        var frames: [[RawTouch]] = []
        for (from, to) in zip(points, points.dropFirst()) {
            let steps = max(1, Int(max(abs(to.0 - from.0), abs(to.1 - from.1)).rounded(.up)))
            for step in (frames.isEmpty ? 0 : 1)...steps {
                let t = Double(step) / Double(steps)
                frames.append([finger(1, from.0 + (to.0 - from.0) * t, from.1 + (to.1 - from.1) * t, major: major)])
            }
        }
        return frames + [[]]
    }

    static func measure(_ frames: [[RawTouch]]) -> [StrokeWatcher.Stroke] {
        var watcher = StrokeWatcher(geometry: pad)
        return frames.compactMap { watcher.feed($0) }
    }

    static func stroke(_ landing: Double, major: Double = 9) -> StrokeWatcher.Stroke {
        .init(edge: .right, landingMM: landing, majorAxisMM: major)
    }

    @Test func aSlideUpTheRightEdgeIsMeasuredFromThatEdge() throws {
        let strokes = Self.measure(Self.glide([(115, 20), (115, 60)]))
        let stroke = try #require(strokes.first)
        #expect(strokes.count == 1)
        #expect(stroke.edge == .right)
        #expect(abs(stroke.landingMM - 5) < 0.01)
        #expect(stroke.majorAxisMM == 9)
    }

    @Test func everyEdgeIsMeasuredFromItsOwnSide() {
        let left = Self.measure(Self.glide([(4, 60), (4, 20)]))
        let top = Self.measure(Self.glide([(30, 74), (90, 74)]))
        let bottom = Self.measure(Self.glide([(90, 7), (30, 7)]))
        #expect(left.map(\.edge) == [.left] && abs(left[0].landingMM - 4) < 0.01)
        #expect(top.map(\.edge) == [.top] && abs(top[0].landingMM - 6) < 0.01)
        #expect(bottom.map(\.edge) == [.bottom] && abs(bottom[0].landingMM - 7) < 0.01)
    }

    @Test func aSlideWellInsideThePadIsNotAnEdgeSlide() {
        #expect(Self.measure(Self.glide([(95, 20), (95, 60)])).isEmpty)
    }

    @Test func aShortFlickIsNotCounted() {
        #expect(Self.measure(Self.glide([(115, 20), (115, 32)])).isEmpty)
    }

    @Test func aDiagonalSwipeIsNotCounted() {
        #expect(Self.measure(Self.glide([(115, 20), (90, 60)])).isEmpty)
    }

    @Test func onlyWhereTheSlideStartsIsMeasuredNotWhereItWandersLater() throws {
        // Lands 4 mm from the edge, runs straight for 12 mm, then curves in to 14 mm.
        let stroke = try #require(Self.measure(Self.glide([(116, 10), (116, 22), (106, 62)])).first)
        #expect(stroke.landingMM < 5)
    }

    @Test func theWidestTheFingerGotIsItsSize() throws {
        var frames = Self.glide([(115, 20), (115, 60)])
        frames[10] = [Self.finger(1, 115, 30, major: 12.5)]
        #expect(try #require(Self.measure(frames).first).majorAxisMM == 12.5)
    }

    @Test func aSecondFingerSpoilsTheSlideAndTheNextCleanOneCounts() {
        var spoiled = Self.glide([(115, 20), (115, 60)])
        for index in 15...20 { spoiled[index].append(Self.finger(2, 60, 40)) }
        #expect(Self.measure(spoiled).isEmpty)
        #expect(Self.measure(spoiled + Self.glide([(115, 20), (115, 60)])).count == 1)
    }

    @Test func aHoveringFingerIsNotASlide() {
        let hover = (20...60).map { [RawTouch(id: 1, state: 2, x: 115 / 120, y: Double($0) / 80, size: 0, majorAxisMM: 9, minorAxisMM: 7)] }
        #expect(Self.measure(hover + [[]]).isEmpty)
    }

    @Test func aFitNeedsThreeSlides() {
        #expect(HandFit.from([Self.stroke(5), Self.stroke(5.4)]) == nil)
        #expect(HandFit.from([Self.stroke(5), Self.stroke(5.4), Self.stroke(6.1)]) != nil)
    }

    @Test func theEdgeIsTwoMillimetresWiderThanTheDeepestLandingAndThePalmCutOffTwiceTheFingertip() {
        let fit = HandFit.from([Self.stroke(5, major: 9), Self.stroke(5.4, major: 10), Self.stroke(6.1, major: 11)])
        #expect(fit == HandFit(edgeWidthMM: 8, palmLimitMM: 22))
        #expect(HandFit.from([Self.stroke(3.2), Self.stroke(3.3), Self.stroke(3.1)])?.edgeWidthMM == 5.5)
    }

    @Test func aFitStaysInsideWhatTheSettingsAllow() {
        let tiny = HandFit.from(Array(repeating: Self.stroke(0.5, major: 5), count: 3))
        let huge = HandFit.from(Array(repeating: Self.stroke(14, major: 25), count: 3))
        #expect(tiny == HandFit(edgeWidthMM: KnurlSettings.Limits.edgeWidthMM.lowerBound,
                                palmLimitMM: KnurlSettings.Limits.palmLimitMM.lowerBound))
        #expect(huge == HandFit(edgeWidthMM: 16, palmLimitMM: KnurlSettings.Limits.palmLimitMM.upperBound))
    }

    @Test func onlyTheLatestFiveSlidesCountSoOneSloppySlideIsForgotten() {
        let strokes = [Self.stroke(13)] + Array(repeating: Self.stroke(5), count: 5)
        #expect(HandFit.from(strokes)?.edgeWidthMM == 7)
    }

    @Test func thePalmCutOffReachesTheRecognizerAndStaysInsideItsLimits() throws {
        var settings = KnurlSettings()
        #expect(settings.engineConfig(geometry: .fallback).maxFingerMajorAxisMM == 22)
        settings.palmLimitMM = 30
        #expect(settings.engineConfig(geometry: .fallback).maxFingerMajorAxisMM == 30)
        let damaged = try JSONDecoder().decode(KnurlSettings.self, from: Data(#"{"palmLimitMM":500}"#.utf8))
        #expect(damaged.palmLimitMM == KnurlSettings.Limits.palmLimitMM.upperBound)
    }
}

@Suite struct MonitorMessages {
    /// A monitor's answer to "what is your brightness?": at 50 of 100.
    static func reply(current: UInt16 = 50, max: UInt16 = 100, control: UInt8 = DDCMessage.brightness) -> [UInt8] {
        let body: [UInt8] = [0x6E, 0x88, 0x02, 0x00, control, 0x00,
                             UInt8(max >> 8), UInt8(max & 0xFF), UInt8(current >> 8), UInt8(current & 0xFF)]
        return body + [body.reduce(0x50, ^)]
    }

    @Test func settingBrightnessToFiftyIsTheSixBytesAMonitorExpects() {
        #expect(DDCMessage.set(DDCMessage.brightness, to: 50) == [0x84, 0x03, 0x10, 0x00, 0x32, 0x9A])
    }

    @Test func aValueTooBigForOneByteGoesHighByteFirst() {
        #expect(DDCMessage.set(DDCMessage.brightness, to: 0x0123).dropLast() == [0x84, 0x03, 0x10, 0x01, 0x23])
    }

    @Test func askingForBrightnessIsTheFourBytesKnownToWork() {
        #expect(DDCMessage.ask(DDCMessage.brightness) == [0x82, 0x01, 0x10, 0xFD])
    }

    @Test func aSoundAnswerSaysWhereTheControlIsAndHowFarItGoes() {
        let answer = DDCMessage.answer(Self.reply(current: 50, max: 100), for: DDCMessage.brightness)
        #expect(answer?.current == 50)
        #expect(answer?.max == 100)
        let wide = DDCMessage.answer(Self.reply(current: 300, max: 1000), for: DDCMessage.brightness)
        #expect(wide?.current == 300 && wide?.max == 1000)
    }

    @Test func anAnswerThatDoesNotAddUpIsRefused() {
        var damaged = Self.reply()
        damaged[9] ^= 0x01
        #expect(DDCMessage.answer(damaged, for: DDCMessage.brightness) == nil)
        #expect(DDCMessage.answer([UInt8](repeating: 0, count: 11), for: DDCMessage.brightness) == nil)
        #expect(DDCMessage.answer(Array(Self.reply().prefix(8)), for: DDCMessage.brightness) == nil)
        #expect(DDCMessage.answer([], for: DDCMessage.brightness) == nil)
    }

    @Test func anAnswerAboutAnotherControlOrWithNoRangeIsRefused() {
        #expect(DDCMessage.answer(Self.reply(control: 0x12), for: DDCMessage.brightness) == nil)
        #expect(DDCMessage.answer(Self.reply(current: 0, max: 0), for: DDCMessage.brightness) == nil)
    }

    @Test func aReadingAboveItsOwnTopIsPulledDownToIt() {
        #expect(DDCMessage.answer(Self.reply(current: 120, max: 100), for: DDCMessage.brightness)?.current == 100)
    }
}

// The suites below pin down what an adversarial review found. Each test is a case that used to go wrong.

@Suite struct ScrollsAndDrags {
    @Test func staggeredTwoFingerScrollDoesNotStartASlide() {
        var pad = FakePad()
        // Finger 1 lands in the right edge zone already moving at 111 mm/s; finger 2 lands 40 ms later.
        for step in 0...3 { pad.frame([TouchSample(id: 1, x: 0.97, y: 0.30 + 0.015 * Double(step))]) }
        for step in 4...30 {
            pad.frame([TouchSample(id: 1, x: 0.97, y: 0.30 + 0.015 * Double(step)),
                       TouchSample(id: 2, x: 0.80, y: 0.30 + 0.015 * Double(step))])
        }
        pad.frame([])
        #expect(pad.events.isEmpty)
    }

    @Test func aSlideWaitsForTheFingerToSettle() {
        var pad = FakePad()
        pad.drag(from: (0.97, 0.20), to: (0.97, 0.30), seconds: 0.05, lift: false) // 7.4 mm in 50 ms
        #expect(pad.began.isEmpty)
        pad.drag(from: (0.97, 0.30), to: (0.97, 0.40), seconds: 0.05, lift: false)
        #expect(pad.began == [.right])
    }

    @Test func clickAndDragAlongTheEdgeIsNotASlide() {
        var pad = FakePad()
        pad.engine.dragGuard = { true } // a mouse button is held
        pad.drag(from: (0.97, 0.60), to: (0.97, 0.30), seconds: 0.4)
        #expect(pad.events.isEmpty)
    }

    @Test func aHeldButtonDoesNotBlockCornerTaps() {
        var pad = FakePad { $0.cornerTapsRequired = 1 }
        pad.engine.dragGuard = { true }
        pad.tap(at: topRight)
        #expect(pad.triggers == [.topRight])
    }
}

@Suite struct ChangesUnderAFinger {
    @Test func savingUnrelatedSettingsDoesNotRearmAFingerFromTheMiddle() {
        var pad = FakePad()
        pad.drag(from: (0.5, 0.5), to: (0.97, 0.30), seconds: 0.5, lift: false)
        pad.reconfigure { _ in } // the same config again, as when only a look-and-feel setting changed
        pad.drag(from: (0.97, 0.30), to: (0.97, 0.60), seconds: 0.3)
        #expect(pad.events.isEmpty)
    }

    @Test func savingUnrelatedSettingsMidGestureChangesNothing() {
        var pad = FakePad()
        pad.drag(from: (0.97, 0.20), to: (0.97, 0.40), seconds: 0.2, lift: false)
        pad.reconfigure { _ in }
        #expect(pad.engine.isSliding)
        let before = pad.totalDelta
        pad.drag(from: (0.97, 0.40), to: (0.97, 0.60), seconds: 0.2)
        #expect(pad.totalDelta > before + 0.2)
        #expect(pad.events.filter { $0 == .slideEnded(.right) }.count == 1)

        pad.tap(at: topRight) // the first tap of a double tap survives it too
        pad.reconfigure { _ in }
        pad.wait(0.1)
        pad.tap(at: topRight)
        #expect(pad.triggers == [.topRight])
    }

    @Test func aFingerAlreadyDownWhenZonesChangeCannotSlide() {
        var pad = FakePad()
        pad.drag(from: (0.5, 0.5), to: (0.97, 0.30), seconds: 0.5, lift: false)
        pad.reconfigure { $0.edgeWidthMM = 12 }
        pad.drag(from: (0.97, 0.30), to: (0.97, 0.60), seconds: 0.3)
        #expect(pad.events.isEmpty)
    }

    @Test func aLongRestInACornerIsNotATapAfterZonesChange() {
        var pad = FakePad { $0.cornerTapsRequired = 1 }
        pad.drag(from: topRight, to: topRight, seconds: 2, lift: false)
        pad.reconfigure { $0.cornerSizeMM = 15 }
        pad.drag(from: topRight, to: topRight, seconds: 0.1)
        #expect(pad.events.isEmpty)
    }

    @Test func aPressByAFingerAlreadyDownWhenZonesChangeIsLeftAlone() {
        var pad = FakePad { $0.cornerTapsRequired = 1 }
        pad.frame([TouchSample(id: 1, x: topRight.0, y: topRight.1)])
        pad.reconfigure { $0.cornerSizeMM = 15 }
        #expect(!pad.engine.mouseDown(time: pad.time).swallow)
    }

    @Test func changingZonesMidSlideEndsTheSlide() {
        var pad = FakePad()
        pad.drag(from: (0.97, 0.20), to: (0.97, 0.40), seconds: 0.2, lift: false)
        #expect(pad.began == [.right])
        pad.reconfigure { $0.activeEdges = [.left] }
        #expect(pad.events.last == .slideEnded(.right))
        let count = pad.events.count
        pad.drag(from: (0.97, 0.40), to: (0.97, 0.70), seconds: 0.3)
        #expect(pad.events.count == count) // the same finger moves on and nothing more comes of it
        pad.drag(from: (0.97, 0.20), to: (0.97, 0.70), seconds: 0.5)
        #expect(pad.events.count == count) // and the right edge really is off now
    }

    @Test func stoppingMidSlideEndsTheSlide() {
        var pad = FakePad()
        pad.drag(from: (0.97, 0.20), to: (0.97, 0.40), seconds: 0.2, lift: false)
        #expect(pad.engine.reset() == [.slideEnded(.right)])
        #expect(!pad.engine.isSliding)
        #expect(pad.engine.reset().isEmpty)
    }

    @Test func aFingerRestingWhenTheEngineStartsCountsForNothing() {
        var pad = FakePad(staleBefore: 100.05) { $0.cornerTapsRequired = 1 }
        pad.drag(from: (0.97, 0.20), to: (0.97, 0.70), seconds: 0.5) // seen from the first frame: it was there before
        pad.tap(at: topRight) // lands after the engine settled
        #expect(pad.events == [.cornerTriggered(.topRight)])
    }
}

@Suite struct OneTouchIsOneTap {
    @Test func contactThatComesBackUnderANewIdIsNotADoubleTap() {
        var pad = FakePad()
        pad.frame([TouchSample(id: 1, x: topRight.0, y: topRight.1)])
        pad.frame([TouchSample(id: 2, x: topRight.0, y: topRight.1)]) // id 1 leaves as id 2 lands: one touch
        pad.frame([])
        pad.wait(0.6)
        #expect(pad.events.isEmpty)
    }

    @Test func contactThatDropsOutForOneFrameIsNotADoubleTap() {
        var pad = FakePad()
        let finger = TouchSample(id: 1, x: topRight.0, y: topRight.1)
        for _ in 0..<5 { pad.frame([finger]) }
        pad.frame([])
        for _ in 0..<5 { pad.frame([finger]) }
        pad.frame([])
        #expect(pad.events.isEmpty)
    }

    @Test func aFlickerDoesNotFireASingleTapCornerTwice() {
        var pad = FakePad { $0.cornerTapsRequired = 1; $0.triggerCooldown = 0 }
        let finger = TouchSample(id: 1, x: topRight.0, y: topRight.1)
        for _ in 0..<5 { pad.frame([finger]) }
        pad.frame([])
        for _ in 0..<5 { pad.frame([finger]) }
        pad.frame([])
        #expect(pad.triggers == [.topRight])
    }
}

@Suite struct ClickSwallowing {
    @Test func anOrdinaryClickAfterACornerTapIsNotSwallowed() {
        var pad = FakePad()
        pad.tap(at: topRight)
        #expect(pad.engine.mouseDown(time: pad.time).swallow) // the click macOS made from the corner tap
        #expect(pad.engine.mouseUp())
        pad.wait(0.1)
        pad.tap(at: (0.5, 0.5))
        #expect(!pad.engine.mouseDown(time: pad.time).swallow) // the click from a tap in the middle of the pad
        #expect(!pad.engine.mouseUp())
    }

    @Test func oneCornerTapSwallowsOneClick() {
        var pad = FakePad()
        pad.tap(at: topRight)
        var swallowed = 0
        for step in 1...4 {
            if pad.engine.mouseDown(time: pad.time + 0.1 * Double(step)).swallow { swallowed += 1 }
            _ = pad.engine.mouseUp()
        }
        #expect(swallowed == 1)
    }

    @Test func aLostMouseUpDoesNotSwallowALaterOne() {
        var pad = FakePad()
        pad.frame([TouchSample(id: 1, x: topRight.0, y: topRight.1)])
        #expect(pad.engine.mouseDown(time: pad.time).swallow) // a press in the corner
        pad.frame([])
        pad.wait(10) // its release never reached the engine
        pad.frame([TouchSample(id: 2, x: 0.5, y: 0.5)])
        #expect(!pad.engine.mouseDown(time: pad.time).swallow)
        #expect(!pad.engine.mouseUp()) // or macOS would be left believing the button is still down
    }

    @Test func eachButtonAnswersForItself() {
        var pad = FakePad()
        pad.frame([TouchSample(id: 1, x: topRight.0, y: topRight.1)])
        #expect(pad.engine.mouseDown(time: pad.time, button: 0).swallow)
        #expect(!pad.engine.mouseUp(button: 1)) // a right release that had nothing to do with it
        #expect(pad.engine.mouseUp(button: 0))
    }

    @Test func aRightClickIsNeverTheEchoOfATap() {
        var pad = FakePad()
        pad.tap(at: topRight)
        #expect(!pad.engine.mouseDown(time: pad.time, button: 1).swallow)
    }

    @Test func nothingWaitsForAClickWhenTapsDoNotClick() {
        var pad = FakePad { $0.syntheticClickWindow = 0 } // tap to click is off
        pad.tap(at: topRight)
        #expect(!pad.engine.mouseDown(time: pad.time).swallow)
    }
}

@Suite struct Frames {
    /// Bytes as the trackpad would send them: (id, state, x, y, major axis) per touch.
    private func frame(_ touches: [(Int32, Int32, Float, Float, Float)]) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: touches.count * TouchFrame.stride)
        bytes.withUnsafeMutableBytes { buffer in
            for (index, touch) in touches.enumerated() {
                let base = index * TouchFrame.stride
                buffer.storeBytes(of: touch.0, toByteOffset: base + TouchFrame.identifier, as: Int32.self)
                buffer.storeBytes(of: touch.1, toByteOffset: base + TouchFrame.state, as: Int32.self)
                buffer.storeBytes(of: touch.2, toByteOffset: base + TouchFrame.x, as: Float.self)
                buffer.storeBytes(of: touch.3, toByteOffset: base + TouchFrame.y, as: Float.self)
                buffer.storeBytes(of: touch.4, toByteOffset: base + TouchFrame.majorAxis, as: Float.self)
            }
        }
        return bytes
    }

    private func parse(_ touches: [(Int32, Int32, Float, Float, Float)], count: Int? = nil) -> [RawTouch]? {
        frame(touches).withUnsafeBytes { TouchFrame.parse($0.baseAddress, count: count ?? touches.count) }
    }

    @Test func readsTouchesAndTellsContactFromHover() {
        let touches = parse([(7, 4, 0.25, 0.75, 9), (8, 2, 0.5, 0.5, 6)])
        #expect(touches?.map(\.id) == [7, 8])
        #expect(touches?.map(\.isContact) == [true, false])
        #expect(touches?.first?.x == 0.25)
        #expect(touches?.first?.y == 0.75)
        #expect(touches?.first?.majorAxisMM == 9)
    }

    @Test func aFrameWithNoTouchesIsEmptyNotBroken() {
        #expect(TouchFrame.parse(nil, count: 0) == [])
    }

    @Test func coordinatesJustPastTheRimArePulledOntoThePad() {
        #expect(parse([(1, 4, 1.04, -0.02, 9)])?.first.map { [$0.x, $0.y] } == [1, 0])
    }

    @Test func framesThatMakeNoSenseAreRefusedWhole() {
        #expect(TouchFrame.parse(nil, count: -1) == nil)
        #expect(TouchFrame.parse(nil, count: 3) == nil)
        #expect(parse([(1, 4, 0.5, 0.5, 9)], count: -1) == nil)
        #expect(parse([(1, 4, 0.5, 0.5, 9)], count: 4000) == nil)
        let good: (Int32, Int32, Float, Float, Float) = (1, 4, 0.5, 0.5, 9)
        let bad: [(Int32, Int32, Float, Float, Float)] = [
            (2, 4, .nan, 0.5, 9), (2, 4, 0.5, 3, 9), (2, 4, -0.5, 0.5, 9), (2, 9, 0.5, 0.5, 9),
            (2, -1, 0.5, 0.5, 9), (2, 4, 0.5, 0.5, .nan), (2, 4, 0.5, 0.5, -1), (2, 4, 0.5, .infinity, 9),
        ]
        // One bad touch spoils the frame: reading the good one alone would look like the other finger lifting.
        for touch in bad { #expect(parse([good, touch]) == nil) }
    }
}

@Suite struct SlideTicks {
    @Test func oneTickForEachTenthCrossed() {
        var gate = TickGate(level: 0.42)
        #expect(gate.move(to: 0.48) == nil)
        #expect(gate.move(to: 0.53) == .detent)
        #expect(gate.move(to: 0.58) == nil)
        #expect(gate.move(to: 0.47) == .detent)
    }

    @Test func aFingerRestingOnATenthDoesNotChatter() {
        var gate = TickGate(level: 0.45)
        #expect(gate.move(to: 0.52) == .detent)
        for level in [0.499, 0.501, 0.495, 0.505, 0.499] { #expect(gate.move(to: level) == nil) }
    }

    @Test func pushingAgainstAnEndTicksOnce() {
        var gate = TickGate(level: 0.95)
        #expect(gate.move(to: 1) == .limit)
        for level in [1, 0.995, 1, 0.992, 1] { #expect(gate.move(to: level) == nil) }
        #expect(gate.move(to: 0.97) == nil)
        #expect(gate.move(to: 1) == .limit)
        var low = TickGate(level: 0)
        #expect(low.move(to: 0) == nil) // already there when the slide began
        #expect(low.move(to: 0.05) == nil)
        #expect(low.move(to: 0) == .limit)
    }
}

@Suite struct SettingsFromDisk {
    @Test func loadedNumbersArePulledInsideTheirLimits() throws {
        let json = #"{"sensitivity":-5,"edgeWidthMM":500,"cornerSizeMM":-1,"activationMM":0,"cornerTapsRequired":7}"#
        let settings = try JSONDecoder().decode(KnurlSettings.self, from: Data(json.utf8))
        #expect(settings.sensitivity == KnurlSettings.Limits.sensitivity.lowerBound)
        #expect(settings.edgeWidthMM == KnurlSettings.Limits.edgeWidthMM.upperBound)
        #expect(settings.cornerSizeMM == KnurlSettings.Limits.cornerSizeMM.lowerBound)
        #expect(settings.activationMM == KnurlSettings.Limits.activationMM.lowerBound)
        #expect(settings.cornerTapsRequired == 2)
    }

    @Test func garbageNeverCrashesTheDecoder() {
        let samples = [
            "", "null", "[]", "42", "\"x\"", "{", "{}", #"{"enabled":"yes"}"#, #"{"enabled":null}"#,
            #"{"leftEdge":"sideways","slideMode":7}"#, #"{"cornerTapsRequired":1e30}"#, #"{"cornerTapsRequired":2.5}"#,
            #"{"cornerTapsRequired":-9223372036854775808}"#, #"{"edgeWidthMM":1e400}"#, #"{"edgeWidthMM":-1e308}"#,
            #"{"topLeftCorner":"mute"}"#, #"{"topLeftCorner":{}}"#, #"{"topLeftCorner":{"mute":{},"playPause":{}}}"#,
            #"{"topLeftCorner":{"teleport":{}}}"#, #"{"topLeftCorner":{"shortcut":{}}}"#,
            #"{"topLeftCorner":{"shortcut":{"_0":{"keyCode":70000,"modifiers":0,"label":"x"}}}}"#,
            #"{"topLeftCorner":{"shortcut":{"_0":{"keyCode":1,"modifiers":-1,"label":"x"}}}}"#,
            #"{"sensitivity":[1,2,3],"haptics":{"a":1},"showHUD":0,"freezePointer":1}"#,
            String(repeating: "[", count: 5000),
        ]
        for sample in samples {
            guard let decoded = try? JSONDecoder().decode(KnurlSettings.self, from: Data(sample.utf8)) else { continue }
            #expect(KnurlSettings.Limits.sensitivity.contains(decoded.sensitivity))
            #expect(KnurlSettings.Limits.edgeWidthMM.contains(decoded.edgeWidthMM))
            _ = decoded.engineConfig(geometry: .fallback)
        }
    }
}

@Suite struct RandomTouches {
    struct Generator: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }
    }

    /// What the test knows about a finger, kept apart from the engine so the two can disagree.
    struct Finger {
        var samples: [(time: Double, x: Double, y: Double)]
        /// Alone on the pad and finger-sized for its whole life, and down before no change of zones.
        var qualified: Bool
    }

    /// Three fingers land, wander and lift at random while the zones change under them. Whatever happens,
    /// every slide must begin once, end once, and belong to a finger that earned it.
    @Test func slidesStayPairedAndEarned() {
        var violations: [String] = []
        var slides = 0
        for seed in 1...400 {
            var random = Generator(state: UInt64(seed) &* 7919)
            var pad = FakePad {
                $0.activeEdges = Set(PadEdge.allCases)
                $0.activeCorners = Set(PadCorner.allCases)
            }
            var fingers: [Int32: (x: Double, y: Double, major: Double)] = [:]
            var known: [Int32: Finger] = [:]
            var open: PadEdge?

            func check(_ events: ArraySlice<EngineEvent>, frame: Int, touches: [TouchSample]) {
                let config = pad.engine.config
                for event in events {
                    switch event {
                    case let .slideBegan(edge, _):
                        slides += 1
                        if open != nil { violations.append("seed \(seed) frame \(frame): began while a slide was open") }
                        open = edge
                        guard touches.count == 1, let finger = known[touches[0].id], finger.qualified,
                              let landed = finger.samples.first, let last = finger.samples.last,
                              config.depthMM(of: edge, x: landed.x, y: landed.y) <= config.edgeWidthMM,
                              last.time - landed.time >= config.settleTime - 1e-9 else {
                            violations.append("seed \(seed) frame \(frame): slide began for a touch that had not earned it")
                            continue
                        }
                        let brisk = finger.samples.contains { sample in
                            guard last.time - sample.time <= config.activationWindow + 1e-9 else { return false }
                            let dx = (last.x - sample.x) * config.geometry.widthMM
                            let dy = (last.y - sample.y) * config.geometry.heightMM
                            let along = abs(edge.isVertical ? dy : dx), across = abs(edge.isVertical ? dx : dy)
                            return along >= config.activationMM - 1e-9 && along >= config.dominance * across - 1e-9
                        }
                        if !brisk { violations.append("seed \(seed) frame \(frame): slide began without brisk travel along the edge") }
                    case let .slideChanged(edge, _, _):
                        if open != edge { violations.append("seed \(seed) frame \(frame): change outside a slide") }
                    case let .slideEnded(edge):
                        if open != edge { violations.append("seed \(seed) frame \(frame): end without its beginning") }
                        open = nil
                    case .cornerTriggered:
                        break
                    }
                }
            }

            for frame in 0..<500 {
                for id in Int32(1)...3 {
                    if var finger = fingers[id] {
                        if Double.random(in: 0...1, using: &random) < 0.04 { fingers[id] = nil; continue }
                        finger.x = (finger.x + Double.random(in: -0.02...0.02, using: &random)).clamped(to: 0...1)
                        finger.y = (finger.y + Double.random(in: -0.03...0.03, using: &random)).clamped(to: 0...1)
                        if Double.random(in: 0...1, using: &random) < 0.02 { finger.major = 30 }
                        fingers[id] = finger
                    } else if Double.random(in: 0...1, using: &random) < 0.06 {
                        fingers[id] = ([0.02, 0.5, 0.98, 0.97, 0.03].randomElement(using: &random)!,
                                       Double.random(in: 0...1, using: &random), 8)
                    }
                }
                let touches = frame >= 497 ? [] : fingers.keys.sorted().map {
                    TouchSample(id: $0, x: fingers[$0]!.x, y: fingers[$0]!.y, majorAxisMM: fingers[$0]!.major)
                }

                // Now and then the zones change, as when a slider in Settings is dragged.
                if Double.random(in: 0...1, using: &random) < 0.01 {
                    let before = pad.events.count
                    pad.reconfigure { $0.edgeWidthMM = $0.edgeWidthMM == 8 ? 9 : 8 }
                    for id in known.keys { known[id]?.qualified = false }
                    check(pad.events[before...], frame: frame, touches: [])
                }

                let present = Set(touches.map(\.id))
                for id in Array(known.keys) where !present.contains(id) { known[id] = nil }
                let maxMajor = pad.engine.config.maxFingerMajorAxisMM
                for touch in touches {
                    let good = touches.count == 1 && touch.majorAxisMM <= maxMajor
                    known[touch.id, default: Finger(samples: [], qualified: true)].samples.append((pad.time, touch.x, touch.y))
                    if !good { known[touch.id]?.qualified = false }
                }
                let before = pad.events.count
                pad.frame(touches)
                check(pad.events[before...], frame: frame, touches: touches)
            }
            if open != nil { violations.append("seed \(seed): slide never ended") }
        }
        #expect(slides > 50, "only \(slides) slides began, too few to mean anything")
        #expect(violations.isEmpty, "\(violations.count) violations, first: \(violations.prefix(5))")
    }
}
