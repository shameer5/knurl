import Testing
@testable import KnurlCore

private let topRight = (0.97, 0.95)
private let topLeft = (0.03, 0.95)

private extension FakePad {
    /// The armed corner at the last frame, which is when a tap that just ended was counted.
    var armedNow: ArmedCorner? { engine.armed(at: time - 0.01) }

    /// Lands in a corner and presses without lifting, as in a physical click. Returns when the press came.
    mutating func press(at point: (Double, Double)) -> Double {
        frame([TouchSample(id: 1, x: point.0, y: point.1)])
        let pressed = time
        events += engine.mouseDown(time: pressed).events
        return pressed
    }
}

@Suite struct ArmingACorner {
    @Test func theFirstTapOfADoubleTapArmsItsCorner() {
        var pad = FakePad()
        pad.tap(at: topRight)
        #expect(pad.armedNow?.corner == .topRight)
        #expect(pad.events.isEmpty)
    }

    @Test func aPhysicalPressArmsItWithTheFingerStillDown() {
        var pad = FakePad()
        let pressed = pad.press(at: topLeft)
        #expect(pad.engine.armed(at: pressed)?.corner == .topLeft)
        #expect(pad.events.isEmpty)
    }

    @Test func nothingIsArmedWhileTheFingerOfATapIsStillDown() {
        var pad = FakePad()
        pad.frame([TouchSample(id: 1, x: topRight.0, y: topRight.1)])
        #expect(pad.armedNow == nil)
    }

    @Test func aCornerThatNeedsOneTapIsNeverArmed() {
        var pad = FakePad { $0.cornerTapsRequired = 1 }
        pad.tap(at: topRight)
        #expect(pad.triggers == [.topRight])
        #expect(pad.armedNow == nil)
        pad.wait(pad.engine.config.triggerCooldown + 0.1) // sooner a press would not count at all
        let pressed = pad.press(at: topLeft)
        #expect(pad.triggers == [.topRight, .topLeft])
        #expect(pad.engine.armed(at: pressed) == nil)
    }

    @Test func aCornerWithNoActionIsNeverArmed() {
        var pad = FakePad { $0.activeCorners = [.topLeft] }
        pad.tap(at: topRight)
        #expect(pad.armedNow == nil)
        let pressed = pad.press(at: topRight)
        #expect(pad.engine.armed(at: pressed) == nil)
    }

    @Test func aTapThatIsRefusedArmsNothing() {
        var pad = FakePad()
        pad.tap(at: topRight, seconds: 0.6) // held too long
        #expect(pad.armedNow == nil)
        pad.engine.typingGuard = { true }
        pad.wait(0.1) // sooner it would pass for the same contact flickering
        pad.tap(at: topRight)
        #expect(pad.armedNow == nil)
        // The same tap counts once nobody types.
        pad.engine.typingGuard = { false }
        pad.wait(0.1)
        pad.tap(at: topRight)
        #expect(pad.armedNow?.corner == .topRight)
    }

    @Test func theClickThatFollowsATapDoesNotArmItsCornerAgain() {
        var pad = FakePad()
        pad.tap(at: topRight)
        let armed = pad.armedNow
        #expect(pad.engine.mouseDown(time: pad.time + 0.05).swallow)
        #expect(armed != nil)
        #expect(pad.engine.armed(at: pad.time + 0.05) == armed)
    }
}

@Suite struct HowLongACornerStaysArmed {
    @Test func itStaysArmedForAsLongAsASecondTapWouldCount() throws {
        var pad = FakePad()
        let pressed = pad.press(at: topRight)
        let armed = try #require(pad.engine.armed(at: pressed))
        #expect(armed.until == pressed + pad.engine.config.multiTapInterval)
        #expect(pad.engine.armed(at: armed.until - 0.001) == armed)
        #expect(pad.engine.armed(at: armed.until + 0.001) == nil)
        // The two agree: a press at the last moment it is armed still fires.
        #expect(pad.engine.mouseDown(time: armed.until - 0.001).events == [.cornerTriggered(.topRight)])
    }

    @Test func aPressTooLateToFireArmsTheCornerAfresh() throws {
        var pad = FakePad()
        let pressed = pad.press(at: topRight)
        let first = try #require(pad.engine.armed(at: pressed))
        let late = first.until + 0.001
        #expect(pad.engine.mouseDown(time: late).events.isEmpty)
        let second = try #require(pad.engine.armed(at: late))
        #expect(second.corner == .topRight)
        #expect(second.until > first.until)
    }

    @Test func aTapInAnotherCornerArmsThatOneInstead() {
        var pad = FakePad()
        pad.tap(at: topRight)
        #expect(pad.armedNow?.corner == .topRight)
        pad.wait(0.1)
        pad.tap(at: topLeft)
        #expect(pad.armedNow?.corner == .topLeft)
        #expect(pad.events.isEmpty)
    }

    @Test func threeTapsKeepTheCornerArmedUntilTheThird() throws {
        var pad = FakePad { $0.cornerTapsRequired = 3 }
        pad.tap(at: topRight)
        let first = try #require(pad.armedNow)
        pad.wait(0.1)
        pad.tap(at: topRight)
        let second = try #require(pad.armedNow)
        #expect(second.until > first.until)
        pad.wait(0.1)
        pad.tap(at: topRight)
        #expect(pad.armedNow == nil)
        #expect(pad.triggers == [.topRight])
    }
}

@Suite struct WhatEndsAnArmedCorner {
    @Test func theTapThatFiresLeavesNothingArmed() {
        var pad = FakePad()
        pad.tap(at: topRight)
        #expect(pad.armedNow != nil)
        pad.wait(0.1)
        pad.tap(at: topRight)
        #expect(pad.triggers == [.topRight])
        #expect(pad.armedNow == nil)
    }

    @Test func nothingIsArmedWhileTheCooldownRuns() throws {
        var pad = FakePad()
        let pressed = pad.press(at: topRight)
        #expect(pad.engine.mouseDown(time: pressed + 0.1).events == [.cornerTriggered(.topRight)])
        let quietUntil = pressed + 0.1 + pad.engine.config.triggerCooldown
        #expect(pad.engine.mouseDown(time: quietUntil - 0.01).swallow)
        #expect(pad.engine.armed(at: quietUntil - 0.01) == nil)
        // The first press after it arms the corner again.
        #expect(pad.engine.mouseDown(time: quietUntil).swallow)
        #expect(pad.engine.armed(at: quietUntil)?.corner == .topRight)
    }

    @Test func aContactThatOnlyFlickeredTakesItBack() {
        var pad = FakePad()
        pad.tap(at: topRight)
        #expect(pad.armedNow != nil)
        // Back 10 ms after it left, under a new number: one contact, not two taps.
        pad.frame([TouchSample(id: 2, x: topRight.0, y: topRight.1)])
        #expect(pad.armedNow == nil)
    }

    @Test func changedZonesForgetIt() {
        var pad = FakePad()
        pad.tap(at: topRight)
        #expect(pad.armedNow != nil)
        pad.reconfigure { $0.cornerSizeMM = 9 }
        #expect(pad.armedNow == nil)
    }

    @Test func aTrackpadThatStopsForgetsIt() {
        var pad = FakePad()
        pad.tap(at: topRight)
        #expect(pad.armedNow != nil)
        #expect(pad.engine.reset().isEmpty)
        #expect(pad.armedNow == nil)
    }
}
