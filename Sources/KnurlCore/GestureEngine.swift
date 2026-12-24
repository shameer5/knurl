import Foundation

/// Physical size of a trackpad's touch surface.
public struct PadGeometry: Equatable, Sendable {
    public var widthMM: Double
    public var heightMM: Double

    public init(widthMM: Double, heightMM: Double) {
        self.widthMM = widthMM
        self.heightMM = heightMM
    }

    /// 13" MacBook Air trackpad; used when a device does not report its size.
    public static let fallback = PadGeometry(widthMM: 122, heightMM: 74)
}

/// One finger in contact with the pad.
/// Coordinates are normalized: x 0 = left … 1 = right, y 0 = front (near you) … 1 = back (near the keyboard).
public struct TouchSample: Equatable, Sendable {
    public var id: Int32
    public var x: Double
    public var y: Double
    /// Long axis of the contact ellipse. Fingertips are roughly 7–12 mm, palms far larger.
    public var majorAxisMM: Double

    public init(id: Int32, x: Double, y: Double, majorAxisMM: Double = 8) {
        self.id = id
        self.x = x
        self.y = y
        self.majorAxisMM = majorAxisMM
    }
}

public struct EngineConfig: Equatable, Sendable {
    public var geometry = PadGeometry.fallback
    public var edgeWidthMM = 8.0
    public var cornerSizeMM = 13.0
    public var activeEdges: Set<PadEdge> = []
    public var activeCorners: Set<PadCorner> = []
    public var cornerTapsRequired = 2
    public var activationMM = 3.0

    // Feel constants. Chosen by reasoning about real trackpads, not yet tuned by hand:
    // change them here (or from the debug console) after testing on hardware.

    /// The activation distance must be covered within this many seconds, which rejects slow palm drift.
    public var activationWindow = 0.4
    /// Travel along the edge must exceed travel across it by this factor.
    public var dominance = 2.0
    /// A finger must have been down, alone, this long before its slide can begin.
    /// The second finger of a scroll usually lands inside it.
    public var settleTime = 0.07
    /// Contacts with a longer major axis are treated as palms.
    public var maxFingerMajorAxisMM = 22.0
    public var tapMaxDuration = 0.35
    public var tapMaxTravelMM = 2.5
    /// A touch that lands in a corner sooner than this after one left it is the same contact flickering, not a second tap.
    public var minTapGap = 0.04
    /// Longest gap between the taps of a double tap.
    public var multiTapInterval = 0.45
    /// After a corner fires, corner taps are ignored for this long.
    public var triggerCooldown = 0.4
    /// After a corner tap, the click macOS synthesizes for tap-to-click is swallowed for this long.
    public var syntheticClickWindow = 0.5
    /// Share of an edge a fingertip's centre can actually travel; a full slide across it covers the full range.
    public var usableSpan = 0.85

    public init() {}

    /// Distance from a point to an edge of the pad, in millimetres.
    public func depthMM(of edge: PadEdge, x: Double, y: Double) -> Double {
        switch edge {
        case .left: x * geometry.widthMM
        case .right: (1 - x) * geometry.widthMM
        case .top: (1 - y) * geometry.heightMM
        case .bottom: y * geometry.heightMM
        }
    }

    /// The corner zone containing a point, whether or not that corner has an action.
    public func corner(atX x: Double, y: Double) -> PadCorner? {
        let w = cornerSizeMM / geometry.widthMM
        let h = cornerSizeMM / geometry.heightMM
        let left = x <= w, right = x >= 1 - w, top = y >= 1 - h, bottom = y <= h
        if top, left { return .topLeft }
        if top, right { return .topRight }
        if bottom, left { return .bottomLeft }
        if bottom, right { return .bottomRight }
        return nil
    }

    /// Edge zones containing a point (two near a corner), whether or not those edges are active.
    public func edges(atX x: Double, y: Double) -> [PadEdge] {
        PadEdge.allCases.filter { depthMM(of: $0, x: x, y: y) <= edgeWidthMM }
    }
}

