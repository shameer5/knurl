import Foundation

/// One touch exactly as the trackpad reports it, hovering fingers included.
public struct RawTouch: Identifiable, Equatable, Sendable {
    public let id: Int32
    /// 1–2 hovering, 3 touching down, 4 touching, 5 lifting, 6–7 leaving.
    public let state: Int32
    /// 0 = left … 1 = right.
    public let x: Double
    /// 0 = front (near you) … 1 = back (near the keyboard).
    public let y: Double
    /// Unitless contact size; grows with pressure and area.
    public let size: Double
    public let majorAxisMM: Double
    public let minorAxisMM: Double

    public init(id: Int32, state: Int32, x: Double, y: Double, size: Double, majorAxisMM: Double, minorAxisMM: Double) {
        self.id = id
        self.state = state
        self.x = x
        self.y = y
        self.size = size
        self.majorAxisMM = majorAxisMM
        self.minorAxisMM = minorAxisMM
    }

    public var isContact: Bool { state == 3 || state == 4 }
}

/// Reads the touch frames of Apple's private MultitouchSupport framework.
public enum TouchFrame {
    /// Bytes per touch, and where the fields we read sit. Reverse-engineered long ago and stable since.
    public static let stride = 96
    static let identifier = 16, state = 20, x = 32, y = 36, size = 48, majorAxis = 60, minorAxis = 64

    /// The touches in a frame, or nil when its numbers make no sense, which would mean the layout changed.
    /// Such a frame has to be dropped whole: the part of it that could be read would look like fingers
    /// lifting, and a lift is what fires a corner.
    public static func parse(_ data: UnsafeRawPointer?, count: Int) -> [RawTouch]? {
        guard (0...32).contains(count) else { return nil } // no trackpad reports that many fingers
        guard count > 0 else { return [] }
        guard let data else { return nil }
        var touches: [RawTouch] = []
        touches.reserveCapacity(count)
        for index in 0..<count {
            let touch = data + index * stride
            func number(_ offset: Int) -> Double { Double(touch.loadUnaligned(fromByteOffset: offset, as: Float.self)) }
            let state = touch.loadUnaligned(fromByteOffset: Self.state, as: Int32.self)
            let x = number(Self.x), y = number(Self.y), major = number(majorAxis)
            // NaN fails every comparison, so it is caught here as well.
            guard (0...7).contains(state), (-0.1...1.1).contains(x), (-0.1...1.1).contains(y),
                  major >= 0, major.isFinite else { return nil }
            touches.append(RawTouch(id: touch.loadUnaligned(fromByteOffset: identifier, as: Int32.self), state: state,
                                    x: x.clamped(to: 0...1), y: y.clamped(to: 0...1),
                                    size: number(size), majorAxisMM: major, minorAxisMM: number(minorAxis)))
        }
        return touches
    }
}
