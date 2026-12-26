#if DEBUG
import AppKit
import KnurlCore
import os

extension SelfTest {
    /// Whole slides over a page that shows a seek bar, from the recognizer's events to the steps, with a made-up app
    /// and a made-up page. No app is asked anything here and nothing is stepped anywhere.
    static func seekBarSlideChecks(_ check: (String, Bool, String) -> Void) {
        guard let safari = SeekKeys.all.first else { return }
        let real = (SeekKeys.keyboard, Players.look, Players.front)
        var settings = KnurlSettings()
        (settings.showHUD, settings.haptics, settings.bottomEdge, settings.seekKeyApps) = (false, false, .playback, [safari.id])
        Players.front = { safari.id }
        Players.look = { pinned, front in ScrubScene(pinned: pinned, front: front, running: [], sounding: []) }
        defer {
            GestureRouter.shared.apply(KnurlSettings())
            (SeekKeys.keyboard, Players.look, Players.front) = real
            Players.queue.sync { (Players.video, Players.bars) = (VideoMemory(), BarMemory()) }
        }
        let mm = 1 / (MultitouchBridge.shared.slideGeometry.widthMM * EngineConfig().usableSpan)
        @Sendable func now() -> Double { ProcessInfo.processInfo.systemUptime }
        func pump(_ seconds: Double) {
            let until = Date().addingTimeInterval(seconds)
            while Date() < until { RunLoop.main.run(until: min(until, Date().addingTimeInterval(0.005))) }
        }

        struct Outcome {
            var state: MadeUpKeyboard.State
            var note: String?
            /// How far what the meter showed is from where the video was, as the finger was about to lift. nil if it showed nothing.
            var off: Double?
            var steps: [Bool] { state.bar?.steps.map(\.forward) ?? [] }
            var video: Double { state.bar?.video ?? 0 }
        }
        /// A slide that goes so many millimetres in each frame, rests on the edge for `rest` seconds and lifts, and what
        /// came of it: the steps, the keys, how often the app was asked, and what the overlay would have said.
        func slide(_ frames: [Double], rest: Double = 0.6, over state: MadeUpKeyboard.State, afterAnother: Bool = false,
                   midway: ((MadeUpKeyboard) -> Void)? = nil) -> Outcome {
            let keyboard = MadeUpKeyboard()
            keyboard.state.withLockUnchecked { $0 = state }
            SeekKeys.keyboard = keyboard
            if !afterAnother { Players.queue.sync { (Players.video, Players.bars) = (VideoMemory(), BarMemory()) } }
            GestureRouter.shared.apply(settings)
            let line = Log.store.lines.last?.id ?? -1
            GestureRouter.shared.handle([.slideBegan(.bottom, position: 0.2)])
            for (frame, move) in frames.enumerated() {
                Thread.sleep(forTimeInterval: 0.01)
                if frame == frames.count / 2 { midway?(keyboard) }
                GestureRouter.shared.handle([.slideChanged(.bottom, delta: move * mm, position: 0.2)])
            }
            // The meter is told on the main thread, which this is.
            pump(rest)
            GestureRouter.shared.flush()
            pump(0.02)
            let shown = TouchFeed.shared.slide?.seconds
            let video = keyboard.state.withLockUnchecked { $0.bar?.place(at: now(), plays: $0.showsVideo) }
            GestureRouter.shared.handle([.slideEnded(.bottom)])
            GestureRouter.shared.flush()
            Players.queue.sync {}
            GestureRouter.shared.flush()
            pump(0.05)
            let why = "slide → playback position: "
            let note = Log.store.lines.last { $0.id > line && $0.message.contains(why) }?.message.components(separatedBy: why).last
            return Outcome(state: keyboard.state.withLockUnchecked { $0 }, note: note, off: shown.flatMap { shown in video.map { shown - $0 } })
        }
        /// A finger that goes so many millimetres at 25 a second, where a millimetre is worth half a second of video.
        func slow(_ mm: Double) -> [Double] { Array(repeating: mm < 0 ? -0.25 : 0.25, count: Int(abs(mm) / 0.25)) }
        func page(_ bar: MadeUpKeyboard.Bar = .init(), plays: Bool = true) -> MadeUpKeyboard.State { .init(showsVideo: plays, bar: bar) }
        func told(_ outcome: Outcome) -> String {
            "\(outcome.steps.map { $0 ? "+" : "-" }.joined()) \(outcome.state.pressed) \(outcome.off.map { String(format: "%+.1f s", $0) } ?? "no meter") \(outcome.note ?? "")"
        }
        /// Behind a lock screen the overlay says no more than that there is nothing.
        func said(_ note: String) -> String { Session.isLocked ? "Nothing to scrub" : note }

        let quiet = Log.store.lines.last?.id ?? -1
        // 28 mm are 14 s, and a step is made once half of it is asked for: three steps of 5 s.
        let forward = slide(slow(28), over: page()), back = slide(slow(-18), over: page())
        check("a slide over a page that shows a seek bar steps that bar, there and back, and presses no key",
              forward.steps == [true, true, true] && back.steps == [false, false] && (forward.state.pressed + back.state.pressed).isEmpty
                  && forward.state.looks + back.state.looks == 0 && forward.state.searches == 1, told(forward) + "; " + told(back))
        check("the meter says where the video is, by what its page says after a step",
              [forward, back].allSatisfy { $0.off.map { abs($0) <= 1.5 } ?? false }, told(forward) + "; " + told(back))

        // A paused video stands still, so every step can be counted to the second.
        let flick = slide(slow(28) + [40], over: page(plays: false))
        let gaps = zip((flick.state.bar?.steps ?? []).dropFirst(), flick.state.bar?.steps ?? []).map { $0.time - $1.time }
        check("a flick is stepped in runs, every step is counted, and the meter ends where the video is",
              flick.steps.count > 13 && flick.steps.allSatisfy { $0 } && gaps.filter { $0 < 0.05 }.count >= 10
                  && flick.video == 100 + 5 * Double(flick.steps.count) && flick.off.map { abs($0) < 0.01 } == true && flick.state.pressed.isEmpty,
              "\(flick.steps.count) steps to \(flick.video), " + (flick.off.map { String(format: "the meter %+.2f s off", $0) } ?? "no meter"))
        // 80 steps that were 5 ms apart all arrived on the page that was measured.
        check("the steps of a run are 5 ms apart and no closer", (gaps.min() ?? 0) >= SteppedSlide.gap * 0.9,
              String(format: "the closest two were %.2f ms apart", (gaps.min() ?? 0) * 1000))

        let paused = slide(slow(28), over: page(plays: false))
        var silent = MadeUpKeyboard.Bar()
        silent.lag = nil
        // Right after the other one: a video that is paused is not taken to be playing for having been moved.
        let pausedAndSilent = slide([32], rest: 0.9, over: page(silent, plays: false), afterAnother: true)
        let none = slide([32], rest: 0, over: .init(showsVideo: false))
        check("a video that is paused is stepped by its bar and never by a key, and without a bar the overlay says that no video was found",
              paused.steps == [true, true, true] && paused.off.map { abs($0) < 0.01 } == true && paused.state.pressed.isEmpty
                  && pausedAndSilent.steps == [true, true] && pausedAndSilent.state.pressed.isEmpty && pausedAndSilent.note == said("No playing video found")
                  && none.note == said("No playing video found") && none.state.searches == 1 && none.state.looks == 0,
              [paused, pausedAndSilent, none].map(told).joined(separator: "; "))

        // Two steps go unanswered, 0.3 s each. Then the keys take over under the same finger: 32 mm are four of them.
        let deaf = slide([32], rest: 0.9, over: page(silent))
        let again = slide([32], rest: 0, over: page(silent), afterAnother: true)
        check("a bar that never says where a step took the video is given up for the keys in the same slide, and not tried again for that video",
              deaf.steps == [true, true] && deaf.state.pressed == "→→→→" && deaf.off == nil && again.steps.isEmpty && again.state.pressed == "→→→→"
                  && again.state.searches == 1, told(deaf) + "; " + told(again))
        var other = silent
        other.length = 300
        let second = slide([32], rest: 0.9, over: page(other), afterAnother: true)
        let third = slide([32], rest: 0, over: page(), afterAnother: true)
        // But not one in which a bar has answered: there only the two bars are left alone.
        _ = slide(slow(8), rest: 0.3, over: page())
        (silent.length, other.length) = (400, 500)
        _ = slide([32], rest: 0.9, over: page(silent), afterAnother: true)
        _ = slide([32], rest: 0.9, over: page(other), afterAnother: true)
        let trusted = slide(slow(8), rest: 0.3, over: page(), afterAnother: true)
        check("after two such bars and none that answered, a browser is not asked for its page's seek bar for a while",
              second.steps == [true, true] && third.state.searches == 0 && third.steps.isEmpty && third.state.pressed == "→→→→"
                  && trusted.state.searches == 1 && trusted.steps == [true], [second, third, trusted].map(told).joined(separator: "; "))

        // IINA shows its video in a window of its own. Asking it for a page would hold every slide up for half a second.
        if let windowed = SeekKeys.all.first(where: { $0.place == .window }) {
            settings.seekKeyApps = [windowed.id]
            Players.front = { windowed.id }
            var state = page()
            state.focus = { _ in Focus(kind: .init(role: "AXWindow"), isFocused: true, takesText: false, around: [], inside: []) }
            let inAWindow = slide([32], rest: 0, over: state)
            settings.seekKeyApps = [safari.id]
            Players.front = { safari.id }
            check("an app that shows its video in a window of its own and on no page is not asked for a seek bar",
                  inAWindow.state.searches == 0 && inAWindow.steps.isEmpty && inAWindow.state.pressed == "→→→→", "\(told(inAWindow)), asked \(inAWindow.state.searches) times")
        }

        var unsteppable = MadeUpKeyboard.Bar()
        unsteppable.takesSteps = false
        let refused = slide([32], rest: 0.3, over: page(unsteppable))
        check("a bar that takes no step is left for the keys at once", refused.steps == [true] && refused.state.pressed == "→→→→" && refused.video == 100, told(refused))

        var film = MadeUpKeyboard.Bar()
        (film.length, film.stride) = (7200, 400)
        let thrown = slide([32], over: page(film))
        let after = slide([32], rest: 0, over: page(film), afterAnother: true)
        check("a bar that throws the video is stepped twice and no more, and the keys do it after that",
              thrown.steps == [true, true] && thrown.state.pressed.isEmpty && after.steps.isEmpty && after.state.pressed == "→→→→", told(thrown) + "; " + told(after))

        var vanishing = MadeUpKeyboard.Bar()
        vanishing.goneAfter = 1
        let gone = slide(slow(28), over: page(vanishing))
        check("a bar that is gone after a step ends the slide, and no key is pressed", gone.steps == [true] && gone.state.pressed.isEmpty && gone.off == nil, told(gone))
        // Every slide over such a video would end after one step otherwise, and say nothing.
        let afterItWent = slide([32], rest: 0, over: page(vanishing), afterAnother: true)
        check("a bar that went before it had answered a single step is not tried again for that video",
              afterItWent.steps.isEmpty && afterItWent.state.pressed == "→→→→", told(afterItWent))
        // Two of them are no sign of a browser that carries out no step, so the next page's bar is asked all the same.
        var another = vanishing, sound = MadeUpKeyboard.Bar()
        (another.length, sound.length) = (500, 300)
        _ = slide(slow(8), rest: 0.3, over: page(another), afterAnother: true)
        let nextPage = slide(slow(8), rest: 0.3, over: page(sound), afterAnother: true)
        check("two bars that went before they had answered do not leave a browser to its keys",
              nextPage.state.searches == 1 && nextPage.steps == [true] && nextPage.state.pressed.isEmpty, told(nextPage))
        // One that had answered is another matter: it worked, and its page may only have put it away for a while.
        var hiding = MadeUpKeyboard.Bar()
        hiding.goneAfter = 3
        let hidden = slide(slow(28), over: page(hiding))
        let shownAgain = slide(slow(8), rest: 0.3, over: page(hiding), afterAnother: true)
        check("a bar that went after it had answered is tried again at the next slide",
              hidden.steps == [true, true, true] && hidden.state.pressed.isEmpty && shownAgain.steps == [true] && shownAgain.state.pressed.isEmpty,
              told(hidden) + "; " + told(shownAgain))

        var late = page()
        late.unread = 2
        let described = slide(slow(28), over: late)
        late.unread = 100
        let never = slide([32], rest: 0.9, over: late)
        check("a browser that has not described its page yet is asked again for half a second, and then the keys do it",
              described.steps == [true, true, true] && described.state.searches == 3 && never.steps.isEmpty && never.state.pressed == "→→→→"
                  && (5...7).contains(never.state.searches), "\(told(described)), asked \(described.state.searches) times; \(told(never)), asked \(never.state.searches) times")

        var wrongly: [String] = []
        func expect(_ what: String, _ steps: [Bool], _ note: String?, _ got: Outcome, searches: Int? = nil) {
            if got.steps != steps || !got.state.pressed.isEmpty || got.note != note.map(said) || searches.map({ $0 != got.state.searches }) ?? false {
                wrongly.append("\(what): \(told(got)), asked \(got.state.searches) times")
            }
        }
        var state = page()
        state.isLocked = true
        expect("a locked Mac", [], "Nothing to scrub", slide([32], rest: 0, over: state), searches: 0)
        state = page()
        state.isInFront = false
        expect("another app in front by the time it is asked", [], "Nothing to scrub", slide([32], rest: 0, over: state), searches: 0)
        // The first step is made after 5 mm and the second after 15. Midway the finger has come 14.
        expect("another app in front midway", [true], "the app is not in front any more", slide(slow(28), over: page()) { $0.state.withLock { $0.isInFront = false } })
        expect("locked midway", [true], "Nothing to scrub", slide(slow(28), over: page()) { $0.state.withLock { $0.isLocked = true } })
        for (what, change) in [("switched off midway", { $0.seekKeyApps = [] }), ("Knurl switched off midway", { $0.enabled = false }),
                               ("the edge given another job under the finger", { $0.bottomEdge = .volume }),
                               ("a player picked under the finger", { $0.playbackPlayer = Player.all[0].id })] as [(String, (inout KnurlSettings) -> Void)] {
            expect(what, [true], "Nothing to scrub", slide(slow(28), over: page()) { _ in
                var other = settings
                change(&other)
                GestureRouter.shared.apply(other)
            })
        }
        // A video that is paused could be stepped by its bar, so there too the overlay says what is missing.
        state = page(plays: false)
        state.hasAccess = false
        expect("no Accessibility access, over a paused video", [], "Needs Accessibility access", slide([32], rest: 0, over: state), searches: 0)
        // An app whose switch is off is not asked for its page, and neither is one while a player is picked.
        settings.seekKeyApps = []
        expect("its switch off from the start", [], "Nothing to scrub", slide([32], rest: 0, over: page()), searches: 0)
        settings.seekKeyApps = [safari.id]
        settings.playbackPlayer = Player.all[0].id
        expect("a player picked from the start", [], "the app is not open", slide([32], rest: 0, over: page()), searches: 0)
        settings.playbackPlayer = nil
        check("no step where it does not belong, and the overlay says why", wrongly.isEmpty, wrongly.joined(separator: "; "))

        // Another app comes to the front as the first step is made, and as a page is asked for that its browser has not
        // described yet. The browser is behind it then, and nothing more is asked of it: not where its bar stands, and
        // not for its page again.
        var leaving = page()
        leaving.onStep = { _ in (SeekKeys.keyboard as? MadeUpKeyboard)?.state.withLockUnchecked { ($0.isInFront, $0.reads) = (false, 0) } }
        let left = slide(slow(28), over: leaving)
        var undescribed = page()
        (undescribed.unread, undescribed.leavesAtSearch) = (10, 1)
        let behindBy = slide(slow(28), over: undescribed)
        check("an app that is not in front any more is asked nothing more: not where its bar stands after a step, and not again for a page it has not described",
              left.steps == [true] && left.state.reads == 0 && left.state.pressed.isEmpty && behindBy.state.searches == 1 && behindBy.steps.isEmpty && behindBy.state.pressed.isEmpty,
              "after the step its bar was asked \(left.state.reads) times, \(told(left)); asked for its page \(behindBy.state.searches) times, \(told(behindBy))")

        // The fourth step of this slide is the first of a run of ten. As it is made, the switch goes off.
        var long = MadeUpKeyboard.Bar()
        long.length = 7200
        var switchedOff = settings
        switchedOff.seekKeyApps = []
        var during = page(long, plays: false)
        during.onStep = { [switchedOff] in if $0 == 4 { GestureRouter.shared.apply(switchedOff) } }
        let cut = slide(slow(28) + [40], over: during)
        check("Settings are asked before every step, so a switch that goes off under a run stops it at its very next one",
              cut.steps.count == 4 && cut.state.pressed.isEmpty, "\(cut.steps.count) steps; \(told(cut))")

        // Another tab, or another window of the same browser: the bar that was found is still there to be stepped, and
        // nobody is looking at its page. The page in front shows no video, or another one.
        var short = MadeUpKeyboard.Bar()
        short.length = 300
        /// The steps that the bar of the first page got, and those that the bar of the page in front got.
        func steps(_ outcome: Outcome) -> String { "\(outcome.state.behind[0]?.steps.count ?? 0) and \(outcome.state.bar?.steps.count ?? 0) steps" }
        let elsewhere = slide(slow(28), over: page()) { $0.state.withLockUnchecked { $0.turn(to: nil) } }
        let backAgain = slide(slow(8), rest: 0.3, over: page(), afterAnother: true)
        let otherVideo = slide(slow(28), over: page()) { $0.state.withLockUnchecked { $0.turn(to: short) } }
        check("a step goes only to a bar whose page is still the one in front; with another page there the slide ends, no key is pressed, and the bar is not given up for it",
              steps(elsewhere) == "1 and 0 steps" && elsewhere.state.pressed.isEmpty && elsewhere.note == nil && backAgain.steps == [true] && backAgain.state.pressed.isEmpty
                  && steps(otherVideo) == "1 and 0 steps" && otherVideo.state.pressed.isEmpty,
              "\(steps(elsewhere)), \(told(elsewhere)); \(told(backAgain)); \(steps(otherVideo)), \(told(otherVideo))")
        // The app may only call the same page something else by now. What the page in front shows is what counts.
        let renamed = slide(slow(28), over: page()) { $0.state.withLockUnchecked { $0.pageIsInFront = false } }
        check("where the page in front shows the bar of a video as long, the slide goes on with that bar",
              renamed.steps == [true, true, true] && renamed.state.pressed.isEmpty && renamed.state.searches == 2, "\(told(renamed)), asked for the bar \(renamed.state.searches) times")
        check("the page in front is asked for before every step that goes by itself and once before every run",
              forward.state.pageChecks == 3 && flick.state.pageChecks >= 4 && flick.state.pageChecks <= 3 + (flick.steps.count - 3 + SteppedSlide.most - 1) / SteppedSlide.most + 1,
              "\(forward.state.pageChecks) times for 3 steps, \(flick.state.pageChecks) times for \(flick.steps.count)")

        // A browser that is busy for a moment is slow, and its bar is not gone for that.
        var sluggish = MadeUpKeyboard.Bar(), frozen = MadeUpKeyboard.Bar(), heavy = MadeUpKeyboard.Bar()
        (sluggish.slowReads, frozen.slowReads, heavy.slowSteps) = (1, 100, 1)
        let once = slide(slow(28), rest: 0.9, over: page(sluggish))
        let stuck = slide(slow(28), rest: 0.9, over: page(frozen))
        let thawed = slide(slow(8), rest: 0.3, over: page(), afterAnother: true)
        check("a bar that is slow to say where its video is, is asked once more and not taken to be gone; one that stays slow ends the slide, and neither is remembered for it",
              once.steps == [true, true, true] && once.state.pressed.isEmpty && stuck.steps.isEmpty && stuck.state.pressed.isEmpty
                  && thawed.steps == [true] && thawed.state.pressed.isEmpty, [once, stuck, thawed].map(told).joined(separator: "; "))
        let slowStep = slide([32], rest: 0.9, over: page(heavy))
        let afterSlowStep = slide(slow(8), rest: 0.3, over: page(), afterAnother: true)
        check("a step that the page is slow to take ends the slide with no step more and no key, and the bar is tried again at the next slide",
              slowStep.steps == [true] && slowStep.state.pressed.isEmpty && afterSlowStep.steps == [true] && afterSlowStep.state.pressed.isEmpty,
              told(slowStep) + "; " + told(afterSlowStep))

        // At its start a video goes nowhere on a step back, and its bar has nothing new to say. That is no bar that does
        // not answer, though it looks like one.
        var early = MadeUpKeyboard.Bar()
        early.video = 0
        let backAtStart = slide(slow(-18), rest: 0.9, over: page(early))
        let forwardFromStart = slide(slow(8), rest: 0.3, over: page(early), afterAnother: true)
        let pausedAtStart = slide(slow(-18), rest: 0.9, over: page(early, plays: false))
        check("steps back from a bar that says the start say nothing about it: the keys do the rest of that slide, a paused video is left in peace, and the bar is tried again",
              backAtStart.steps == [false, false] && backAtStart.state.pressed == "←←" && forwardFromStart.steps == [true] && forwardFromStart.state.pressed.isEmpty
                  && pausedAtStart.steps == [false, false] && pausedAtStart.state.pressed.isEmpty && pausedAtStart.note == nil,
              [backAtStart, forwardFromStart, pausedAtStart].map(told).joined(separator: "; "))

        // A bar that answered one step and no more, as one did while its video was loading. Nobody knows yet how far
        // its steps go, so a count would be a guess.
        var fading = MadeUpKeyboard.Bar()
        fading.answers = 1
        let faded = slide(slow(28), rest: 0.9, over: page(fading))
        let recovered = slide(slow(8), rest: 0.3, over: page(), afterAnother: true)
        check("a bar that stops answering before anybody knows how far its steps go is left to the keys in that slide, and tried again at the next",
              faded.steps == [true, true, true] && faded.state.pressed == "→→→" && recovered.steps == [true] && recovered.state.pressed.isEmpty,
              told(faded) + "; " + told(recovered))

        // From one end of the edge to the other with the level under the finger, over a film: 1,350 steps are owed, and
        // the finger lifts at once. A second later the next slide begins.
        var far = settings
        far.slideMode = .absolute
        let filmed = MadeUpKeyboard()
        filmed.state.withLockUnchecked { $0 = page(long, plays: false) }
        SeekKeys.keyboard = filmed
        Players.queue.sync { (Players.video, Players.bars) = (VideoMemory(), BarMemory()) }
        GestureRouter.shared.apply(far)
        func made() -> Int { filmed.state.withLockUnchecked { $0.bar?.steps.count ?? 0 } }
        GestureRouter.shared.handle([.slideBegan(.bottom, position: 0.05)])
        Thread.sleep(forTimeInterval: 0.01)
        GestureRouter.shared.handle([.slideChanged(.bottom, delta: 60 * mm, position: 0.95)])
        pump(0.05)
        GestureRouter.shared.handle([.slideEnded(.bottom)])
        pump(1)
        let before = made()
        GestureRouter.shared.handle([.slideBegan(.bottom, position: 0.5)])
        GestureRouter.shared.flush()
        pump(0.5)
        let more = made() - before
        GestureRouter.shared.handle([.slideEnded(.bottom)])
        // What the first one still owed goes out for three seconds after its finger lifted, and no longer.
        GestureRouter.shared.flush()
        Players.queue.sync {}
        GestureRouter.shared.flush()
        check("a slide that begins ends the stepping of the one before at once", before > 20 && more <= SteppedSlide.most, "\(before) steps in the first second, then \(more) more")

        // A step goes to the bar and not to what has the keyboard, so neither a text field nor a password field holds it.
        state = page()
        state.focus = { _ in MadeUpKeyboard.text }
        let typing = slide(slow(28), over: state)
        state = page()
        state.secureInput = true
        let secure = slide(slow(28), over: state)
        check("what has the keyboard is not asked for a step, and does not hold one",
              [typing, secure].allSatisfy { $0.steps == [true, true, true] && $0.state.pressed.isEmpty && $0.state.looks == 0 }, told(typing) + "; " + told(secure))

        // The router is kept busy for 0.3 s and the Mac is locked by the end of that. Whatever was decided before is old then.
        let lockedAt = OSAllocatedUnfairLock(initialState: Double.infinity)
        let held = slide(slow(28), over: page()) { keyboard in
            GestureRouter.shared.hold(for: 0.3) {
                keyboard.state.withLock { $0.isLocked = true }
                lockedAt.withLock { $0 = now() }
            }
        }
        let since = lockedAt.withLock { $0 }
        check("a step goes out on what was just looked at, and never on what was true before the router was kept busy",
              since.isFinite && !(held.state.bar?.steps ?? []).contains { $0.time > since }, told(held))

        let lines = Log.store.lines.filter { $0.id > quiet }
        let telling = lines.filter { line in [safari.id, Apps.name(of: safari.id) ?? safari.id].contains(where: line.message.contains) }
        check("the log says that a page's seek bar was stepped and how often, and not in which app",
              telling.isEmpty && lines.contains { $0.message.contains("by the seek bar of the page in front") }
                  && lines.contains { $0.message.contains("the seek bar, 1 step forward") } && lines.contains { $0.message.contains("steps forward") },
              telling.first?.message ?? "")
    }