public enum EngineEvent: Equatable, Sendable {
    /// `position` is 0…1 along the edge (front→back for left/right, left→right for top/bottom).
    case slideBegan(PadEdge, position: Double)
    /// `delta` is a signed share of the full range since the previous event; positive is up or right.
    case slideChanged(PadEdge, delta: Double, position: Double)
    case slideEnded(PadEdge)
    case cornerTriggered(PadCorner)
}

/// A corner on its way to firing: the first tap of a double tap has landed there.
public struct ArmedCorner: Equatable, Sendable {
    public let corner: PadCorner
    /// When the wait for the next tap runs out. A new hit on the same corner moves it on.
    public let until: Double

    public init(corner: PadCorner, until: Double) {
        self.corner = corner
        self.until = until
    }
}

/// Turns raw touch frames into edge slides and corner taps.
///
/// Pure and deterministic: time comes in with every call, so tests can replay synthetic frames.
/// Thread-safe; touch frames arrive on the multitouch thread and clicks on the main thread.
public final class GestureEngine: @unchecked Sendable {
    private struct Track {
        let id: Int32
        let startTime: Double
        let startX: Double
        let startY: Double
        var x: Double
        var y: Double
        var anchorX: Double
        var anchorY: Double
        var anchorTime: Double
        var travelMM = 0.0
        let startedAlone: Bool
        var hadCompany = false
        var candidates: [PadEdge]
        let startCorner: PadCorner?
        var clicked = false
        var isPalm: Bool
        var wasSlide = false
        /// Already on the pad when the engine started watching or the zones changed. Counts for nothing until it lifts.
        var stale = false
        /// The second half of one contact that dropped out for a moment.
        var flicker = false
    }

    private let lock = NSLock()
    private var cfg: EngineConfig
    private var tracks: [Int32: Track] = [:]
    private var slide: (id: Int32, edge: PadEdge, lastAlong: Double)?
    private var tapCorner: PadCorner?
    private var tapCount = 0
    private var lastHitTime = -Double.infinity
    private var cooldownUntil = -Double.infinity
    /// Corner taps whose tap-to-click click has not arrived yet, and when each stops waiting for it.
    private var echoes: [(corner: PadCorner, until: Double)] = []
    /// Buttons whose press was swallowed, so that the release is too.
    private var swallowed: Set<Int> = []
    /// The last touch to leave a corner zone, and whether it counted towards a trigger that has not fired.
    private var lastCornerLift: (corner: PadCorner, time: Double, pending: Bool)?
    private let staleBefore: Double

    /// Asked at the moment a slide would begin or a corner tap would count; return true to veto it (the user is typing).
    public var typingGuard: (() -> Bool)?
    /// Asked at the moment a slide would begin; return true to veto it (a mouse button is held, so the finger is dragging).
    /// Taps do not ask: the click macOS makes from a tap may already be down when the tap is judged.
    public var dragGuard: (() -> Bool)?
    /// Dev builds attach this to see every decision and why. Never set in release builds.
    public var trace: ((String) -> Void)?

    /// Touches first seen before `staleBefore` were resting on the pad when the engine started watching,
    /// so they did not land in any zone and count for nothing.
    public init(config: EngineConfig = EngineConfig(), staleBefore: Double = -.infinity) {
        cfg = config
        self.staleBefore = staleBefore
    }

    public var config: EngineConfig { lock.withLock { cfg } }

    /// Replaces the config and returns the end of a slide it cut short. Fingers already on the pad stay
    /// tracked but count for nothing until they lift, because the zones may have moved under them.
    public func update(_ config: EngineConfig) -> [EngineEvent] {
        lock.lock()
        defer { lock.unlock() }
        guard config != cfg else { return [] }
        cfg = config
        for id in tracks.keys {
            tracks[id]?.stale = true
            tracks[id]?.candidates = []
        }
        forgetTaps()
        return endSlide(because: "settings changed")
    }

    /// Forgets every touch, as when the trackpad stops reporting. Returns the end of a slide it cut short.
    public func reset() -> [EngineEvent] {
        lock.lock()
        defer { lock.unlock() }
        tracks = [:]
        forgetTaps()
        return endSlide(because: "the trackpad stopped")
    }

