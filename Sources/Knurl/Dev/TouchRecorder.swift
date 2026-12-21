#if DEBUG
import Foundation
import KnurlCore

/// Keeps the most recent contact frames and clicks exactly as the engine received them, so a misfire can be
/// saved and played back through a fresh engine: `Knurl --replay <file>`.
///
/// One trackpad per recording: touching a different trackpad starts a new one.
final class TouchRecorder {
    static let shared = TouchRecorder()

    enum Entry: Equatable {
        case frame(time: Double, touches: [TouchSample])
        /// "down" and "up" are clicks of the left button, "down1" and "up1" of the right. "typing" and "held"
        /// say what the guards would have answered during the frame just before them. They are written for
        /// every frame, asked or not, so a recording still replays truthfully after the recognizer changes.
        case mark(time: Double, what: String)

        var time: Double {
            switch self {
            case let .frame(time, _), let .mark(time, _): time
            }
        }
    }

    struct Recording: Equatable {
        var geometry = PadGeometry.fallback
        var settings = KnurlSettings()
        var entries: [Entry] = []
    }

    private let lock = NSLock()
    private var entries: [Entry] = []
    private var geometry = PadGeometry.fallback
    private var device: UInt64 = 0
    /// About a minute of continuous touching.
    private let capacity = 8000

    func frame(_ touches: [TouchSample], time: Double, geometry: PadGeometry, device: UInt64, typing: Bool, held: Bool) {
        lock.withLock {
            if device != self.device {
                self.device = device
                entries.removeAll()
            }
            self.geometry = geometry
            // An idle pad repeats empty frames; the engine only needs the first.
            if touches.isEmpty, case .frame(_, let last)? = entries.last, last.isEmpty { return }
            append(.frame(time: time, touches: touches))
            if typing { append(.mark(time: time, what: "typing")) }
            if held { append(.mark(time: time, what: "held")) }
        }
    }

    func mark(_ what: String, time: Double = ProcessInfo.processInfo.systemUptime) {
        lock.withLock { append(.mark(time: time, what: what)) }
    }

    private func append(_ entry: Entry) {
        entries.append(entry)
        if entries.count > capacity + 1000 { entries.removeFirst(1000) }
    }

    func recording(settings: KnurlSettings) -> Recording {
        lock.withLock { Recording(geometry: geometry, settings: settings, entries: entries) }
    }

