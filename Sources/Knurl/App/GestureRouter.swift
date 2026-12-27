import AppKit
import KnurlCore

/// Turns engine events into effects: system levels, a player's playhead, corner actions, haptics, and the HUD.
final class GestureRouter {
    static let shared = GestureRouter()

    private struct ActiveSlide {
        let edge: PadEdge
        let target: EdgeTarget
        var level: Double
        var overshoot = 0.0
        var written: Double
        var muted: Bool
        let available: Bool
        var ticks: TickGate
    }

    /// A slide along an edge set to the playback position, until its last place has reached the player. Everything
    /// in it belongs to `queue`, except the semaphore, which tells whoever talks to the player that the finger stirred.
    private final class Scrub {
        let edge: PadEdge
        var slide: ScrubSlide
        /// The same finger, for an app in front that is moved with its own keys.
        var jog: JogSlide
        /// The same finger again, for a page in that app that shows a seek bar, which is stepped.
        var stepped: SteppedSlide
        let stirred = DispatchSemaphore(value: 0)
        /// Whether the overlay has shown this one.
        var isShown = false
        /// The player it moves, once one has answered, or the browser whose page is stepped. The meter shows that one's mark.
        var app: String?
        /// Which slide it is, of all that have begun.
        let number: Int

        init(number: Int, edge: PadEdge, slide: ScrubSlide, jog: JogSlide, stepped: SteppedSlide) {
            self.number = number
            self.edge = edge
            self.slide = slide
            self.jog = jog
            self.stepped = stepped
        }
    }

    private let queue = DispatchQueue(label: "knurl.router", qos: .userInteractive)

    // Touch frames arrive faster than system writes are worth making, so slide deltas pile up here
    // and one drain applies their sum.
    private let lock = NSLock()
    private var pending: [PadEdge: (delta: Double, position: Double, time: Double)] = [:]
    private var drainScheduled = false

    // Only touched on `queue`.
    private var settings = KnurlSettings()
    private var active: ActiveSlide?
    /// How many slides have begun, whatever they move. One that is still stepping a page long after its finger has
    /// gone can tell by this that another has begun since, even one that is over again already.
    private var slides = 0
    /// The one under the finger. Whatever takes its place or clears it has lifted that finger: the players' queue
    /// waits for each slide to be over, and one that never was would keep every later one from starting.
    private var scrub: Scrub? {
        didSet {
            guard let oldValue, oldValue !== scrub else { return }
            let now = ProcessInfo.processInfo.systemUptime
            oldValue.slide.lifted(at: now)
            oldValue.jog.lifted(at: now)
            oldValue.stepped.lifted(at: now)
            oldValue.stirred.signal()
        }
    }
    private var repeats = RepeatGuard()

    func apply(_ settings: KnurlSettings) {
        queue.async {
            self.settings = settings
            Haptics.enabled = settings.haptics
            // A slide in progress is not ended here: the recognizer ends it if the change took its edge away.
        }
    }

    /// Safe from any thread.
    func handle(_ events: [EngineEvent]) {
        let time = ProcessInfo.processInfo.systemUptime
        for event in events {
            if case let .slideChanged(edge, delta, position) = event {
                lock.lock()
                pending[edge] = ((pending[edge]?.delta ?? 0) + delta, position, time)
                let schedule = !drainScheduled
                drainScheduled = true
                lock.unlock()
                if schedule { queue.async { self.drain() } }
            } else {
                queue.async { self.process(event, at: time) }
            }
        }
    }

    /// The corner that waits for its next tap, or nil once none does. Only the drawing hears of it. Safe from any thread.
    func arm(_ corner: ArmedCorner?) {
        // By way of the queue, so that it keeps its place among the events.
        queue.async { DispatchQueue.main.async { TouchFeed.shared.arm(corner) } }
    }

    /// Blocks until everything handed to `handle` so far has been applied. For self-tests.
    func flush() {
        queue.sync {}
    }

    #if DEBUG
    /// Told the place that the overlay is given once the finger has lifted, whether or not the overlay is switched on.
    /// For self-tests, which show no overlay.
    var shownAfterLift: ((Double) -> Void)?

    /// Keeps the router busy for so long and then runs `then`, as a monitor does that is slow to say how bright it is.
    /// For self-tests.
    func hold(for seconds: Double, then: @escaping () -> Void) {
        queue.async {
            Thread.sleep(forTimeInterval: seconds)
            then()
        }
    }
    #endif

    private func process(_ event: EngineEvent, at time: Double) {
        switch event {
        case let .slideBegan(edge, _):
            beginSlide(on: edge, at: time)
        case let .slideEnded(edge):
            // With two trackpads, the end of a slide on the other one is not the end of this one.
            if active?.edge == edge { endSlide() }
            if scrub?.edge == edge { endScrub() }
        case let .cornerTriggered(corner):
            // Ahead of the action, which may take a moment.
            DispatchQueue.main.async { TouchFeed.shared.fire(corner) }
            fire(.corner(corner))
        case .slideChanged:
            break
        }
        DispatchQueue.main.async { TouchFeed.shared.events.send(event) }
    }

