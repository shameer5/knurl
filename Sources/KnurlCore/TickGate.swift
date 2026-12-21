/// Decides when a slide should tick: once for each tenth it crosses and once on reaching either end.
/// The slack keeps a finger that rests on a boundary, or pushes against an end, from chattering.
public struct TickGate {
    public enum Tick: Equatable, Sendable { case detent, limit }

    public static let slack = 0.01
    private var step: Int
    private var pinned: Bool

    public init(level: Double) {
        step = min(9, max(0, Int(level * 10)))
        pinned = level <= 0 || level >= 1
    }

    public mutating func move(to level: Double) -> Tick? {
        let wasPinned = pinned
        if level <= 0 || level >= 1 {
            pinned = true
        } else if (Self.slack...(1 - Self.slack)).contains(level) {
            pinned = false
        }
        let before = step
        while step < 9, level >= Double(step + 1) / 10 + Self.slack { step += 1 }
        while step > 0, level < Double(step) / 10 - Self.slack { step -= 1 }
        if pinned, !wasPinned { return .limit }
        return step == before ? nil : .detent
    }
}
