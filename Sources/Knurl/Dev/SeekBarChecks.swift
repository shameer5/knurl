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

        // The same where it is a step that such a bar refuses: it took the first, said nothing new, and takes no other.
        var refusing = page(silent)
        refusing.onStep = { made in
            if made == 1 { (SeekKeys.keyboard as? MadeUpKeyboard)?.state.withLockUnchecked { $0.bar?.takesSteps = false } }
        }
        let refusedSecond = slide([32], rest: 0.9, over: refusing)
        let afterRefusal = slide([32], rest: 0, over: refusing, afterAnother: true)
        check("a bar that refused a step before it had answered a single one is not tried again for that video either",
              refusedSecond.steps == [true, true] && refusedSecond.state.pressed.isEmpty && afterRefusal.steps.isEmpty && afterRefusal.state.pressed == "→→→→",
              told(refusedSecond) + "; " + told(afterRefusal))
        // Two of those are no sign of a browser that carries out no step either. And one that had answered before it
        // refused a step is tried again, like one that went after it had answered.
        var refusingToo = refusing, refusingLater = page()
        refusingToo.bar?.length = 500
        refusingLater.onStep = refusing.onStep
        _ = slide([32], rest: 0.9, over: refusingToo, afterAnother: true)
        let refusedLater = slide(slow(28), rest: 0.3, over: refusingLater, afterAnother: true)
        let triedAgain = slide(slow(8), rest: 0.3, over: page(), afterAnother: true)
        check("two bars that refused a step before they had answered do not leave a browser to its keys, and a bar that refused one after it had answered is tried again at the next slide",
              refusedLater.state.searches == 1 && refusedLater.steps == [true, true] && refusedLater.state.pressed.isEmpty
                  && triedAgain.steps == [true] && triedAgain.state.pressed.isEmpty, told(refusedLater) + "; " + told(triedAgain))

        var late = page()
        late.unread = 2
        let described = slide(slow(28), over: late)
        late.unread = 100
        let never = slide([32], rest: 0.9, over: late)
        check("a browser that has not described its page yet is asked again for half a second, and then the keys do it",
              described.steps == [true, true, true] && described.state.searches == 3 && never.steps.isEmpty && never.state.pressed == "→→→→"
                  && (5...7).contains(never.state.searches), "\(told(described)), asked \(described.state.searches) times; \(told(never)), asked \(never.state.searches) times")

        var wrongly: [String] = []
        func expect(_ what: String, _ steps: [Bool], _ note: String?, _ got: Outcome, searches: Int? = nil, pages: Int? = nil) {
            if got.steps != steps || !got.state.pressed.isEmpty || got.note != note.map(said) || searches.map({ $0 != got.state.searches }) ?? false
                || pages.map({ $0 != got.state.pageChecks }) ?? false {
                wrongly.append("\(what): \(told(got)), asked \(got.state.searches) times for its page and \(got.state.pageChecks) times which page is in front")
            }
        }
        var state = page()
        state.isLocked = true
        expect("a locked Mac", [], "Nothing to scrub", slide([32], rest: 0, over: state), searches: 0)
        state = page()
        state.isInFront = false
        expect("another app in front by the time it is asked", [], "Nothing to scrub", slide([32], rest: 0, over: state), searches: 0)
        // The first step is made after 5 mm and the second after 15. Midway the finger has come 14. Before the first
        // step the bar was asked whether its page is the one in front. After what happens midway it is not asked again.
        expect("another app in front midway", [true], "the app is not in front any more", slide(slow(28), over: page()) { $0.state.withLock { $0.isInFront = false } }, pages: 1)
        expect("locked midway", [true], "Nothing to scrub", slide(slow(28), over: page()) { $0.state.withLock { $0.isLocked = true } }, pages: 1)
        for (what, change) in [("switched off midway", { $0.seekKeyApps = [] }), ("Knurl switched off midway", { $0.enabled = false }),
                               ("the edge given another job under the finger", { $0.bottomEdge = .volume }),
                               ("a player picked under the finger", { $0.playbackPlayer = Player.all[0].id })] as [(String, (inout KnurlSettings) -> Void)] {
            expect(what, [true], "Nothing to scrub", slide(slow(28), over: page()) { _ in
                var other = settings
                change(&other)
                GestureRouter.shared.apply(other)
            }, pages: 1)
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

        // Another app comes to the front as the first step is made, as a page is asked for that its browser has not
        // described yet, and as a bar says that its page is not the one in front. The browser is behind it then, and
        // nothing more is asked of it: not where its bar stands, not for its page again, and not what the page in front
        // shows.
        var leaving = page()
        leaving.onStep = { _ in (SeekKeys.keyboard as? MadeUpKeyboard)?.state.withLockUnchecked { ($0.isInFront, $0.reads) = (false, 0) } }
        let left = slide(slow(28), over: leaving)
        var undescribed = page()
        (undescribed.unread, undescribed.leavesAtSearch) = (10, 1)
        let behindBy = slide(slow(28), over: undescribed)
        var turning = page()
        turning.leavesAtPageCheck = 2
        let turned = slide(slow(28), over: turning) { $0.state.withLockUnchecked { $0.pageIsInFront = false } }
        check("an app that is not in front any more is asked nothing more: not where its bar stands after a step, not again for a page it has not described, and not what the page in front shows",
              left.steps == [true] && left.state.reads == 0 && left.state.pressed.isEmpty && behindBy.state.searches == 1 && behindBy.steps.isEmpty && behindBy.state.pressed.isEmpty
                  && turned.steps == [true] && turned.state.pageChecks == 2 && turned.state.searches == 1 && turned.state.pressed.isEmpty,
              "after the step its bar was asked \(left.state.reads) times, \(told(left)); asked for its page \(behindBy.state.searches) times, \(told(behindBy)); "
                  + "with its bar's page behind another, asked for a page \(turned.state.searches) times, \(told(turned))")

        // The app may go behind another between the look at it and the question that the look was for: here as its bar
        // says where the video is before the first step, and as its page is looked through for a bar that says
        // nothing. It is looked at again before the next question, and that one is not asked then: which page is in
        // front, and whether that bar's page is.
        var leavingAsAsked = page()
        leavingAsAsked.onRead = { asked in
            if asked == 1 { (SeekKeys.keyboard as? MadeUpKeyboard)?.state.withLockUnchecked { $0.isInFront = false } }
        }
        let leftAsAsked = slide(slow(28), over: leavingAsAsked)
        check("an app that went behind another as its bar said where the video is, is not asked which page is in front",
              leftAsAsked.state.reads == 1 && leftAsAsked.steps.isEmpty && leftAsAsked.state.pageChecks == 0 && leftAsAsked.state.pressed.isEmpty,
              "its bar asked \(leftAsAsked.state.reads) times, and the app asked which page is in front \(leftAsAsked.state.pageChecks) times, \(told(leftAsAsked))")
        var leavingAsSought = page()
        leavingAsSought.leavesAtSearch = 2
        let leftAsSought = slide(slow(8), over: leavingAsSought) { $0.state.withLockUnchecked { $0.bar = nil } }
        check("an app that went behind another as its page was looked through for a bar that says nothing is not asked whether that bar's page is in front",
              leftAsSought.state.searches == 2 && leftAsSought.state.pageChecks == 0 && leftAsSought.state.pressed.isEmpty,
              "its page looked through \(leftAsSought.state.searches) times and asked \(leftAsSought.state.pageChecks) times whether the bar's page is in front, \(told(leftAsSought))")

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
        // A browser that never calls a page the same twice. Every bar seems to be on a page behind another, and is
        // found again on the page in front where it last said it stands: the same bar. The slide goes on as over any
        // other browser, its steps are measured, and a flick goes out in runs.
        var unnamed = page(plays: false)
        unnamed.neverCallsAPageTheSame = true
        let anew = slide(slow(28), over: unnamed), anewFlick = slide(slow(28) + [40], over: unnamed)
        check("a browser that never calls a page the same twice is stepped like any other, and its page is looked through once for every step that goes by itself and every run",
              anew.steps == [true, true, true] && anew.state.pressed.isEmpty && anew.off.map { abs($0) < 0.01 } == true && anew.state.searches == 1 + anew.state.pageChecks
                  && anewFlick.steps.count == flick.steps.count && anewFlick.off.map { abs($0) < 0.01 } == true,
              "\(told(anew)), its page looked through \(anew.state.searches) times and asked for \(anew.state.pageChecks) times; \(anewFlick.steps.count) steps of a flick that is \(flick.steps.count) elsewhere")
        // And one in which every look at the page in front finds the bar of yet another video as long. Nobody could
        // step that, and nobody goes on looking: the second such in a row, with no step between them, ends the slide.
        var restless = unnamed
        restless.standsFurtherAtSearch = 10
        let lookedAt = slide(slow(28), rest: 0.9, over: restless)
        let calmAgain = slide(slow(8), rest: 0.3, over: page(), afterAnother: true)
        check("a browser that shows another bar at every look is not looked at for ever: the slide ends, no key is pressed, and the bar is not given up for it",
              lookedAt.steps.isEmpty && lookedAt.state.pressed.isEmpty && lookedAt.state.searches == 3 && calmAgain.steps == [true] && calmAgain.state.pressed.isEmpty,
              "\(told(lookedAt)), its page looked through \(lookedAt.state.searches) times; \(told(calmAgain))")
        // A page may make its seek bar anew, as one does that draws its controls again. What stood for the bar until
        // then says nothing from there on, on the same page. The bar is looked for again, found where it stood and
        // asked there. Here that happens after the first step and again after the second.
        var remade = page(plays: false)
        remade.onStep = { made in
            guard made <= 2 else { return }
            (SeekKeys.keyboard as? MadeUpKeyboard)?.state.withLockUnchecked { $0.barsMade += 1 }
        }
        let anewTwice = slide(slow(28), over: remade)
        check("a bar that its page makes anew after a step says nothing where it was, is found where it stood and asked there, and the slide goes on",
              anewTwice.steps == [true, true, true] && anewTwice.state.pressed.isEmpty && anewTwice.off.map { abs($0) < 0.01 } == true && anewTwice.state.searches == 3,
              "\(told(anewTwice)), its page looked through \(anewTwice.state.searches) times")
        // The same where the app calls the page something else by then as well.
        remade.neverCallsAPageTheSame = true
        let anewElsewhere = slide(slow(28), over: remade)
        check("and so where its app calls the page something else by then",
              anewElsewhere.steps == [true, true, true] && anewElsewhere.state.pressed.isEmpty && anewElsewhere.off.map { abs($0) < 0.01 } == true, told(anewElsewhere))
        // A page that makes its bar anew every time the bar is asked: what stood for the bar says nothing, and a look
        // at the page finds one where it stood. Nobody could step that, and nobody goes on looking: after the second
        // look in a row with no step between them, a bar that says nothing there either is gone. No step went to it,
        // so the next slide asks the page again.
        var everAnew = page()
        everAnew.onRead = { _ in (SeekKeys.keyboard as? MadeUpKeyboard)?.state.withLockUnchecked { $0.barsMade += 1 } }
        let soughtTwice = slide(slow(28), rest: 0.9, over: everAnew)
        let foundAfterThat = slide(slow(8), rest: 0.3, over: page(), afterAnother: true)
        check("a page that makes its bar anew every time the bar is asked is not looked through for ever: the slide ends, no key is pressed, and the bar is not given up for it",
              soughtTwice.steps.isEmpty && soughtTwice.state.pressed.isEmpty && soughtTwice.state.searches == 3
                  && foundAfterThat.steps == [true] && foundAfterThat.state.pressed.isEmpty,
              "\(told(soughtTwice)), its page looked through \(soughtTwice.state.searches) times; \(told(foundAfterThat))")
        // A page may also put its bar away while the finger rests, as one does that hides its controls. No step has
        // gone to that bar, so nothing is known against it, and the next slide asks the page again.
        let putAway = slide(slow(8), over: page()) { $0.state.withLockUnchecked { $0.bar = nil } }
        let afterItWasPutAway = slide(slow(8), rest: 0.3, over: page(), afterAnother: true)
        check("a bar that its page puts away before a step has gone to it ends the slide with no key, and is tried again at the next",
              putAway.state.searches == 2 && putAway.state.pressed.isEmpty && afterItWasPutAway.steps == [true] && afterItWasPutAway.state.pressed.isEmpty,
              "its page looked through \(putAway.state.searches) times, \(told(putAway)); \(told(afterItWasPutAway))")
        // Three pages come to the front one after another, each as the bar before it makes its first step, and each
        // with a video as long whose bar says something else. Each is stepped as it comes: the bars that were taken
        // up are counted from the last step, and not over the whole slide.
        let turns = OSAllocatedUnfairLock(initialState: 0)
        var leafing = page(plays: false)
        leafing.onStep = { made in
            guard made == 1, turns.withLock({ $0 += 1; return $0 }) <= 3 else { return }
            (SeekKeys.keyboard as? MadeUpKeyboard)?.state.withLockUnchecked { $0.turn(to: .init()) }
        }
        let leafed = slide(slow(58), rest: 0.9, over: leafing)
        let each = (0...2).map { leafed.state.behind[$0]?.steps.count ?? 0 } + [leafed.state.bar?.steps.count ?? 0]
        check("pages that come to the front one after another, each with a video as long, are each stepped as they come",
              each.prefix(3) == [1, 1, 1] && each[3] >= 1 && leafed.state.pressed.isEmpty, "\(each.map(String.init).joined(separator: ", ")) steps; \(told(leafed))")
        // After its first three steps the flick goes out in runs of ten.
        let runs = (flick.steps.count - 3 + SteppedSlide.most - 1) / SteppedSlide.most
        check("the page in front is asked for before every step that goes by itself and once before every run",
              forward.state.pageChecks == 3 && (3 + runs...3 + runs + 1).contains(flick.state.pageChecks),
              "\(forward.state.pageChecks) times for 3 steps, \(flick.state.pageChecks) times for \(flick.steps.count), which are \(runs) runs after the first three")

        // A browser that is busy for a moment is slow, and its bar is not gone for that.
        var sluggish = MadeUpKeyboard.Bar(), frozen = MadeUpKeyboard.Bar(), heavy = MadeUpKeyboard.Bar()
        (sluggish.slowReads, frozen.slowReads, heavy.slowSteps) = (1, 100, 1)
        let once = slide(slow(28), rest: 0.9, over: page(sluggish))
        let stuck = slide(slow(28), rest: 0.9, over: page(frozen))
        let thawed = slide(slow(8), rest: 0.3, over: page(), afterAnother: true)
        check("a bar that is slow to say where its video is, is asked once more and not taken to be gone; one that stays slow ends the slide after the second question, and is tried again at the next",
              once.steps == [true, true, true] && once.state.pressed.isEmpty && stuck.steps.isEmpty && stuck.state.pressed.isEmpty
                  && stuck.state.bar?.slowReads == 98 && thawed.steps == [true] && thawed.state.pressed.isEmpty,
              [once, stuck, thawed].map(told).joined(separator: "; ") + "; the one that stayed slow was asked \(100 - (stuck.state.bar?.slowReads ?? 100)) times")
        let slowStep = slide([32], rest: 0.9, over: page(heavy))
        let afterSlowStep = slide(slow(8), rest: 0.3, over: page(), afterAnother: true)
        check("a step that the page is slow to take ends the slide with no step more and no key, and the bar is tried again at the next slide",
              slowStep.steps == [true] && slowStep.state.pressed.isEmpty && afterSlowStep.steps == [true] && afterSlowStep.state.pressed.isEmpty,
              told(slowStep) + "; " + told(afterSlowStep))
        // A page that is too slow at every slide would end each one after a step, and no key would ever do it instead.
        _ = slide([32], rest: 0.9, over: page(heavy), afterAnother: true)
        let keptUp = slide(slow(8), rest: 0.3, over: page(), afterAnother: true)
        _ = slide([32], rest: 0.9, over: page(heavy), afterAnother: true)
        // A slide that is too short for a step says nothing about how fast the page is.
        let tooShort = slide(slow(2), rest: 0.1, over: page(), afterAnother: true)
        let slowAgain = slide([32], rest: 0.9, over: page(heavy), afterAnother: true)
        let leftToKeys = slide([32], rest: 0, over: page(), afterAnother: true)
        check("a bar whose page was too slow at two slides running is left to the keys from then on, and only a slide that it kept up with in between starts the count again",
              keptUp.steps == [true] && tooShort.steps.isEmpty && slowAgain.steps == [true] && leftToKeys.steps.isEmpty && leftToKeys.state.pressed == "→→→→",
              [keptUp, tooShort, slowAgain, leftToKeys].map(told).joined(separator: "; "))

        // A bar that stays slow to say where its video is ends every slide before a step, and no key would ever do it
        // instead. After two such slides running the keys do. And a page that is too busy to say where its bar stands
        // is not looked through for the bar on top of that.
        let frozenOnce = slide(slow(28), rest: 0.9, over: page(frozen))
        _ = slide(slow(28), rest: 0.9, over: page(frozen), afterAnother: true)
        let keysForFrozen = slide([32], rest: 0, over: page(), afterAnother: true)
        check("a bar that was too slow to say where its video is at two slides running is left to the keys as well, and its page is not looked through for it",
              frozenOnce.steps.isEmpty && frozenOnce.state.searches == 1 && keysForFrozen.steps.isEmpty && keysForFrozen.state.pressed == "→→→→",
              "\(told(frozenOnce)), its page looked through \(frozenOnce.state.searches) times; \(told(keysForFrozen))")

        // After a step a page may be busy for a moment. A question that comes then waits, and comes back empty.
        var busy = MadeUpKeyboard.Bar()
        (busy.lag, busy.busyAfter) = (0.1, 2)
        let waited = slide(slow(28), rest: 0.9, over: page(busy))
        check("the time that a page was too busy to say anything is not taken from what its bar gets to answer a step in",
              waited.steps == [true, true, true] && waited.state.pressed.isEmpty, told(waited))

        // A page that goes behind another may take its bar along: asked there, the bar says nothing any more. It has
        // not failed for that, and it is stepped again when its page is back in front.
        var unhurried = MadeUpKeyboard.Bar()
        unhurried.lag = 0.5
        var tabbed = page(unhurried)
        tabbed.behindAreGone = true
        let wentBehind = slide(slow(28), over: tabbed) { $0.state.withLockUnchecked { $0.turn(to: nil) } }
        let inFrontAgain = slide(slow(8), rest: 0.3, over: page(), afterAnother: true)
        check("a bar that is gone because its page went behind another, before it had answered a step, is stepped again when the page is back",
              steps(wentBehind) == "1 and 0 steps" && wentBehind.state.pressed.isEmpty && inFrontAgain.steps == [true] && inFrontAgain.state.pressed.isEmpty,
              "\(steps(wentBehind)), \(told(wentBehind)); \(told(inFrontAgain))")

        // The same film in another tab, at another place in it. The bar of the page behind says nothing any more.
        var furtherOn = MadeUpKeyboard.Bar()
        furtherOn.video = 480
        tabbed = page()
        tabbed.behindAreGone = true
        let taken = slide(slow(40), over: tabbed) { $0.state.withLockUnchecked { $0.turn(to: furtherOn) } }
        let takenAgain = slide(slow(8), rest: 0.3, over: page(furtherOn), afterAnother: true)
        check("where another page in front shows a video as long, its bar is the one that is stepped from there on, and where it stands is not measured against the bar before",
              steps(taken) == "2 and 2 steps" && taken.state.pressed.isEmpty && taken.off.map { abs($0) <= 1.5 } == true
                  && takenAgain.steps == [true] && takenAgain.state.pressed.isEmpty, "\(steps(taken)), \(told(taken)); \(told(takenAgain))")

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
        // The finger rests while the bar is given up, and then goes on for 18 mm, which are two keys.
        let fadedAndOn = slide(slow(28) + Array(repeating: 0, count: 60) + slow(18), rest: 0.5, over: page(fading))
        check("a bar that stops answering before anybody knows how far its steps go is left to the keys in that slide, which press what the finger does from there on and nothing that the bar has done, and it is tried again at the next",
              faded.steps == [true, true, true] && faded.state.pressed.isEmpty && fadedAndOn.steps == [true, true, true] && fadedAndOn.state.pressed == "→→"
                  && recovered.steps == [true] && recovered.state.pressed.isEmpty, [faded, fadedAndOn, recovered].map(told).joined(separator: "; "))

        // From one end of the edge to the other with the level under the finger, over a film: 1,350 steps are owed. The
        // finger lifts after 0.3 s, and `then` is told the number of each step as it is made.
        var far = settings
        far.slideMode = .absolute
        let shown = OSAllocatedUnfairLock(initialState: [Double]())
        GestureRouter.shared.shownAfterLift = { place in shown.withLock { $0.append(place) } }
        defer { GestureRouter.shared.shownAfterLift = nil }
        func flicked(over bar: MadeUpKeyboard.Bar? = nil, then: ((Int) -> Void)? = nil) -> (keyboard: MadeUpKeyboard, liftedAt: Double) {
            let filmed = MadeUpKeyboard()
            var film = page(bar ?? long, plays: false)
            film.onStep = then
            filmed.state.withLockUnchecked { $0 = film }
            SeekKeys.keyboard = filmed
            Players.queue.sync { (Players.video, Players.bars) = (VideoMemory(), BarMemory()) }
            GestureRouter.shared.apply(far)
            GestureRouter.shared.handle([.slideBegan(.bottom, position: 0.05)])
            Thread.sleep(forTimeInterval: 0.01)
            GestureRouter.shared.handle([.slideChanged(.bottom, delta: 60 * mm, position: 0.95)])
            pump(0.3)
            shown.withLock { $0 = [] }
            GestureRouter.shared.handle([.slideEnded(.bottom)])
            GestureRouter.shared.flush()
            return (filmed, now())
        }
        func settle() {
            GestureRouter.shared.flush()
            Players.queue.sync {}
            GestureRouter.shared.flush()
        }
        let (alone, liftedAt) = flicked()
        pump(SteppedSlide.runOn + 0.6)
        settle()
        let ranOn = alone.state.withLockUnchecked { $0.bar }, places = shown.withLock { $0 }
        let lastStep = (ranOn?.steps.last?.time ?? liftedAt) - liftedAt
        check("steps that are counted go out for three seconds after the finger has lifted, and no run begins after that",
              (ranOn?.steps.count ?? 0) > 100 && lastStep > SteppedSlide.runOn - 0.5 && lastStep < SteppedSlide.runOn + 0.2,
              String(format: "%d steps, the last one %.2f s after the lift", ranOn?.steps.count ?? 0, lastStep))
        check("for as long as steps go out after the lift the overlay is told where the video is about to be, and at the end where it is: what was let go is not left on the meter",
              places.count > 5 && places.first.map { $0 > (ranOn?.video ?? 0) + 1000 } == true && places.last.map { abs($0 - (ranOn?.video ?? -1)) < 0.01 } == true,
              String(format: "told %d times, at first %.0f s and at last %.0f s, with the video at %.0f s", places.count, places.first ?? -1, places.last ?? -1, ranOn?.video ?? -1))

        // As the 48th step is made, in the middle of a run of ten, another slide begins and is over at once: nobody is
        // under a finger when that run would be over.
        let (stopped, _) = flicked { made in
            guard made == 48 else { return }
            shown.withLock { $0 = [] }
            GestureRouter.shared.handle([.slideBegan(.bottom, position: 0.5), .slideEnded(.bottom)])
        }
        pump(0.6)
        settle()
        let more = stopped.state.withLockUnchecked { $0.bar?.steps.count ?? 0 } - 48, toldSince = shown.withLock { $0.count }
        check("a slide that begins ends the stepping of the one before at its very next step, however short it is, and the overlay is not that one's any more",
              (0...1).contains(more) && toldSince == 0, "\(more) steps after the 48th, and the overlay told \(toldSince) times")
        // A slide for a level counts like any other. It begins as the third step is made, which goes by itself, under
        // the finger still. Nothing is set by it: it is over before it moves.
        let (levelled, _) = flicked { made in
            guard made == 3 else { return }
            shown.withLock { $0 = [] }
            GestureRouter.shared.handle([.slideBegan(.right, position: 0.5), .slideEnded(.right)])
        }
        pump(0.3)
        settle()
        let afterLevel = levelled.state.withLockUnchecked { $0.bar?.steps.count ?? 0 } - 3, toldAfterLevel = shown.withLock { $0.count }
        check("a slide for a level ends the stepping too, and what the step before it did is not put on the overlay",
              afterLevel == 0 && toldAfterLevel == 0, "\(afterLevel) steps after the third, and the overlay told \(toldAfterLevel) times")
        // And where the finger is still down as such a step is made: the third of a slow slide, which goes by
        // itself with the meter up. The slide for a level takes the finger from it, and the step is counted after
        // that. What it did is not put on the overlay, which is the level's by now.
        var underTheFinger = page()
        underTheFinger.onStep = { made in
            guard made == 3 else { return }
            shown.withLock { $0 = [] }
            GestureRouter.shared.handle([.slideBegan(.right, position: 0.5), .slideEnded(.right)])
        }
        let takenAway = slide(slow(28), rest: 0.4, over: underTheFinger)
        let toldOnceTaken = shown.withLock { $0.count }
        check("what a step did that was made under the finger as a slide for a level began is not put on the overlay either",
              takenAway.steps == [true, true, true] && toldOnceTaken == 0, "\(told(takenAway)), and the overlay told \(toldOnceTaken) times")
        // The same as a step is being read back: the bar is not asked where that one took the video.
        var asked = MadeUpKeyboard.Bar()
        asked.lag = 0.25
        var interrupted = page(asked)
        interrupted.onStep = { _ in
            (SeekKeys.keyboard as? MadeUpKeyboard)?.state.withLockUnchecked { $0.reads = 0 }
            GestureRouter.shared.handle([.slideBegan(.bottom, position: 0.5), .slideEnded(.bottom)])
        }
        let cutShort = slide(slow(8), rest: 0.4, over: interrupted)
        check("once another slide has begun, the bar of the one before is not asked where its last step took the video",
              cutShort.steps == [true] && cutShort.state.reads <= 1, "\(told(cutShort)), asked \(cutShort.state.reads) times after the step")

        // The app may take its time to say which page is in front. A step that waited for that is not made either
        // once another slide has begun: here one for a level, which is over before it moves.
        func levelSlide() { GestureRouter.shared.handle([.slideBegan(.right, position: 0.5), .slideEnded(.right)]) }
        var dawdling = page()
        dawdling.pageCheckTakes = 0.15
        dawdling.onPageCheck = { _ in levelSlide() }
        let overtaken = slide(slow(8), rest: 0.4, over: dawdling)
        check("a step that waited for the app to say which page is in front is not made once another slide has begun",
              overtaken.steps.isEmpty && overtaken.state.pressed.isEmpty, told(overtaken))
        // A bar that says nothing is looked for on the page in front. Not once another slide has begun: here as the
        // bar is asked where its first step took the video, which it does not say, because its page has made it anew.
        var mute = page()
        mute.readTakes = 0.15
        mute.onStep = { _ in (SeekKeys.keyboard as? MadeUpKeyboard)?.state.withLockUnchecked { $0.barsMade += 1 } }
        mute.onRead = { asked in if asked == 2 { levelSlide() } }
        let unsought = slide(slow(8), rest: 0.5, over: mute)
        check("a bar that says nothing is not looked for on the page in front once another slide has begun",
              unsought.steps == [true] && unsought.state.searches == 1, "\(told(unsought)), its page looked through \(unsought.state.searches) times")
        // The steps of a flick end early where the app goes behind another, here as the 48th is made. What was
        // still owed is let go there as well, and the steps of the run that did go out are counted.
        let (wentBehindMidway, _) = flicked { made in
            guard made == 48 else { return }
            (SeekKeys.keyboard as? MadeUpKeyboard)?.state.withLockUnchecked { $0.isInFront = false }
        }
        pump(0.6)
        settle()
        let leftAt = wentBehindMidway.state.withLockUnchecked { $0.bar?.video ?? -1 }, toldLast = shown.withLock { $0.last }
        check("where the steps of a flick end early because the app went behind another, the overlay is told last where the video is",
              toldLast.map { abs($0 - leftAt) < 0.01 } == true, String(format: "told %.0f s last, with the video at %.0f s", toldLast ?? -1, leftAt))
        // The 48th step is one that the page is slow to take, in the middle of a run of ten. No step is sent after it.
        // The steps of the run that went out before it are counted, and the late one is not: it may still arrive, as
        // it does here, and nobody can tell.
        let (lateMidway, _) = flicked { made in
            guard made == 47 else { return }
            (SeekKeys.keyboard as? MadeUpKeyboard)?.state.withLockUnchecked { $0.bar?.slowSteps = 1 }
        }
        pump(0.6)
        settle()
        let lateAt = lateMidway.state.withLockUnchecked { $0.bar?.video ?? -1 }, toldOfLate = shown.withLock { $0.last }
        check("where the steps of a run end early because the page was slow to take one, the overlay is told last where the steps before that one took the video",
              toldOfLate.map { abs($0 - (lateAt - 5)) < 0.01 } == true,
              String(format: "told %.0f s last, with the video at %.0f s after a late step that arrived all the same", toldOfLate ?? -1, lateAt))
        // The same where the bar goes as the 48th step is sent to it: its page has put it away.
        let (wentMidway, _) = flicked { made in
            guard made == 47 else { return }
            (SeekKeys.keyboard as? MadeUpKeyboard)?.state.withLockUnchecked { $0.bar?.goneAfter = 47 }
        }
        pump(0.6)
        settle()
        let wentAt = wentMidway.state.withLockUnchecked { $0.bar?.video ?? -1 }, toldAsItWent = shown.withLock { $0.last }
        check("where the steps of a run end early because the bar went, the overlay is told last where the video is",
              toldAsItWent.map { abs($0 - wentAt) < 0.01 } == true, String(format: "told %.0f s last, with the video at %.0f s", toldAsItWent ?? -1, wentAt))
        // And where the bar is gone as it is asked where its third step took the video, with the finger gone: what
        // the finger pointed to is not owed to a bar that is not there. The bar takes a fifth of a second to answer
        // each of the first two steps, so its first answer is in before the finger lifts, 0.3 s after the slide
        // began, and the third step goes out after that. This leans on the clock by some 80 ms either way.
        var stowed = long
        (stowed.lag, stowed.goneAfter) = (0.2, 3)
        let (wentAsAsked, _) = flicked(over: stowed)
        pump(1)
        settle()
        let goneAt = wentAsAsked.state.withLockUnchecked { $0.bar?.video ?? -1 }, toldOfGone = shown.withLock { $0.last }
        check("where the bar is gone as it is asked where a step took the video, the overlay is told last where the video is",
              goneAt == 115 && toldOfGone.map { abs($0 - goneAt) < 0.01 } == true,
              String(format: "told %.0f s last, with the video at %.0f s", toldOfGone ?? -1, goneAt))
        // Where the finger points to a place, a page that makes its bar anew after every step, and whose steps go
        // 10 s: the bar that is found again 10 s on is the one that was stepped, and no other video's. The finger
        // points at 126.8 s, and of 120 s and 130 s the nearer is where the video is left.
        var tenner = MadeUpKeyboard.Bar()
        (tenner.says, tenner.stride, tenner.lag) = (100, 10, 0)
        var redrawn = page(tenner, plays: false)
        redrawn.onStep = { _ in (SeekKeys.keyboard as? MadeUpKeyboard)?.state.withLockUnchecked { $0.barsMade += 1 } }
        settings.slideMode = .absolute
        let pointed = slide([1], rest: 1.2, over: redrawn)
        settings.slideMode = .relative
        check("where the finger points to a place, a bar that its page makes anew after every step is known again by where the step took it, and the video is left at the nearer place",
              pointed.steps == [true, true, true] && pointed.video == 130 && pointed.off.map { abs($0) < 0.01 } == true && pointed.state.pressed.isEmpty,
              "\(told(pointed)), the video at \(pointed.video) s")
        // A page that lets nobody skip ahead puts the video back once its bar has said where a step took it. The bar
        // says so before the next step, which is something else that has moved the video: that is followed three
        // times under a finger that rests, so four steps go out and no more.
        var stubborn = MadeUpKeyboard.Bar()
        (stubborn.says, stubborn.lag) = (100, 0)
        var forbidding = page(stubborn, plays: false)
        forbidding.onRead = { _ in
            (SeekKeys.keyboard as? MadeUpKeyboard)?.state.withLockUnchecked {
                guard let says = $0.bar?.says, says != 100 else { return }
                $0.bar?.video = 100
                $0.bar?.says = 100
            }
        }
        settings.slideMode = .absolute
        let putBack = slide([1], rest: 1.2, over: forbidding)
        settings.slideMode = .relative
        check("where the finger points to a place, a page that puts the video back after every step is stepped four times and no more",
              putBack.steps == [true, true, true, true] && putBack.video == 100 && putBack.state.pressed.isEmpty,
              "\(told(putBack)), the video at \(putBack.video) s")
        // A video that plays comes to its end under a finger that rests: one step, of 10 s on this page, takes it
        // from 622 s to within two seconds of its end at 634 s. From then on nobody steps it, so a finger that
        // moves on is owed nothing, and the meter stays at the end, where the video is. It does not go where no
        // step takes the video. The finger moves on a second after the video has ended, and that is how far this
        // leans on the clock.
        var nearItsEnd = MadeUpKeyboard.Bar()
        (nearItsEnd.video, nearItsEnd.says, nearItsEnd.stride) = (622, 622, 10)
        let ended = slide(slow(6) + Array(repeating: 0, count: 300) + slow(-20), rest: 0.3, over: page(nearItsEnd))
        check("once a video has played to its end under the finger, a finger that moves on moves neither the video nor the meter",
              ended.steps == [true] && ended.off.map { abs($0) < 0.5 } == true && ended.state.pressed.isEmpty, told(ended))
        // An app that is too busy to say which page is in front is too slow like a page that is slow to take a step:
        // after two slides that ended so, the keys do it.
        var absent = page()
        absent.busyAtPageChecks = 1
        let lateLook = slide([32], rest: 0.9, over: absent)
        _ = slide([32], rest: 0.9, over: absent, afterAnother: true)
        let keysInstead = slide([32], rest: 0, over: page(), afterAnother: true)
        check("an app that was too slow to say which page is in front at two slides running leaves the bar to the keys as well",
              lateLook.steps.isEmpty && lateLook.state.pressed.isEmpty && keysInstead.steps.isEmpty && keysInstead.state.pressed == "→→→→",
              "\(told(lateLook)); \(told(keysInstead))")
        // The same where it is a bar that says nothing whose page the app is too slow to speak of: here one that its
        // page has put away before a step.
        var mislaid = page()
        mislaid.busyAtPageChecks = 1
        let slowToSay = slide(slow(8), rest: 0.9, over: mislaid) { $0.state.withLockUnchecked { $0.bar = nil } }
        _ = slide(slow(8), rest: 0.9, over: mislaid, afterAnother: true) { $0.state.withLockUnchecked { $0.bar = nil } }
        let keysForSilent = slide([32], rest: 0, over: page(), afterAnother: true)
        check("an app that was too slow to say whether the page of a bar that says nothing is in front, at two slides running, leaves the bar to the keys as well",
              slowToSay.state.pageChecks == 1 && slowToSay.state.pressed.isEmpty && keysForSilent.steps.isEmpty && keysForSilent.state.pressed == "→→→→",
              "asked \(slowToSay.state.pageChecks) times whether the bar's page is in front, \(told(slowToSay)); \(told(keysForSilent))")
        // A slide that the bar answered shows that its page is not too slow, though the next slide cut it off: here
        // as its second step is made.
        _ = slide([32], rest: 0.9, over: page(heavy))
        var cutOff = page()
        cutOff.onStep = { made in if made == 2 { levelSlide() } }
        let answeredAndCut = slide(slow(28), rest: 0.4, over: cutOff, afterAnother: true)
        _ = slide([32], rest: 0.9, over: page(heavy), afterAnother: true)
        let countedAnew = slide(slow(8), rest: 0.3, over: page(), afterAnother: true)
        check("a slide that the bar answered starts the count of slow slides again, though the next slide cut it off",
              answeredAndCut.steps == [true, true] && countedAnew.steps == [true] && countedAnew.state.pressed.isEmpty,
              "\(told(answeredAndCut)); \(told(countedAnew))")

        // A slide that the next one cut off before its bar had answered a step shows nothing of the kind: here as its
        // first step is made. The count of slow slides goes on over it.
        _ = slide([32], rest: 0.9, over: page(heavy))
        var cutEarly = page()
        cutEarly.onStep = { made in if made == 1 { levelSlide() } }
        let unansweredAndCut = slide(slow(8), rest: 0.4, over: cutEarly, afterAnother: true)
        _ = slide([32], rest: 0.9, over: page(heavy), afterAnother: true)
        let stillCounted = slide([32], rest: 0, over: page(), afterAnother: true)
        check("a slide that the next one cut off before its bar had answered a step does not start the count of slow slides again",
              unansweredAndCut.steps == [true] && stillCounted.steps.isEmpty && stillCounted.state.pressed == "→→→→",
              "\(told(unansweredAndCut)); \(told(stillCounted))")

        // The overlay's side of it, on one of the test's own that shows nothing.
        var led = ScrubSlide(edgeMM: 100, mode: .relative, sensitivity: 1, at: 0)
        if let reading = PlayerReading(position: 42, length: 634, isPlaying: false) { led.answered(reading, by: Player.all[0], at: 0) }
        let overlay = HUD(isLocked: { false }, notices: NotificationCenter())
        func kept(_ content: HUDModel.Content, visible: Bool) -> Double? {
            (overlay.model.content, overlay.model.visible, overlay.model.track) = (content, visible, nil)
            if let playhead = led.playhead { overlay.keepMeter(playhead: playhead) }
            defer { overlay.model.visible = false }
            return overlay.model.track?.place
        }
        let keeps = [kept(.meter(target: .playback, edge: .bottom), visible: true), kept(.meter(target: .playback, edge: .bottom), visible: false),
                     kept(.meter(target: .volume, edge: .right), visible: true), kept(.toast(corner: nil, symbol: "", label: ""), visible: true)]
        check("a meter is kept after the lift only while it is still up and still the playback position's", keeps == [42, nil, nil, nil],
              keeps.map { $0.map { String(format: "%.0f", $0) } ?? "left alone" }.joined(separator: ", "))
        // The finger lifts, and 0.6 s later a step still goes out.
        (overlay.model.content, overlay.model.visible) = (.meter(target: .playback, edge: .bottom), true)
        overlay.endMeter()
        pump(0.6)
        if let playhead = led.playhead { overlay.keepMeter(playhead: playhead) }
        pump(0.5)
        let stillUp = overlay.model.visible
        pump(0.6)
        check("a meter that is kept stays up past the time it would have gone, and goes 0.9 s after it was last kept", stillUp && !overlay.model.visible,
              "up 1.1 s after the lift: \(stillUp), and 1.7 s after it: \(overlay.model.visible)")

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