    private func beginSlide(on edge: PadEdge, at time: Double) {
        let target = settings[edge]
        guard settings.enabled, target != .off else {
            MultitouchBridge.shared.refusePointerHold()
            return
        }
        slides += 1
        if target == .playback { return beginScrub(on: edge, at: time) }
        let level = SystemLevels.get(target)
        let muted = target == .volume && Audio.isMuted == true
        scrub = nil
        active = ActiveSlide(edge: edge, target: target, level: level ?? 0, written: level ?? 0,
                             muted: muted, available: level != nil, ticks: TickGate(level: level ?? 0))
        Log.add(.action, "\(edge.title) slide → \(target.title), " + (level.map { "starting at \(percent($0))" } ?? "unavailable"))
        if level != nil { Haptics.tick(.begin) } else { MultitouchBridge.shared.refusePointerHold() }
        let showHUD = settings.showHUD
        DispatchQueue.main.async {
            if showHUD { HUD.shared.beginMeter(target: target, edge: edge, level: level, muted: muted) }
            if let level { TouchFeed.shared.slide = .init(edge: edge, target: target, level: level) }
        }
    }

    private func drain() {
        lock.lock()
        let moved = pending
        pending = [:]
        drainScheduled = false
        lock.unlock()
        if let scrub, let move = moved[scrub.edge] { return follow(scrub, by: move.delta, to: move.position, at: move.time) }
        guard var slide = active, slide.available, let (delta, position, _) = moved[slide.edge] else { return }

        let previous = slide.level
        switch settings.slideMode {
        case .relative:
            let raw = previous + delta * settings.sensitivity
            slide.level = raw.clamped(to: 0...1)
            // Pushing past an end stretches the HUD like a rubber band instead of doing nothing.
            slide.overshoot = raw == slide.level ? 0 : (slide.overshoot + raw - slide.level).clamped(to: -0.3...0.3)
        case .absolute:
            slide.level = position
            slide.overshoot = 0
        }

        let atLimit = slide.level == 0 || slide.level == 1
        switch slide.ticks.move(to: slide.level) {
        case .limit: Haptics.tick(.limit)
        case .detent: Haptics.tick(.detent)
        case nil: break
        }

        if abs(slide.level - slide.written) >= 0.004 || (atLimit && slide.written != slide.level) {
            if slide.target == .volume, slide.muted, slide.level > slide.written {
                Audio.setMuted(false)
                slide.muted = false
            }
            let ok = SystemLevels.set(slide.target, slide.level)
            if Int(slide.level * 100) != Int(slide.written * 100) || !ok {
                Log.add(.system, "\(slide.target.title) \(percent(slide.level))" + (ok ? "" : " (write failed)"))
            }
            slide.written = slide.level
        }
        active = slide

        let update = slide
        let showHUD = settings.showHUD
        DispatchQueue.main.async {
            if showHUD { HUD.shared.updateMeter(level: update.level, overshoot: update.overshoot, muted: update.muted) }
            TouchFeed.shared.slide = .init(edge: update.edge, target: update.target, level: update.level)
        }
    }

    private func endSlide() {
        guard let slide = active else { return }
        active = nil
        Log.add(.action, "\(slide.edge.title) slide ended" + (slide.available ? " at \(percent(slide.level))" : ""))
        DispatchQueue.main.async {
            HUD.shared.endMeter()
            TouchFeed.shared.slide = nil
        }
    }

    // MARK: The playback position

    /// The players' queue does the waiting. It asks a player where it is, then sends it along until the finger has
    /// lifted and the last place has arrived. The next slide has its turn after that, and starts from there.
    private func beginScrub(on edge: PadEdge, at time: Double) {
        let pad = MultitouchBridge.shared.slideGeometry
        let usable = (edge.isVertical ? pad.heightMM : pad.widthMM) * EngineConfig().usableSpan
        let scrub = Scrub(number: slides, edge: edge, slide: ScrubSlide(edgeMM: usable, mode: settings.slideMode, sensitivity: settings.sensitivity, at: time),
                          jog: JogSlide(edgeMM: usable, sensitivity: settings.sensitivity),
                          stepped: SteppedSlide(edgeMM: usable, mode: settings.slideMode, sensitivity: settings.sensitivity, at: time))
        active = nil
        self.scrub = scrub
        // The app in front as the slide begins. By the time a slow player lets this slide have its turn it may be another.
        let pinned = settings.playbackPlayer, front = Players.front(), pressable = settings.seekKeyApps
        Players.queue.async { [queue] in
            let (choice, asOf) = Players.choose(pinned: pinned, front: front, pressable: pressable)
            switch choice {
            case let .press(keys): self.jog(scrub, with: keys, pinned: pinned, plays: true)
            // A video that is paused keeps no display awake, so nothing says that it is there. Its page may show its seek bar still.
            case let .noVideo(keys): self.jog(scrub, with: keys, pinned: pinned, plays: false)
            case let .scrub(player, reading):
                queue.sync { self.found(player, reading, asOf: asOf, for: scrub) }
                self.lead(player, from: reading, along: scrub)
            default: queue.async { self.giveUp(scrub, choice) }
            }
        }
    }