    private func forgetTaps() {
        tapCorner = nil
        tapCount = 0
        echoes = []
        lastCornerLift = nil
    }

    private func endSlide(because reason: String) -> [EngineEvent] {
        guard let current = slide else { return [] }
        slide = nil
        trace?("slide ended on \(current.edge.rawValue) edge: \(reason)")
        return [.slideEnded(current.edge)]
    }

    public var isSliding: Bool { lock.withLock { slide != nil } }

    /// The corner that has been hit, but not yet often enough to fire. Nil once a further hit would no longer count
    /// with the last. Asking changes nothing: what `process` and `mouseDown` return never mentions it.
    public func armed(at time: Double) -> ArmedCorner? {
        lock.withLock {
            guard let tapCorner, time - lastHitTime <= cfg.multiTapInterval else { return nil }
            return ArmedCorner(corner: tapCorner, until: lastHitTime + cfg.multiTapInterval)
        }
    }

    /// One-line description of what the engine is doing, for the debug console.
    public var debugSummary: String {
        lock.withLock {
            if let slide { return "sliding \(slide.edge.rawValue)" }
            if let pending = tracks.values.first(where: { !$0.candidates.isEmpty }) {
                return "candidate: " + pending.candidates.map(\.rawValue).joined(separator: " / ")
            }
            return tracks.isEmpty ? "idle" : "\(tracks.count) contact(s), no candidate"
        }
    }

    // MARK: Touch frames

    /// Feed every frame, including empty ones. `touches` holds only fingers in contact.
    public func process(_ touches: [TouchSample], time: Double) -> [EngineEvent] {
        lock.lock()
        defer { lock.unlock() }
        var events: [EngineEvent] = []

        // Lifts first, so a finger that lands in the frame another leaves still starts alone.
        let present = Set(touches.map(\.id))
        for id in tracks.keys.filter({ !present.contains($0) }) {
            if let track = tracks.removeValue(forKey: id) { lift(track, time: time, into: &events) }
        }

        for touch in touches {
            if var track = tracks[touch.id] {
                track.x = touch.x
                track.y = touch.y
                track.travelMM = max(track.travelMM, distanceMM(touch.x - track.startX, touch.y - track.startY))
                if touch.majorAxisMM > cfg.maxFingerMajorAxisMM { track.isPalm = true }
                tracks[touch.id] = track
            } else {
                begin(touch, time: time)
            }
        }
        if touches.count > 1 {
            for id in tracks.keys { tracks[id]?.hadCompany = true }
        }

        if let current = slide {
            if let track = tracks[current.id] {
                let along = current.edge.isVertical ? track.y : track.x
                if along != current.lastAlong {
                    events.append(.slideChanged(current.edge,
                                                delta: (along - current.lastAlong) / cfg.usableSpan,
                                                position: position(along)))
                    slide?.lastAlong = along
                }
            }
        } else {
            for id in tracks.keys.sorted() where slide == nil {
                tryActivate(id, time: time, into: &events)
            }
        }
        return events
    }

    private func begin(_ touch: TouchSample, time: Double) {
        let alone = tracks.isEmpty
        let stale = time < staleBefore
        let edges = stale ? [] : cfg.edges(atX: touch.x, y: touch.y).filter { cfg.activeEdges.contains($0) }
        let zone = cfg.corner(atX: touch.x, y: touch.y)
        let corner = zone.flatMap { cfg.activeCorners.contains($0) ? $0 : nil }

        // One contact that dropped out for a frame or came back under a new id is not two taps.
        // ponytail: neither half counts, so a tap that flickers is lost. Join the halves into one tap
        // if real trackpads turn out to do this.
        var flicker = false
        if let last = lastCornerLift, last.corner == zone, time - last.time < cfg.minTapGap {
            flicker = true
            if last.pending {
                tapCorner = nil
                tapCount = 0
                trace?("\(last.corner.rawValue) corner: last hit taken back, the contact only flickered")
            }
        }

        var track = Track(id: touch.id, startTime: time, startX: touch.x, startY: touch.y,
                          x: touch.x, y: touch.y,
                          anchorX: touch.x, anchorY: touch.y, anchorTime: time,
                          startedAlone: alone, candidates: edges, startCorner: corner,
                          isPalm: touch.majorAxisMM > cfg.maxFingerMajorAxisMM)
        track.stale = stale
        track.flicker = flicker
        tracks[touch.id] = track
        if !edges.isEmpty || corner != nil {
            let zones = edges.map { "\($0.rawValue) edge" } + (corner.map { ["\($0.rawValue) corner"] } ?? [])
            trace?("touch \(touch.id) down in " + zones.joined(separator: ", ") + (alone ? "" : " (not alone)"))
        }
    }

