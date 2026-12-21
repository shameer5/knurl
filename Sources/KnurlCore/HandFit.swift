import Foundation

/// Watches raw touch frames for one finger sliding along an edge of the pad, wherever the edge strips
/// are set at the moment. Hand fitting uses it to learn where a person's finger really rides.
public struct StrokeWatcher {
    public struct Stroke: Equatable, Sendable {
        public var edge: PadEdge
        /// How far from the edge the middle of the finger was while the slide got under way.
        /// That is the part the recognizer judges: once a slide has begun, wandering inwards does not end it.
        public var landingMM: Double
        /// The widest the contact got.
        public var majorAxisMM: Double

        public init(edge: PadEdge, landingMM: Double, majorAxisMM: Double) {
            self.edge = edge
            self.landingMM = landingMM
            self.majorAxisMM = majorAxisMM
        }
    }

    /// A slide has to cover this much of the edge to count; less is a flick or a tap.
    public static let minTravelMM = 20.0
    /// The stretch after touch-down over which the landing depth is taken.
    public static let landingTravelMM = 10.0
    /// A finger that lands deeper than this was not aiming at the edge.
    public static let maxLandingMM = 14.0

    public let geometry: PadGeometry
    private var id: Int32?
    private var path: [RawTouch] = []
    /// Another finger was down during this touch: nothing counts until the pad is empty again.
    private var spoiled = false

    public init(geometry: PadGeometry) {
        self.geometry = geometry
    }

    /// Feed every frame. Answers with a stroke on the frame where a finger that slid along an edge lifts.
    public mutating func feed(_ touches: [RawTouch]) -> Stroke? {
        let contacts = touches.filter(\.isContact)
        guard let finger = contacts.first else {
            defer {
                id = nil
                path = []
                spoiled = false
            }
            return spoiled ? nil : measure()
        }
        if contacts.count > 1 || (id != nil && id != finger.id) {
            spoiled = true
        } else if !spoiled {
            id = finger.id
            path.append(finger)
        }
        return nil
    }

    private func measure() -> Stroke? {
        guard let start = path.first else { return nil }
        func extent(_ value: (RawTouch) -> Double) -> Double {
            let values = path.map(value)
            return (values.max() ?? 0) - (values.min() ?? 0)
        }
        let acrossX = extent(\.x) * geometry.widthMM, acrossY = extent(\.y) * geometry.heightMM
        let vertical = acrossY >= acrossX
        let along = vertical ? acrossY : acrossX, across = vertical ? acrossX : acrossY
        // The same two-to-one rule the recognizer uses to tell a slide along an edge from a swipe.
        guard along >= Self.minTravelMM, across * 2 <= along else { return nil }

        let edge: PadEdge = vertical ? (start.x < 0.5 ? .left : .right) : (start.y < 0.5 ? .bottom : .top)
        var config = EngineConfig()
        config.geometry = geometry
        func travelled(_ touch: RawTouch) -> Double {
            vertical ? abs(touch.y - start.y) * geometry.heightMM : abs(touch.x - start.x) * geometry.widthMM
        }
        let landing = path.prefix { travelled($0) < Self.landingTravelMM }
            .map { config.depthMM(of: edge, x: $0.x, y: $0.y) }.max() ?? 0
        guard landing <= Self.maxLandingMM else { return nil }
        return Stroke(edge: edge, landingMM: landing, majorAxisMM: path.map(\.majorAxisMM).max() ?? 0)
    }
}

/// The two settings that depend on a person's hand, worked out from slides they made.
public struct HandFit: Equatable, Sendable {
    public var edgeWidthMM: Double
    public var palmLimitMM: Double

    public init(edgeWidthMM: Double, palmLimitMM: Double) {
        self.edgeWidthMM = edgeWidthMM
        self.palmLimitMM = palmLimitMM
    }

    public static let strokesNeeded = 3
    /// Only the latest few count, so one sloppy slide is forgotten by doing a few careful ones.
    public static let strokesKept = 5
    /// Room beyond the deepest landing seen: three slides do not show the whole spread of a hand.
    public static let edgeMarginMM = 2.0
    /// A palm is taken to be anything twice as wide as the fingertip that did the sliding.
    public static let palmFactor = 2.0

    /// nil until there are enough slides to go by.
    public static func from(_ strokes: [StrokeWatcher.Stroke]) -> HandFit? {
        guard strokes.count >= strokesNeeded else { return nil }
        let recent = strokes.suffix(strokesKept)
        let deepest = recent.map(\.landingMM).max() ?? 0, widest = recent.map(\.majorAxisMM).max() ?? 0
        let edge = ((deepest + edgeMarginMM) * 2).rounded() / 2 // the slider moves in half millimetres
        return HandFit(edgeWidthMM: edge.clamped(to: KnurlSettings.Limits.edgeWidthMM),
                       palmLimitMM: (widest * palmFactor).rounded().clamped(to: KnurlSettings.Limits.palmLimitMM))
    }
}