    /// Sends the player along until the slide is over. Before every order, and four times a second under a finger that
    /// rests, the player has to say that it is still at the track it was read in: the next one is not to be thrown to
    /// a place in this one, nor is whatever plays once a player that hangs hears of it. Runs on the players' queue.
    private func lead(_ player: Player, from reading: PlayerReading, along scrub: Scrub) {
        func now() -> Double { ProcessInfo.processInfo.systemUptime }
        /// When it was first asked in vain, if it has not said anything since.
        var silentSince: Double?
        while true {
            // What is due, asked of a copy: the place is worked out, and the time of the order counted, once it leaves.
            switch queue.sync(execute: { var slide = scrub.slide; return slide.step(at: now()) }) {
            case .send: break
            case let .wait(seconds?):
                _ = scrub.stirred.wait(timeout: .now() + seconds)
                continue
            case .wait(nil):
                guard scrub.stirred.wait(timeout: .now() + 0.25) == .timedOut else { continue }
            case .over: return
            }
            let asked = now()
            switch Players.track(of: player, readAs: reading) {
            case .gone: return queue.async { self.lost(scrub) }
            case .unsaid:
                let since = silentSince ?? asked
                guard now() - since < ScrubSlide.patience else { return queue.async { self.lost(scrub) } }
                silentSince = since
                Thread.sleep(forTimeInterval: 0.1)
            case let .same(isPlaying):
                silentSince = nil
                let step = queue.sync {
                    scrub.slide.heard(isPlaying: isPlaying, at: now())
                    return self.stepAlong(scrub, at: now())
                }
                if case let .send(place) = step, !Players.move(player, to: place) { return queue.async { self.lost(scrub) } }
                // A track that plays runs on under a finger that rests, and so does what is shown of it.
                queue.async { self.show(scrub) }
            }
        }
    }

    /// The place that is about to be sent, worked out now.
    private func stepAlong(_ scrub: Scrub, at time: Double) -> ScrubSlide.Step {
        let step = scrub.slide.step(at: time)
        if case .send = step { showInPassing(scrub, scrub.slide.playhead) }
        return step
    }

    /// A quick flick can be over before anybody has said where the track is. It counts in full, and is shown for as long
    /// as any other as it goes out, unless the next slide has the overlay by now.
    private func showInPassing(_ scrub: Scrub, _ playhead: Playhead?) {
        guard !scrub.isShown, self.scrub == nil, active == nil, settings.showHUD, let playhead else { return }
        scrub.isShown = true
        let edge = scrub.edge, app = scrub.app
        DispatchQueue.main.async {
            HUD.shared.beginMeter(target: .playback, edge: edge, playhead: playhead, mark: app.flatMap(Apps.mark(of:)))
            HUD.shared.endMeter()
        }
    }

    /// The log is told that an edge scrubs and why one does not, here and below, and neither which player it is nor where
    /// that stands: its last lines go into reports that people post.
    private func found(_ player: Player, _ reading: PlayerReading, asOf time: Double, for scrub: Scrub) {
        scrub.slide.answered(reading, by: player, at: time)
        scrub.app = player.id
        Log.add(.action, "\(scrub.edge.title) slide → playback position" + (scrub.slide.playhead == nil ? ": the player answered too late" : ""))
        guard self.scrub === scrub else { return }
        Haptics.tick(.begin)
        show(scrub)
    }