    private func tryActivate(_ id: Int32, time: Double, into events: inout [EngineEvent]) {
        guard var track = tracks[id], !track.candidates.isEmpty else { return }
        defer { tracks[id] = track }

        if track.isPalm || !track.startedAlone || track.hadCompany {
            let reason = track.isPalm ? "palm-sized contact" : "other fingers on the pad"
            trace?("touch \(id): no slide, \(reason)")
            track.candidates = []
            return
        }

        // Measuring from a recent anchor instead of the touch-down point means only brisk movement activates:
        // a resting palm creeping along the edge never covers the distance inside one window.
        if time - track.anchorTime > cfg.activationWindow {
            track.anchorX = track.x
            track.anchorY = track.y
            track.anchorTime = time
        }

        let x = track.x, y = track.y
        let leaveDepth = cfg.edgeWidthMM * 2 + 1
        track.candidates.removeAll { edge in
            guard cfg.depthMM(of: edge, x: x, y: y) > leaveDepth else { return false }
            trace?("touch \(id): no slide on \(edge.rawValue), moved in from the edge")
            return true
        }

        guard time - track.startTime >= cfg.settleTime else { return }

        var best: (edge: PadEdge, along: Double)?
        for edge in track.candidates {
            let dx = (x - track.anchorX) * cfg.geometry.widthMM
            let dy = (y - track.anchorY) * cfg.geometry.heightMM
            let along = edge.isVertical ? dy : dx
            let across = edge.isVertical ? dx : dy
            if abs(along) >= cfg.activationMM, abs(along) >= cfg.dominance * abs(across),
               abs(along) > abs(best?.along ?? 0) {
                best = (edge, along)
            }
        }
        guard let best else { return }

        track.candidates = []
        if typingGuard?() == true {
            trace?("touch \(id): no slide, keys were pressed a moment ago")
            return
        }
        if dragGuard?() == true {
            trace?("touch \(id): no slide, a mouse button is held")
            return
        }
        track.wasSlide = true
        let along = best.edge.isVertical ? y : x
        slide = (id, best.edge, along)
        trace?("touch \(id): slide began on \(best.edge.rawValue) edge")
        events.append(.slideBegan(best.edge, position: position(along)))
    }

    private func lift(_ track: Track, time: Double, into events: inout [EngineEvent]) {
        let pending = finish(track, time: time, into: &events)
        if let zone = cfg.corner(atX: track.x, y: track.y) { lastCornerLift = (zone, time, pending) }
    }