    /// The seek bar of a page, as macOS tells it: found among made-up things in this very process, which is asked
    /// through Accessibility. So the code that asks is the real one, and no other app hears of it.
    static func seekBarChecks(_ check: (String, Bool, String) -> Void) {
        // macOS answers about an app only once that has finished launching.
        NSApplication.shared.finishLaunching()
        let me = ProcessInfo.processInfo.processIdentifier
        let before = NSApp.accessibilityApplicationFocusedUIElement()
        defer { NSApp.setAccessibilityApplicationFocusedUIElement(before) }
        // Behind a lock screen every app says that it has no such thing. Seen on macOS 26.5.2.
        guard AXIsProcessTrusted(), !Session.isLocked else {
            return print("SKIP  the seek bar of a page: " + (Session.isLocked ? "with the Mac locked no app says it" : "no Accessibility access"))
        }

        func thing(_ role: String, _ subrole: String? = nil, _ inside: MadeUpThing...) -> MadeUpThing { MadeUpThing(role, subrole, inside) }
        /// A thing knows what it is in and does not keep that alive.
        var windows: [MadeUpThing] = []
        /// A page with these controls on it, in a window of a browser's.
        func page(_ controls: [MadeUpThing]?, _ inside: MadeUpThing...) -> MadeUpThing {
            let page = MadeUpThing("AXWebArea", nil, inside + [MadeUpThing("AXGroup", nil, controls ?? [])])
            page.controls = controls
            let window = MadeUpThing("AXWindow", "AXStandardWindow", [MadeUpThing("AXSplitGroup", nil, [MadeUpThing("AXTabGroup", nil, [page])])])
            window.setAccessibilityParent(NSApp)
            windows.append(window)
            return page
        }
        /// What is found in this process while `focused` has the keyboard.
        func sight(_ focused: MadeUpThing?) -> PageBar.Sight {
            NSApp.setAccessibilityApplicationFocusedUIElement(focused)
            return PageBar.find(in: me)
        }
        func told(_ sight: PageBar.Sight) -> String {
            switch sight {
            case let .bar(_, said): "a bar at \(said.value) of \(said.least) to \(said.most), \(said.width) wide"
            case .nothing: "nothing"
            case .unread: "unread"
            }
        }
        func volume() -> MadeUpThing { .slider(100, of: 100, says: "100% volume", width: 52) }
        func seek(_ value: Any = 25) -> MadeUpThing { .slider(value, of: 634, says: "0 Minutes 25 Seconds of 10 Minutes 34 Seconds", width: 708) }

        MadeUpThing.asked = []
        var odd: [String] = []
        // As YouTube's page was seen: buttons, the volume, and the seek bar.
        let bar = seek(), quiet = volume(), watched = page([thing("AXButton"), quiet, bar, thing("AXButton")])
        if case let .bar(found, said) = sight(watched), said == SeekBar.Said(value: 25, least: 0, most: 634, says: "0 Minutes 25 Seconds of 10 Minutes 34 Seconds", width: 708) {
            let stepped = found.step(true) && found.step(false) && found.step(true)
            bar.setAccessibilityValue(40)
            if !stepped || bar.steps != [true, false, true] || !quiet.steps.isEmpty || found.said()?.value != 40 {
                odd.append("the bar found: stepped \(bar.steps), the volume \(quiet.steps), then at \(found.said()?.value ?? .nan)")
            }
            bar.setAccessibilityValue(25)
        } else {
            odd.append("a page with a seek bar: \(told(sight(watched)))")
        }
        func expect(_ wanted: String, _ what: String, _ got: PageBar.Sight) {
            if !told(got).hasPrefix(wanted) { odd.append("\(what): \(told(got)), not \(wanted)") }
        }
        expect("a bar at 25.0 of 0.0 to 634.0", "the keyboard with a button on the page", sight(watched.first("AXButton")))
        // Two players on a page: the wider bar is the one that somebody watches.
        expect("a bar at 25.0 of 0.0 to 634.0, 708.0 wide", "two players", sight(page([.slider(5, of: 30, says: "0:05 of 0:30", width: 200), seek(), volume()])))
        // A browser that gives a slider no numbers puts its words where the number belongs, and nought at both ends.
        let wordy = MadeUpThing.slider("0:25 of 10:34", of: 0, says: nil, width: 708)
        if case let .bar(_, said) = sight(page([wordy])), let reading = SeekBar.reading(of: said), reading.position == 25, reading.length == 634 {} else {
            odd.append("a bar with words alone: \(told(sight(page([wordy]))))")
        }
        // A player in a frame has a page of its own. The page around it is asked, which finds what is in the frame too.
        let frame = thing("AXWebArea", nil, thing("AXGroup"))
        frame.controls = []
        _ = page([seek()], thing("AXScrollArea", nil, frame))
        expect("a bar at 25.0", "the keyboard in a frame", sight(frame.first("AXGroup")))
        expect("nothing", "a page with no seek bar", sight(page([volume(), thing("AXButton"), .slider(3, of: 100, says: "3%", width: 600)])))
        // What only shows where a video is cannot be stepped.
        let shown = seek()
        shown.setAccessibilityRole(.progressIndicator)
        expect("nothing", "a page whose player shows the time on a progress bar", sight(page([shown, volume()])))
        expect("nothing", "a page with no control", sight(page([])))
        expect("unread", "a page that does not say what is on it", sight(page(nil)))
        expect("unread", "nothing with the keyboard and no window", sight(nil))
        check("the seek bar of a page is found among its controls as macOS tells them: the widest slider that says two times, and that one is stepped",
              odd.isEmpty, odd.joined(separator: "; "))

        // Everything that the things on these pages were asked for. What a page is called, where it is from and what is
        // written on it are not among it, nor what its controls are called.
        let asked = MadeUpThing.asked
        check("a page is asked for the kinds of its controls and for where its sliders stand, and for no name, no address and nothing written on it",
              asked == ["AXValue", "AXValueDescription", "AXUIElementsForSearchPredicate"], asked.sorted().joined(separator: ", "))

        // A feed has a player further down that nobody has scrolled to, and its bar is the wider one here.
        let feed = page([volume(), .slider(5, of: 30, says: "0:05 of 0:30", width: 200)])
        feed.unseen = [seek()]
        // And the seek bar of this page is the 97th of its controls.
        let seen = told(sight(feed)), crowded = told(sight(page((1...96).map { _ in thing("AXButton") } + [seek()])))
        check("a page is asked for the controls that can be seen on it, 96 at most, and a seek bar that is not among them is not stepped",
              seen.hasPrefix("a bar at 5.0 of 0.0 to 30.0") && crowded == "nothing", seen + "; " + crowded)

        // The page that a bar was found on is another one than is in front by now, where somebody has gone to another tab.
        let behind = page([seek(), thing("AXButton")])
        var fronts: [Bool] = []
        if case let .bar(found, _) = sight(watched) {
            fronts.append(found.isInFront())
            NSApp.setAccessibilityApplicationFocusedUIElement(watched.first("AXButton"))
            fronts.append(found.isInFront())
            NSApp.setAccessibilityApplicationFocusedUIElement(behind.first("AXButton"))
            fronts.append(found.isInFront())
            NSApp.setAccessibilityApplicationFocusedUIElement(nil)
            fronts.append(found.isInFront())
            NSApp.setAccessibilityApplicationFocusedUIElement(watched)
            fronts.append(found.isInFront())
        }
        check("a bar says whether the page it was found on is still the one in front, and that it is not where nothing says so",
              fronts == [true, true, false, false, true], fronts.map { $0 ? "yes" : "no" }.joined(separator: ", "))

        // The address field has the keyboard, and nothing leads from it to a page. What is in the middle of the window does.
        let browsed = page([seek()]), window = windows[windows.count - 1], field = thing("AXTextField")
        field.setAccessibilityParent(window)
        window.setAccessibilityFrame(NSRect(x: 100, y: 200, width: 800, height: 600))
        let hadWindow = NSApp.accessibilityFocusedWindow(), realThingAt = PageBar.thingAt
        NSApp.setAccessibilityFocusedWindow(window)
        defer {
            NSApp.setAccessibilityFocusedWindow(hadWindow)
            PageBar.thingAt = realThingAt
        }
        // Where the window says it is, and something on its page, both as macOS hands them out.
        let app = AXUIElementCreateApplication(me), questions = Questions(within: 0.5)
        NSApp.setAccessibilityApplicationFocusedUIElement(browsed.first("AXGroup"))
        let onThePage = questions.ask(app, [kAXFocusedUIElementAttribute]).flatMap { Questions.element($0[0]) }
        let place = questions.ask(app, [kAXFocusedWindowAttribute]).flatMap { Questions.element($0[0]) }
            .flatMap { questions.ask($0, [kAXPositionAttribute, kAXSizeAttribute]) }
        var looked: [(x: Float, y: Float)] = []
        PageBar.thingAt = { _, x, y in
            looked.append((x, y))
            return onThePage
        }
        let withThePage = told(sight(browsed.first("AXGroup"))), unasked = looked.isEmpty
        let byTheMiddle = told(sight(field))
        PageBar.thingAt = { _, _, _ in nil }
        let withNothingThere = told(sight(field))
        var middle = "the window does not say where it is"
        if let place, let corner = Questions.point(place[0]), let size = Questions.size(place[1]), size.width == 800, size.height == 600 {
            middle = looked.map { "\($0.x - Float(corner.x)), \($0.y - Float(corner.y))" }.joined(separator: "; ")
        }
        check("where the address field has the keyboard, the page is the one in the middle of the window, and where the page has it, nothing is looked for there",
              onThePage != nil && withThePage.hasPrefix("a bar at 25.0") && unasked && byTheMiddle.hasPrefix("a bar at 25.0") && middle == "400.0, 300.0"
                  && withNothingThere == "unread", "\(withThePage), asked \(unasked ? "nowhere" : "somewhere"); \(byTheMiddle), asked at \(middle) of the window; \(withNothingThere)")

        // Chromium describes no page until something that reads the screen has asked, and in some versions what does it
        // is the app itself being asked what kind of thing it is. The look before a key asks that, and the page is looked
        // for before it.
        let ownClass: AnyClass = object_getClass(NSApp)!
        CountingApplication.askedForItsKind = 0
        object_setClass(NSApp, CountingApplication.self)
        let withTheAppAsked = told(sight(watched))
        object_setClass(NSApp, ownClass)
        check("before its page is looked for, the app itself is asked what kind of thing it is, as it is before a key",
              withTheAppAsked.hasPrefix("a bar at 25.0") && CountingApplication.askedForItsKind > 0,
              "\(withTheAppAsked), the app asked \(CountingApplication.askedForItsKind) times")

        // Four sliders that take 0.24 s each to say where they stand.
        let slow = (1...4).map { _ in seek() }
        slow.forEach { $0.delay = 0.24 }
        let asking = ProcessInfo.processInfo.systemUptime
        let said = told(sight(page(slow)))
        let took = ProcessInfo.processInfo.systemUptime - asking
        check("an app has half a second for all the questions about its page together", said == "unread" && took < 0.85, "\(said) after \(took) s")
    }
}

/// The self-test's own app for as long as one check looks at it, to count how often it is asked what kind of thing it is.
private final class CountingApplication: NSApplication {
    static var askedForItsKind = 0

    override func accessibilityRole() -> NSAccessibility.Role? {
        Self.askedForItsKind += 1
        return super.accessibilityRole()
    }
}
#endif