    /// The app in front takes seek keys. Where its page shows a seek bar, the video is moved by that instead: a step at
    /// a time, as a key does it, but the bar says where the video is, so the overlay can show it. `plays` is whether a
    /// video plays there. One that is paused is moved by its bar and never by a key.
    ///
    /// The app is looked at afresh for every single step and key, and once as the slide begins: so whatever speaks
    /// against one is said at once, and a browser that describes its pages only when it is asked has a head start.
    /// Runs on the players' queue, like everything that waits for another app.
    private func jog(_ scrub: Scrub, with keys: SeekKeys, pinned: String?, plays: Bool) {
        func now() -> Double { ProcessInfo.processInfo.systemUptime }
        func step() -> JogSlide.Step { queue.sync { scrub.jog.step(at: now()) } }
        func stop(_ why: KeyScene.Refusal) { queue.async { self.giveUp(scrub, .press(keys), because: why) } }
        func noVideo() { queue.async { self.giveUp(scrub, .noVideo(keys)) } }
        guard let process = SeekKeys.keyboard.process(of: keys) else { return plays ? stop(.notInFront) : noVideo() }
        /// The apps that get steps and keys as Settings stand now. None do any more if Knurl was switched off, the edge
        /// given another job or a player picked since the slide began. `pinned` is what was picked then, which pinned
        /// nothing: no player, or one that has left this Mac. On the router's queue.
        func switchedOn() -> Set<String> {
            settings.enabled && settings[scrub.edge] == .playback && settings.playbackPlayer == pinned ? settings.seekKeyApps : []
        }
        func allowed() -> Set<String> { queue.sync(execute: switchedOn) }
        /// What speaks against a step now, with Settings as they stand now. An app that may not be stepped is not asked
        /// anything either: not for its page, and not where its bar stands.
        func barred() -> KeyScene.Refusal? { SeekKeys.keyboard.glance(keys, in: process, allowed: allowed()).refusal(ofAStepIn: keys) }
        // Where no video plays, that nothing was found is all there is to say, unless Knurl may not ask: then a video
        // that is paused there cannot be found either.
        if let why = barred() { return plays || why == .noAccess ? stop(why) : noVideo() }
        // An app that shows its video in a window of its own has no page to ask.
        if keys.place == .page, let (bar, reading) = seekBar(in: process, plays: plays, for: scrub, unless: barred) {
            switch self.step(bar, from: reading, along: scrub, in: process, with: keys, unless: barred) {
            case .done: return
            case let .refused(why): return stop(why)
            case .noUse: break
            }
        }
        guard plays else { return noVideo() }
        /// nil if a key may be pressed now. An app that does not say what has the keyboard is asked again for a while.
        func refusal() -> KeyScene.Refusal? {
            let asked = now()
            while true {
                let why = SeekKeys.keyboard.look(keys, in: process, allowed: allowed()).refusal(of: keys)
                guard why == .unknown, now() - asked < ScrubSlide.patience else { return why }
                Thread.sleep(forTimeInterval: 0.1)
            }
        }
        if let why = refusal() { return stop(why) }
        queue.sync { if self.scrub === scrub { Haptics.tick(.begin) } }
        while true {
            switch step() {
            case .over: return
            case let .wait(seconds): _ = scrub.stirred.wait(timeout: .now() + (seconds ?? 1))
            case .press:
                if let why = refusal() { return stop(why) }
                let looked = now()
                // While the app was asked a switch may have gone off, and the finger turned back or been gone for too long.
                guard allowed().contains(keys.id) else { return stop(.notSwitchedOn) }
                // The router may have kept those two waiting, and the Mac may be locked by now or another app in front.
                // What the app said is too old then, and it is asked again.
                guard case let .press(forward) = step(), now() - looked < SeekKeys.lookLasts else { continue }
                SeekKeys.keyboard.press(forward ? keys.forward : keys.back, in: process)
                Players.video.pressed(in: process, at: now())
                queue.sync { self.pressed(forward: forward, by: scrub, in: keys) }
            }
        }
    }

    /// How a seek bar came out: it took the slide to its end, something spoke against a step, or it is no use, and
    /// the keys are to do it.
    private enum Stepped { case done, refused(KeyScene.Refusal), noUse }

    /// The seek bar of the page in front, if it shows one that is worth stepping, and what it says. A browser that has
    /// not described its page yet is asked again for a while, unless something speaks against a step by then, which
    /// `barred` says. Runs on the players' queue.
    private func seekBar(in process: pid_t, plays: Bool, for scrub: Scrub, unless barred: () -> KeyScene.Refusal?) -> (bar: PageBar, reading: PlayerReading)? {
        func now() -> Double { ProcessInfo.processInfo.systemUptime }
        let asked = now()
        guard !Players.bars.isDeaf(process, at: asked) else { return nil }
        while true {
            switch SeekKeys.keyboard.bar(in: process) {
            case let .bar(bar, said):
                guard let reading = SeekBar.reading(of: said, isPlaying: plays), !Players.bars.isUseless(reading.length, in: process) else { return nil }
                return (bar, reading)
            case .nothing: return nil
            case .unread:
                // The finger may be long gone by now, and then nobody would know what moves the video.
                guard now() - asked < PageBar.patience, !queue.sync(execute: { scrub.stepped.isTooLate(at: now()) }) else { return nil }
                Thread.sleep(forTimeInterval: 0.1)
                // The look before a key says why, if it comes to that.
                guard barred() == nil else { return nil }
            }
        }
    }