    /// Returns whether the touch counted towards a corner trigger that has not fired yet.
    private func finish(_ track: Track, time: Double, into events: inout [EngineEvent]) -> Bool {
        if let current = slide, current.id == track.id {
            slide = nil
            trace?("touch \(track.id): slide ended on \(current.edge.rawValue) edge")
            events.append(.slideEnded(current.edge))
            return false
        }
        guard let corner = track.startCorner, !track.clicked, !track.wasSlide else { return false }

        let held = time - track.startTime
        var reason: String?
        if track.stale {
            reason = "the finger was already on the pad"
        } else if track.flicker {
            reason = "the contact only flickered"
        } else if track.isPalm {
            reason = "palm-sized contact"
        } else if !track.startedAlone || track.hadCompany {
            reason = "other fingers on the pad"
        } else if held > cfg.tapMaxDuration {
            reason = String(format: "held %.2f s, limit %.2f", held, cfg.tapMaxDuration)
        } else if track.travelMM > cfg.tapMaxTravelMM {
            reason = String(format: "moved %.1f mm, limit %.1f", track.travelMM, cfg.tapMaxTravelMM)
        } else if cfg.corner(atX: track.x, y: track.y) != corner {
            reason = "left the corner"
        }
        // A thumb brushing a top corner mid-sentence is not a tap. Physical clicks are deliberate and skip this.
        if reason == nil, typingGuard?() == true { reason = "keys were pressed a moment ago" }
        if let reason {
            trace?("\(corner.rawValue) corner: tap ignored, \(reason)")
            return false
        }
        // Zero means taps on this trackpad do not click, so there is no click to wait for.
        echoes.removeAll { $0.until < time }
        if cfg.syntheticClickWindow > 0 { echoes.append((corner, time + cfg.syntheticClickWindow)) }
        return hit(corner, time: time, into: &events)
    }

    /// Returns whether the hit counted towards a trigger that has not fired yet.
    @discardableResult
    private func hit(_ corner: PadCorner, time: Double, into events: inout [EngineEvent]) -> Bool {
        guard time >= cooldownUntil else {
            trace?("\(corner.rawValue) corner: hit ignored, cooling down after a trigger")
            return false
        }
        if tapCorner == corner, time - lastHitTime <= cfg.multiTapInterval {
            tapCount += 1
        } else {
            tapCorner = corner
            tapCount = 1
        }
        lastHitTime = time
        trace?("\(corner.rawValue) corner: hit \(tapCount) of \(cfg.cornerTapsRequired)")
        guard tapCount >= cfg.cornerTapsRequired else { return true }
        tapCorner = nil
        tapCount = 0
        cooldownUntil = time + cfg.triggerCooldown
        events.append(.cornerTriggered(corner))
        return false
    }

    // MARK: Clicks

    /// Call for every mouse-down. Returns whether to swallow the click, plus any corner trigger it completed.
    public func mouseDown(time: Double, button: Int = 0) -> (swallow: Bool, events: [EngineEvent]) {
        lock.lock()
        defer { lock.unlock() }
        // A new press means the last one is over, even if its release never got here.
        swallowed.remove(button)
        guard !cfg.activeCorners.isEmpty else { return (false, []) }
        let sole = tracks.count == 1 ? tracks.values.first : nil

        // Tap-to-click turns a corner tap we already counted into a left click a moment later. Drop it, uncounted:
        // one click for each tap, and only if no finger is down or the one that is sits in that corner.
        echoes.removeAll { $0.until < time }
        let soleCorner = sole.flatMap { cfg.corner(atX: $0.x, y: $0.y) }
        if button == 0, let index = echoes.firstIndex(where: { tracks.isEmpty || $0.corner == soleCorner }) {
            let echo = echoes.remove(at: index)
            swallowed.insert(button)
            trace?("click swallowed: echo of the \(echo.corner.rawValue) corner tap")
            return (true, [])
        }

        // A physical press by the only finger on the pad, which landed in an active corner and is still there.
        if var track = sole, let corner = track.startCorner, !track.isPalm, !track.wasSlide, !track.stale,
           soleCorner == corner {
            track.clicked = true
            tracks[track.id] = track
            swallowed.insert(button)
            var events: [EngineEvent] = []
            trace?("click swallowed: pressed in the \(corner.rawValue) corner")
            hit(corner, time: time, into: &events)
            return (true, events)
        }
        return (false, [])
    }

    /// Call for every mouse-up. Returns whether to swallow it (its mouse-down was swallowed).
    public func mouseUp(button: Int = 0) -> Bool {
        lock.withLock { swallowed.remove(button) != nil }
    }

    // MARK: Geometry

    private func position(_ along: Double) -> Double {
        ((along - (1 - cfg.usableSpan) / 2) / cfg.usableSpan).clamped(to: 0...1)
    }

    private func distanceMM(_ dx: Double, _ dy: Double) -> Double {
        hypot(dx * cfg.geometry.widthMM, dy * cfg.geometry.heightMM)
    }
}
