#if DEBUG
import Foundation
import KnurlCore

/// Scripted fingers. Each script runs through its own recognizer and then the real router,
/// so everything after the trackpad itself can be exercised without touching it.
enum Simulator {
    enum Script: String, CaseIterable, Identifiable {
        case rightEdgeUp = "Right edge: slide up"
        case rightEdgeDown = "Right edge: slide down"
        case leftEdgeUp = "Left edge: slide up"
        case leftEdgeDown = "Left edge: slide down"
        case topEdgeRight = "Top edge: slide right"
        case topEdgeLeft = "Top edge: slide left"
        case doubleTapTopRight = "Top-right corner: double tap"
        case doubleTapTopLeft = "Top-left corner: double tap"
        case palmDrift = "Slow drift along the right edge"
        case diagonal = "Diagonal swipe in from the right edge"
        case twoFingers = "Right-edge slide with a second finger down"

        var id: String { rawValue }

        /// Scripts the recognizer is supposed to ignore: playing one should produce no events.
        var shouldBeIgnored: Bool { self == .palmDrift || self == .diagonal || self == .twoFingers }
    }

    /// One entry per 10 ms; each is the set of fingers in contact.
    static func frames(for script: Script) -> [[TouchSample]] {
        func line(_ from: (Double, Double), _ to: (Double, Double), seconds: Double, id: Int32 = 1) -> [[TouchSample]] {
            let steps = max(1, Int((seconds * 100).rounded()))
            return (0...steps).map { step in
                let f = Double(step) / Double(steps)
                return [TouchSample(id: id, x: from.0 + (to.0 - from.0) * f, y: from.1 + (to.1 - from.1) * f)]
            }
        }
        func pause(_ seconds: Double) -> [[TouchSample]] {
            Array(repeating: [], count: max(1, Int((seconds * 100).rounded())))
        }
        func doubleTap(_ point: (Double, Double)) -> [[TouchSample]] {
            line(point, point, seconds: 0.08) + pause(0.12) + line(point, point, seconds: 0.08, id: 2) + pause(0.05)
        }

        switch script {
        case .rightEdgeUp: return line((0.97, 0.25), (0.97, 0.70), seconds: 0.6) + pause(0.02)
        case .rightEdgeDown: return line((0.97, 0.70), (0.97, 0.25), seconds: 0.6) + pause(0.02)
        case .leftEdgeUp: return line((0.03, 0.25), (0.03, 0.70), seconds: 0.6) + pause(0.02)
        case .leftEdgeDown: return line((0.03, 0.70), (0.03, 0.25), seconds: 0.6) + pause(0.02)
        case .topEdgeRight: return line((0.25, 0.97), (0.75, 0.97), seconds: 0.6) + pause(0.02)
        case .topEdgeLeft: return line((0.75, 0.97), (0.25, 0.97), seconds: 0.6) + pause(0.02)
        case .doubleTapTopRight: return doubleTap((0.97, 0.95))
        case .doubleTapTopLeft: return doubleTap((0.03, 0.95))
        case .palmDrift: return line((0.97, 0.30), (0.97, 0.36), seconds: 3) + pause(0.02)
        case .diagonal: return line((0.97, 0.30), (0.55, 0.55), seconds: 0.35) + pause(0.02)
        case .twoFingers:
            return line((0.97, 0.25), (0.97, 0.70), seconds: 0.6).map { $0 + [TouchSample(id: 2, x: 0.45, y: 0.4)] } + pause(0.02)
        }
    }

    /// Runs a script instantly on the calling thread and returns what the recognizer emitted.
    @discardableResult
    static func run(_ script: Script, settings: KnurlSettings) -> [EngineEvent] {
        drive(script, settings: settings, realtime: false)
    }

    /// Plays a script at real speed in the background, with fingers shown on live trackpad views.
    static func play(_ script: Script, settings: KnurlSettings, completion: (([EngineEvent]) -> Void)? = nil) {
        DispatchQueue.global(qos: .userInitiated).async {
            let events = drive(script, settings: settings, realtime: true)
            DispatchQueue.main.async { completion?(events) }
        }
    }

    private static func drive(_ script: Script, settings: KnurlSettings, realtime: Bool) -> [EngineEvent] {
        let geometry = MultitouchBridge.shared.primaryGeometry
        let engine = GestureEngine(config: settings.engineConfig(geometry: geometry))
        engine.trace = { Log.add(.engine, "simulated: \($0)") }
        Log.add(.touch, "simulating “\(script.rawValue)”")

        var all: [EngineEvent] = []
        var armed: ArmedCorner?
        var time = ProcessInfo.processInfo.systemUptime
        for frame in frames(for: script) {
            let events = engine.process(frame, time: time)
            all += events
            GestureRouter.shared.handle(events)
            if engine.armed(at: time) != armed {
                armed = engine.armed(at: time)
                GestureRouter.shared.arm(armed)
            }
            time += 0.01
            guard realtime else { continue }
            let touches = frame.map {
                RawTouch(id: $0.id, state: 4, x: $0.x, y: $0.y, size: 1, majorAxisMM: $0.majorAxisMM, minorAxisMM: $0.majorAxisMM * 0.8)
            }
            DispatchQueue.main.async { TouchFeed.shared.ingest(touches, geometry: geometry) }
            usleep(10_000)
        }
        GestureRouter.shared.flush()
        if all.isEmpty { Log.add(.engine, "simulated: no gesture recognized") }
        return all
    }
}
#endif