    /// Steps the video along its seek bar until the slide is over, and asks the bar where each step took it.
    ///
    /// Before every single step, and every time the bar is asked where it stands, the Mac, the app in front and
    /// Settings are looked at, which `barred` does: neither is to go out on what was true before the router was kept
    /// busy, or before a run began. Before every step that goes by itself and before every run, and when the bar says
    /// nothing, the app is asked whether the page of the bar is still the one in front. And before every single step,
    /// after the app has said that, and before a bar that says nothing is looked for, the router is asked whether
    /// another slide has begun. Runs on the players' queue.
    private func step(_ found: PageBar, from reading: PlayerReading, along scrub: Scrub, in process: pid_t, with keys: SeekKeys,
                      unless barred: () -> KeyScene.Refusal?) -> Stepped {
        func now() -> Double { ProcessInfo.processInfo.systemUptime }
        var bar = found
        var hasAnswered = false, hasStepped = false, wasLate = false
        /// The bar is no use for this video. It is not asked again while its page shows the same one.
        func giveUp(neverAnswered: Bool) { Players.bars.gaveUp(on: reading.length, in: process, neverAnsweredAt: neverAnswered ? now() : nil) }
        /// The slide is over before its steps are all made. So many of a run did go out, back if below nought, and
        /// are counted. What is still owed is let go, and the meter is left where the steps got to.
        func settle(after made: Int = 0) {
            queue.sync {
                if made != 0 { scrub.stepped.stepped(made, at: now()) }
                scrub.stepped.letGo()
                self.showStepped(scrub)
            }
        }
        /// The slide ends here, and the next one asks its page again. Of its bar only this is remembered: that its
        /// page was too slow, where that is why.
        func end(because why: String, tooSlow: Bool = false, after made: Int = 0) -> Stepped {
            if tooSlow { Players.bars.wasSlow(on: reading.length, in: process) }
            settle(after: made)
            queue.async { self.lost(scrub, because: why) }
            return .done
        }
        /// Something speaks against a step, and the slide ends for it.
        func refused(_ why: KeyScene.Refusal, after made: Int = 0) -> Stepped {
            settle(after: made)
            return .refused(why)
        }
        /// Another slide has begun since this one. It is not kept waiting, and what this one still owed is let go.
        /// A bar that had answered kept up with this slide for as long as it lasted.
        func nextHasBegun() -> Bool {
            let hasBegun = queue.sync {
                guard self.slides != scrub.number else { return false }
                Log.add(.action, "\(scrub.edge.title) slide → the next slide has begun, so the steps still owed are let go")
                return true
            }
            if hasBegun, hasAnswered { Players.bars.keptUp(on: reading.length, in: process) }
            return hasBegun
        }
        /// Whether the page of the bar is still the one in front, and what was done about it if not: the bar was
        /// found again on the page in front where it stood, or another bar was taken up there. `late` is whether
        /// the app did not say in time which page is in front, where no bar of this video was found there.
        enum Page { case same, again, taken, elsewhere(late: Bool), barred(KeyScene.Refusal) }
        /// The bar that was found is still there to be stepped when its page is in a tab that nobody looks at, or it
        /// says nothing there. Then what the page in front shows is asked. A bar there of a video as long is this
        /// video's, by all that anyone here can tell: the app may only call the same page something else by now.
        /// That bar is the one from here on, and where it stands is told to the slide.
        ///
        /// An app may call the same page something else each time it is asked, and a page may make its bar anew. Then
        /// the bar is found again: the same bar, which the slide knows by where it stands, and it is stepped and
        /// asked there. A bar that says nothing, which `saysNothing` tells, is looked for on the page in front
        /// whatever that page is called, since its own page may be the one that made it anew.
        ///
        /// `looks` is how often the page in front was looked through and showed such a bar since the last step.
        /// Twice is as often as that leads to no step: a bar that is yet another at the second look, or says nothing
        /// there either, ends the slide.
        /// ponytail: two is a choice. It is one look for a tab that was turned and one for an app that calls the
        /// page something else after that.
        var looks = 0
        func page(saysNothing: Bool = false) -> Page {
            // An app that may not be stepped is not asked for its page either.
            if let why = barred() { return .barred(why) }
            var asked = now()
            if !saysNothing {
                if bar.isInFront() { return .same }
                if let why = barred() { return .barred(why) }
            }
            // An app that does not say in time is taken to have said no. It is busy, and what it shows then is not
            // found either: that is a page that is too slow, and no other page.
            let late = !saysNothing && PageBar.isLate(since: asked)
            guard case let .bar(shown, said) = SeekKeys.keyboard.bar(in: process), let stands = SeekBar.reading(of: said, isPlaying: reading.isPlaying),
                  abs(stands.length - reading.length) <= 1.5 else {
                // No bar of this video is on the page in front. On its own page a bar that says nothing is gone.
                guard saysNothing else { return .elsewhere(late: late) }
                if let why = barred() { return .barred(why) }
                asked = now()
                return bar.isInFront() ? .same : .elsewhere(late: PageBar.isLate(since: asked))
            }
            (bar, looks) = (shown, looks + 1)
            return queue.sync { scrub.stepped.turned(to: stands, at: now()) } ? .taken : .again
        }
        let elsewhere = "the page of the seek bar is not the one in front any more"
        let unsaid = "the app did not say in time which page is in front"
        queue.sync {
            scrub.stepped.found(reading, at: now())
            scrub.app = keys.id
            // The log is told that a page's bar is stepped, and neither in which app nor where the video stands.
            Log.add(.action, "\(scrub.edge.title) slide → playback position, by the seek bar of the page in front")
            if self.scrub === scrub { Haptics.tick(.begin) }
        }
        while true {
            if nextHasBegun() { return .done }
            switch queue.sync(execute: { scrub.stepped.step(at: now()) }) {
            case .over:
                let (isDeaf, atItsStart, isWild, isLost) = queue.sync {
                    // The last thing shown is where the steps got to. What was let go is not ahead of the video any more.
                    self.showStepped(scrub)
                    return (scrub.stepped.isDeaf, scrub.stepped.mayStandAtItsStart, scrub.stepped.isWild, scrub.stepped.isLost)
                }
                if isDeaf {
                    // A video that is paused at its start has nowhere to go back to, and there is nothing to say about that.
                    if atItsStart, !reading.isPlaying { return .done }
                    // Steps back from a bar that says the start say nothing about it. And one that had answered in this
                    // slide is worth another try at the next: its video may only have been loading.
                    if !atItsStart, !hasAnswered { giveUp(neverAnswered: true) }
                    queue.sync {
                        // What a bar did that had answered is done, and the keys do not press it again. One that never
                        // answered may have moved nothing: there the keys get the whole slide.
                        if hasAnswered { scrub.jog.countFromHere() }
                        Log.add(.action, "\(scrub.edge.title) slide → the seek bar does not say where a step takes the video, so the keys do it")
                    }
                    return .noUse
                }
                // A bar that went after a step, before it had answered a single one, would end every slide over its
                // video after one step. One that no step has gone to may only have been put away for a while.
                if isWild || isLost && hasStepped && !hasAnswered { giveUp(neverAnswered: false) }
                if isWild || isLost {
                    queue.async {
                        self.lost(scrub, because: isWild ? "the seek bar threw the video too far for a step, so the keys do it from here on"
                                                         : "the seek bar is gone, or it is the bar of another video")
                    }
                } else if hasAnswered {
                    // Its page was not too slow for this slide, whatever it was for the one before.
                    Players.bars.keptUp(on: reading.length, in: process)
                }
                return .done
            case let .wait(seconds):
                // A video that plays runs on under a finger that rests, and so does what is shown of it.
                if scrub.stirred.wait(timeout: .now() + (seconds ?? 0.25)) == .timedOut, seconds == nil { queue.async { self.show(scrub) } }
            case .read:
                if let why = barred() { return refused(why) }
                let asked = now()
                let heard = bar.said()
                if heard == nil, PageBar.isLate(since: asked) {
                    // While its page said nothing at all, the bar could not say where a step took the video either.
                    queue.sync { scrub.stepped.keptWaiting(for: now() - asked) }
                    // A browser that is busy for a moment is slow, and its bar is not gone for that. It is asked once more.
                    guard wasLate else {
                        wasLate = true
                        continue
                    }
                    return end(because: "the page did not say in time where its video is", tooSlow: true)
                }
                wasLate = false
                // A bar that says nothing may be gone, its page may be behind another by now, or its page may have
                // made it anew. For a slide that nobody is waiting for any more it is not looked for.
                if heard == nil {
                    if nextHasBegun() { return .done }
                    switch page(saysNothing: true) {
                    // Its page is the one in front and shows no such bar any more: it is gone.
                    case .same: break
                    // It is on the page in front and is asked there. One that says nothing there either is gone.
                    case .again, .taken: if looks < 2 { continue }
                    case let .elsewhere(late): return end(because: late ? unsaid : elsewhere, tooSlow: late)
                    case let .barred(why): return refused(why)
                    }
                }
                let said = heard.flatMap { SeekBar.reading(of: $0, isPlaying: reading.isPlaying) }
                let answers = queue.sync {
                    scrub.stepped.said(said, at: now())
                    self.showStepped(scrub)
                    return scrub.stepped.playhead(at: now()) != nil
                }
                if answers, !hasAnswered {
                    hasAnswered = true
                    Players.bars.answered(in: process)
                }
            case let .step(count):
                switch page() {
                case .same, .again: break
                // The slide is asked again what to do, now that it knows where that bar stands.
                case .taken:
                    if looks < 2 { continue }
                    return end(because: elsewhere)
                case let .elsewhere(late): return end(because: late ? unsaid : elsewhere, tooSlow: late)
                case let .barred(why): return refused(why)
                }
                for made in 0..<abs(count) {
                    // No step is made for a slide that nobody is waiting for any more: a run is not finished for it,
                    // and a step that waited for the app to say which page is in front is not made.
                    if nextHasBegun() { return .done }
                    let done = count > 0 ? made : -made
                    if let why = barred() { return refused(why, after: done) }
                    let asked = now()
                    guard bar.step(count > 0) else {
                        // A step that the page did not take in time may still arrive. No other is sent after it, and no key.
                        if PageBar.isLate(since: asked) { return end(because: "the page did not take a step in time", tooSlow: true, after: done) }
                        // A bar that takes no step at all is one for the keys. One that took some is gone, and if it
                        // went before it had answered a single step, it is not tried again for this video.
                        guard hasStepped else {
                            giveUp(neverAnswered: true)
                            return .noUse
                        }
                        if !hasAnswered { giveUp(neverAnswered: false) }
                        return end(because: "the seek bar is gone, or it is the bar of another video", after: done)
                    }
                    (hasStepped, looks) = (true, 0)
                    Thread.sleep(forTimeInterval: SteppedSlide.gap)
                }
                // A video that is paused is not taken to be playing for having been moved.
                if reading.isPlaying { Players.video.pressed(in: process, at: now()) }
                queue.sync {
                    scrub.stepped.stepped(count, at: now())
                    Log.add(.action, "\(scrub.edge.title) slide → the seek bar, \(abs(count)) \(abs(count) == 1 ? "step" : "steps") \(count > 0 ? "forward" : "back")")
                    if self.scrub === scrub { Haptics.tick(.detent) }
                    self.showStepped(scrub)
                }
            }
        }
    }