    /// Writes the recording to ~/Library/Logs/Knurl and returns the file; nil when there is nothing to save.
    func save(settings: KnurlSettings) -> URL? {
        let recording = recording(settings: settings)
        guard !recording.entries.isEmpty,
              let logs = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first else { return nil }
        let folder = logs.appendingPathComponent("Logs/Knurl", isDirectory: true)
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd-HHmmss"
        let file = folder.appendingPathComponent("touches-\(stamp.string(from: Date())).txt")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try recording.text.write(to: file, atomically: true, encoding: .utf8)
            // Keep the newest twenty; the names sort by time.
            let old = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent.hasPrefix("touches-") }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
                .dropLast(20)
            for stale in old { try? FileManager.default.removeItem(at: stale) }
            return file
        } catch {
            Log.add(.app, "could not save touch recording: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: Listen

    /// `Knurl --listen [seconds]`: watches the real trackpad with default settings and prints what the recognizer
    /// would do, without doing any of it. No level changes, no action runs and the pointer is never held, so it is
    /// safe to leave running during ordinary work to count false triggers. Saves the touches for `--replay`.
    static func listen(_ arguments: [String]) -> Int32 {
        let seconds = arguments.first.flatMap(Double.init) ?? 30
        var settings = KnurlSettings()
        settings.freezePointer = false
        let lock = NSLock()
        var events: [EngineEvent] = []
        MultitouchBridge.shared.onEvents = { new in lock.withLock { events += new } }
        MultitouchBridge.shared.apply(settings)
        MultitouchBridge.shared.start()
        print("listening for \(Int(seconds)) s; use the trackpad as usual, nothing will be changed")
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
        let status = MultitouchBridge.shared.status
        MultitouchBridge.shared.stop()
        RunLoop.main.run(until: Date().addingTimeInterval(0.1)) // the log arrives through the main queue
        print(Log.store.text())

        let all = lock.withLock { events }
        let slides = all.compactMap { if case let .slideBegan(edge, _) = $0 { edge.rawValue } else { nil } }
        let corners = all.compactMap { if case let .cornerTriggered(corner) = $0 { corner.rawValue } else { nil } }
        print("\(status.frameCount) frames, \(status.malformedFrames) malformed")
        print("slides: \(slides.isEmpty ? "none" : slides.joined(separator: ", "))")
        print("corner triggers: \(corners.isEmpty ? "none" : corners.joined(separator: ", "))")
        if let file = shared.save(settings: settings) { print("touches saved to \(file.path)") }
        return 0
    }

    // MARK: Replay

    /// `Knurl --replay <file>`: prints every decision the engine makes for a saved recording.
    static func replay(_ arguments: [String]) -> Int32 {
        guard let path = arguments.first else {
            print("usage: Knurl --replay <recording.txt>")
            return 2
        }
        guard let text = try? String(contentsOfFile: path, encoding: .utf8), let recording = Recording(text: text) else {
            print("could not read a touch recording from \(path)")
            return 1
        }
        print(String(format: "pad %.1f × %.1f mm, %d entries", recording.geometry.widthMM, recording.geometry.heightMM,
                     recording.entries.count))
        var clock = 0.0
        let events = recording.run { print(String(format: "%9.3f  ", clock) + $0) } clock: { clock = $0 }
        print(events.isEmpty ? "no gesture recognized" : "\(events.count) event(s)")
        return 0
    }
}

extension TouchRecorder.Recording {
    /// Feeds the recording through a fresh engine and returns everything it emitted, in order.
    /// `clock` is told the time of each entry before it is processed, so `log` lines can be timestamped.
    func run(log: ((String) -> Void)? = nil, clock: ((Double) -> Void)? = nil) -> [EngineEvent] {
        let engine = GestureEngine(config: settings.engineConfig(geometry: geometry))
        var guards: Set<String> = []
        engine.typingGuard = { guards.contains("typing") }
        engine.dragGuard = { guards.contains("held") }
        engine.trace = log
        let ordered = entries.enumerated().sorted { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }.map(\.element)
        let start = ordered.first?.time ?? 0
        var all: [EngineEvent] = []
        for (index, entry) in ordered.enumerated() {
            clock?(entry.time - start)
            var events: [EngineEvent] = []
            switch entry {
            case let .frame(time, touches):
                guards = []
                var next = index + 1
                while next < ordered.count, case let .mark(_, what) = ordered[next] {
                    guards.insert(what)
                    next += 1
                }
                events = engine.process(touches, time: time)
            case let .mark(time, what) where what.hasPrefix("down"):
                let result = engine.mouseDown(time: time, button: Int(what.dropFirst(4)) ?? 0)
                log?("mouse down" + (result.swallow ? " (swallowed)" : ""))
                events = result.events
            case let .mark(_, what) where what.hasPrefix("up"):
                log?("mouse up" + (engine.mouseUp(button: Int(what.dropFirst(2)) ?? 0) ? " (swallowed)" : ""))
            case .mark:
                break
            }
            for event in events { log?("→ " + Self.describe(event)) }
            all += events
        }
        return all
    }

    private static func describe(_ event: EngineEvent) -> String {
        switch event {
        case let .slideBegan(edge, position):
            String(format: "slide began on the %@ edge at %.0f %%", edge.rawValue, position * 100)
        case let .slideChanged(edge, delta, position):
            String(format: "%@ edge %+.1f %% (finger at %.0f %%)", edge.rawValue, delta * 100, position * 100)
        case let .slideEnded(edge):
            "slide ended on the \(edge.rawValue) edge"
        case let .cornerTriggered(corner):
            "\(corner.rawValue) corner triggered"
        }
    }

    /// Plain text, one entry per line: seconds since the first entry, then either `id:x,y,majorAxisMM` per finger
    /// (nothing after the time means no fingers) or a mark.
    var text: String {
        var lines = ["# knurl touch recording 1", "# geometry \(geometry.widthMM) \(geometry.heightMM)"]
        if let json = try? JSONEncoder().encode(settings), let string = String(data: json, encoding: .utf8) {
            lines.append("# settings \(string)")
        }
        let start = entries.first?.time ?? 0
        for entry in entries {
            let time = String(format: "%.4f", entry.time - start)
            switch entry {
            case let .frame(_, touches):
                lines.append(([time] + touches.map { String(format: "%d:%.5f,%.5f,%.1f", $0.id, $0.x, $0.y, $0.majorAxisMM) })
                    .joined(separator: " "))
            case let .mark(_, what):
                lines.append("\(time) \(what)")
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    init?(text: String) {
        self.init()
        var sawHeader = false
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 2).map(String.init)
            if line.hasPrefix("#") {
                if line.hasPrefix("# knurl touch recording") { sawHeader = true }
                if parts.count == 3, parts[1] == "geometry" {
                    let size = parts[2].split(separator: " ").compactMap { Double($0) }
                    if size.count == 2 { geometry = PadGeometry(widthMM: size[0], heightMM: size[1]) }
                }
                if parts.count == 3, parts[1] == "settings",
                   let decoded = try? JSONDecoder().decode(KnurlSettings.self, from: Data(parts[2].utf8)) {
                    settings = decoded
                }
                continue
            }
            let fields = line.split(separator: " ")
            guard let first = fields.first, let time = Double(first) else { return nil }
            if fields.count == 2, !fields[1].contains(":") {
                entries.append(.mark(time: time, what: String(fields[1])))
                continue
            }
            var touches: [TouchSample] = []
            for field in fields.dropFirst() {
                let halves = field.split(separator: ":")
                let numbers = halves.count == 2 ? halves[1].split(separator: ",").compactMap { Double($0) } : []
                guard let id = halves.first.flatMap({ Int32($0) }), numbers.count == 3 else { return nil }
                touches.append(TouchSample(id: id, x: numbers[0], y: numbers[1], majorAxisMM: numbers[2]))
            }
            entries.append(.frame(time: time, touches: touches))
        }
        guard sawHeader else { return nil }
    }
}
#endif
