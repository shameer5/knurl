import AppKit
import KnurlCore

/// Turns engine events into effects: system levels, corner actions, haptics, and the HUD.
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

    private let queue = DispatchQueue(label: "knurl.router", qos: .userInteractive)

    // Touch frames arrive faster than system writes are worth making, so slide deltas pile up here
    // and one drain applies their sum.
    private let lock = NSLock()
    private var pending: [PadEdge: (delta: Double, position: Double)] = [:]
    private var drainScheduled = false

    // Only touched on `queue`.
    private var settings = KnurlSettings()
    private var active: ActiveSlide?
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
        for event in events {
            if case let .slideChanged(edge, delta, position) = event {
                lock.lock()
                pending[edge] = ((pending[edge]?.delta ?? 0) + delta, position)
                let schedule = !drainScheduled
                drainScheduled = true
                lock.unlock()
                if schedule { queue.async { self.drain() } }
            } else {
                queue.async { self.process(event) }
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

    private func process(_ event: EngineEvent) {
        switch event {
        case let .slideBegan(edge, _):
            beginSlide(on: edge)
        case let .slideEnded(edge):
            // With two trackpads, the end of a slide on the other one is not the end of this one.
            if active?.edge == edge { endSlide() }
        case let .cornerTriggered(corner):
            // Ahead of the action, which may take a moment.
            DispatchQueue.main.async { TouchFeed.shared.fire(corner) }
            fire(.corner(corner))
        case .slideChanged:
            break
        }
        DispatchQueue.main.async { TouchFeed.shared.events.send(event) }
    }

    private func beginSlide(on edge: PadEdge) {
        let target = settings[edge]
        guard settings.enabled, target != .off else {
            MultitouchBridge.shared.refusePointerHold()
            return
        }
        let level = SystemLevels.get(target)
        let muted = target == .volume && Audio.isMuted == true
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
        guard var slide = active, slide.available, let (delta, position) = moved[slide.edge] else { return }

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