    /// What a stepped video shows: its meter, from the moment its page has said where it is. Once the finger has
    /// gone the meter stays for as long as steps still go out, and ends where they got to, unless another slide has
    /// begun since: then the overlay is that one's.
    private func showStepped(_ scrub: Scrub) {
        if self.scrub === scrub { return show(scrub) }
        let now = ProcessInfo.processInfo.systemUptime, playhead = scrub.stepped.playhead(at: now)
        guard scrub.isShown else { return showInPassing(scrub, playhead) }
        guard slides == scrub.number, let playhead else { return }
        #if DEBUG
        shownAfterLift?(playhead.place(at: now))
        #endif
        guard settings.showHUD else { return }
        DispatchQueue.main.async { HUD.shared.keepMeter(playhead: playhead) }
    }

    private func pressed(forward: Bool, by scrub: Scrub, in keys: SeekKeys) {
        let tick = scrub.jog.pressed(forward: forward, at: ProcessInfo.processInfo.systemUptime)
        let edge = scrub.edge, told = keys.told(scrub.jog.net), isDown = self.scrub === scrub
        Log.add(.action, "\(edge.title) slide → \((forward ? keys.forward : keys.back).label), \(told) in all")
        if isDown { Haptics.tick(tick == .limit ? .limit : .detent) }
        // Once the finger has gone the overlay may belong to the next slide.
        guard settings.showHUD, isDown || self.scrub == nil && active == nil else { return }
        DispatchQueue.main.async { HUD.shared.count(told, edge: edge, fingerIsDown: isDown) }
    }

    private func follow(_ scrub: Scrub, by delta: Double, to position: Double, at time: Double) {
        scrub.jog.moved(by: delta)
        let before = scrub.slide.playhead
        // One of the three moves something, and the other two say nothing.
        let tick = scrub.slide.moved(by: delta, to: position, at: time), end = scrub.stepped.moved(by: delta, to: position, at: time)
        switch tick ?? end {
        case .limit: Haptics.tick(.limit)
        case .detent: Haptics.tick(.detent)
        case nil: break
        }
        // A finger that lies still trembles, and every one of these puts off the next look at the player.
        if before == nil || scrub.slide.playhead != before { scrub.stirred.signal() }
        show(scrub)
    }

    /// The meter, for a player that is led and for a page that is stepped. The first time it shows, it begins.
    private func show(_ scrub: Scrub) {
        let now = ProcessInfo.processInfo.systemUptime
        guard self.scrub === scrub, let playhead = scrub.slide.playhead ?? scrub.stepped.playhead(at: now) else { return }
        let overshoot = scrub.slide.playhead == nil ? scrub.stepped.overshoot : scrub.slide.overshoot
        let edge = scrub.edge, showHUD = settings.showHUD, app = scrub.app, beginning = !scrub.isShown
        scrub.isShown = true
        DispatchQueue.main.async {
            if showHUD, beginning {
                HUD.shared.beginMeter(target: .playback, edge: edge, playhead: playhead, mark: app.flatMap(Apps.mark(of:)))
            }
            if showHUD { HUD.shared.updateMeter(playhead: playhead, overshoot: overshoot) }
            TouchFeed.shared.slide = .init(edge: edge, target: .playback, level: playhead.share(at: now), seconds: playhead.place(at: now))
        }
    }

    private func endScrub() {
        guard let ended = scrub else { return }
        scrub = nil
        Log.add(.action, "\(ended.edge.title) slide ended")
        DispatchQueue.main.async {
            HUD.shared.endMeter()
            TouchFeed.shared.slide = nil
        }
    }

    /// There is nothing to move, and the overlay says why. `refusal` is what speaks against pressing a key.
    private func giveUp(_ scrub: Scrub, _ why: ScrubChoice, because refusal: KeyScene.Refusal? = nil) {
        // Which players somebody has is nothing for a lock screen to say.
        let edge = scrub.edge, isLocked = Session.isLocked
        func note(calling name: (String) -> String) -> String {
            switch why {
            case let .notOpen(player) where !isLocked: "\(name(player.id)) is not open"
            case let .notConnected(player) where !isLocked: "Connect \(name(player.id)) in Settings"
            // Not that none is playing: Safari does not keep the display lit for one that is muted.
            case .noVideo where !isLocked: "No playing video found"
            case let .press(keys) where !isLocked: refusal?.note(in: name(keys.id)) ?? "Nothing to scrub"
            default: "Nothing to scrub"
            }
        }
        Log.add(.action, "\(edge.title) slide → playback position: \(note { _ in "the app" })")
        let note = note { Apps.name(of: $0) ?? $0 }
        if self.scrub === scrub {
            MultitouchBridge.shared.refusePointerHold()
            self.scrub = nil
            // With two trackpads, the slide on the other one that this one took over from may still be lit.
            DispatchQueue.main.async { TouchFeed.shared.slide = nil }
        }
        // By now the overlay may belong to the next slide, or nobody may know any more what this is about.
        guard settings.showHUD, self.scrub == nil, active == nil, !scrub.slide.isTooLate(at: ProcessInfo.processInfo.systemUptime) else { return }
        DispatchQueue.main.async { HUD.shared.note(note, symbol: EdgeTarget.playback.symbol, edge: edge, atLockScreen: isLocked) }
    }

    /// The player quit under the finger, is at another track by now, was taken away from Knurl in System Settings, or
    /// has said nothing for a second. Or the seek bar of a page is no more, which is `why` then.
    private func lost(_ scrub: Scrub, because why: String = "the player has quit, is at another track, may not be controlled any more or does not answer") {
        Log.add(.action, "\(scrub.edge.title) slide → \(why)")
        guard self.scrub === scrub else { return }
        MultitouchBridge.shared.refusePointerHold()
        endScrub()
    }

    // MARK: Corners and taps on the case

    /// Two or three taps on the case beside the trackpad, from the first knock to the last.
    func palmTapped(_ count: PalmCount, over span: ClosedRange<Double>) {
        queue.async { self.fire(.palm(count), over: span) }
    }

    /// `span` is when the gesture happened, if that was a while ago; otherwise it is now.
    private func fire(_ slot: ActionSlot, over span: ClosedRange<Double>? = nil) {
        let action = settings[slot]
        guard settings.enabled, action != .none else {
            Log.add(.action, "\(slot.title) → " + (settings.enabled ? "nothing is set for it" : "Knurl is switched off"))
            return
        }
        // At the lock screen anyone can reach the trackpad. Only what the keyboard's own media keys do there is done.
        guard action.kind.worksWhileLocked || !Session.isLocked else {
            Log.add(.action, "\(slot.title) → \(action.title): not while the Mac is locked")
            return
        }
        // A corner tap also jolts the case. When a corner and a tap on the case are set to the same thing,
        // one gesture must not run it twice.
        let now = ProcessInfo.processInfo.systemUptime
        guard repeats.allows(action, from: slot, over: span ?? now...now) else {
            Log.add(.action, "\(slot.title) → \(action.title): skipped, the same gesture just ran it")
            return
        }
        let showHUD = settings.showHUD
        // The toast shows where the tap came from: a corner of the screen, or the middle of its bottom edge.
        let corner: PadCorner? = if case let .corner(corner) = slot { corner } else { nil }
        DispatchQueue.main.async {
            // Asked again where the action runs: the Mac may have locked since.
            guard action.kind.worksWhileLocked || !Session.isLocked else { return }
            let outcome = Actions.perform(action) { late in
                Log.add(.action, "\(slot.title) → \(action.title): \(late.label)")
                if showHUD { HUD.shared.toast(corner: corner, symbol: late.symbol, label: late.label) }
            }
            Log.add(.action, "\(slot.title) → \(action.title): " + (outcome.ok ? "done" : outcome.label))
            if outcome.ok { Haptics.tick(.action) }
            if showHUD {
                HUD.shared.toast(corner: corner, symbol: outcome.symbol, label: outcome.label, atLockScreen: action.kind.worksWhileLocked)
            }
        }
    }

    private func percent(_ level: Double) -> String {
        "\(Int((level * 100).rounded())) %"
    }
}
