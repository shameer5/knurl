#if DEBUG
import AppKit
import KnurlCore

/// `Knurl --motion [seconds] [--csv file] [--leave-on] [--passive]`: what the motion sensor says, in numbers.
/// `--passive` listens without switching the sensor on, which shows whether something else has it on.
/// `Knurl --motion --replay file`: a saved capture through the same detector, to try a change against real knocks.
enum MotionProbe {
    /// Everything downstream of the sensor, as the app runs it, with a line printed for each thing it decides.
    private struct Listener {
        var pairer = MotionPairer()
        var detector = KnockDetector()
        var recognizer = PalmTapRecognizer()
        var pairs = 0
        var jolts: [Float] = []
        var lines: [String] = []
        private var recent: [Vec3] = []

        mutating func feed(_ stream: MotionPairer.Stream, _ report: MotionReport, note: () -> String) {
            for pair in pairer.feed(stream, report) {
                pairs += 1
                recent.append(pair.push)
                if recent.count > detector.config.span {
                    jolts.append(Float((pair.push - recent.removeFirst()).length))
                }
                if let knock = detector.feed(push: pair.push, turn: pair.turn) {
                    recognizer.knock(knock)
                    let signature = knock.signature.map { String(format: "%+.2f", $0) }.joined(separator: " ")
                    lines.append(String(format: "  %7.3f s  knock  strength %.4f g  turn %.2f  snap %.0f a g  [%@]  %@",
                                        knock.time, knock.strength, knock.turn, knock.snap / knock.strength, signature, note()))
                }
                if let verdict = recognizer.poll(at: detector.time, still: detector.isStill) {
                    switch verdict {
                    case let .tap(tap):
                        lines.append(String(format: "  %7.3f s  %@ TAP, first knock at %.3f s", tap.time, tap.count == .double ? "DOUBLE" : "TRIPLE", tap.first))
                    case let .ignored(reason): lines.append(String(format: "  %7.3f s  knocks ignored: %@", detector.time, reason.rawValue))
                    }
                }
            }
        }

        func report() {
            print("\(pairs) samples paired, \(String(format: "%.1f", detector.time)) s of them")
            let sorted = jolts.sorted()
            if !sorted.isEmpty {
                func at(_ share: Double) -> Float { sorted[min(sorted.count - 1, Int(Double(sorted.count) * share))] }
                print(String(format: "jolt over %d samples: median %.5f, 99 in 100 under %.5f, 999 in 1000 under %.5f, largest %.5f g",
                             detector.config.span, at(0.5), at(0.99), at(0.999), sorted[sorted.count - 1]))
            }
            print(String(format: "background the detector settled on: %.5f g; lying still: %@", detector.background, detector.isStill ? "yes" : "no"))
            print("heard at a threshold of \(detector.config.threshold) g:")
            print(lines.isEmpty ? "  nothing" : lines.joined(separator: "\n"))
        }
    }

    static func run(_ arguments: [String]) -> Int32 {
        func value(after flag: String) -> String? {
            arguments.firstIndex(of: flag).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
        }
        if let file = value(after: "--replay") { return replay(file) }
        let seconds = arguments.first.flatMap(Double.init) ?? 5
        let csv = value(after: "--csv")
        guard MotionSensor.isAvailable else {
            print("this Mac has no motion sensor")
            return 1
        }

        let lock = NSLock()
        var listener = Listener()
        var counts = [0, 0]
        var lastCount: [UInt32?] = [nil, nil]
        var gaps = 0
        var rows: [String] = []
        func age(_ types: [CGEventType]) -> Double {
            types.map { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) }.min() ?? .infinity
        }

        MotionSensor.shared.listen { stream, report in
            lock.lock()
            defer { lock.unlock() }
            counts[stream.rawValue] += 1
            if let last = lastCount[stream.rawValue], report.count != last &+ 1 { gaps += 1 }
            lastCount[stream.rawValue] = report.count
            if csv != nil {
                rows.append("\(stream.rawValue),\(report.count),\(report.value.x),\(report.value.y),\(report.value.z),\(report.stamp)")
            }
            listener.feed(stream, report) {
                String(format: "key %.2f s ago, click %.2f s ago", age([.keyDown, .keyUp, .flagsChanged]),
                       age([.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp]))
            }
        }

        var usage = rusage()
        func cpu() -> Double {
            getrusage(RUSAGE_SELF, &usage)
            return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
        }
        let cpuBefore = cpu(), began = ProcessInfo.processInfo.systemUptime
        guard MotionSensor.shared.start(switchingOn: !arguments.contains("--passive")) else {
            print("the motion sensor would not open")
            return 1
        }
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
        let elapsed = ProcessInfo.processInfo.systemUptime - began, cpuUsed = cpu() - cpuBefore
        if arguments.contains("--leave-on") {
            print("left the sensor reporting, as a killed run would")
        } else {
            MotionSensor.shared.stop()
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))

        lock.lock()
        defer { lock.unlock() }
        for stream in MotionPairer.Stream.allCases {
            let count = counts[stream.rawValue]
            print("\(stream): \(count) reports in \(String(format: "%.1f", elapsed)) s, \(Int(Double(count) / elapsed)) a second")
        }
        print("gaps in the count: \(gaps)")
        print(String(format: "processor time: %.2f s of %.1f s, %.1f %% of one core", cpuUsed, elapsed, 100 * cpuUsed / elapsed))
        listener.report()
        if let csv {
            try? (["stream,count,x,y,z,stamp"] + rows).joined(separator: "\n").write(toFile: csv, atomically: true, encoding: .utf8)
            print("raw samples saved to \(csv)")
        }
        return 0
    }

    /// Rows of `stream,count,x,y,z,stamp`, in the order they arrived. An older capture's last column is not a stamp;
    /// `--no-stamp` reads it as none, and the two sensors are then lined up by arrival.
    private static func replay(_ file: String) -> Int32 {
        guard let text = try? String(contentsOfFile: file, encoding: .utf8) else {
            print("cannot read \(file)")
            return 1
        }
        let stamped = !CommandLine.arguments.contains("--no-stamp")
        var listener = Listener()
        for line in text.split(separator: "\n").dropFirst() {
            let fields = line.split(separator: ",")
            guard fields.count == 6, let which = Int(fields[0]), let count = UInt32(fields[1]),
                  let x = Double(fields[2]), let y = Double(fields[3]), let z = Double(fields[4]) else { continue }
            // Older captures name the sensors by their HID usage, 3 and 9.
            let stream: MotionPairer.Stream = which == 0 || which == 3 ? .accelerometer : .gyroscope
            let stamp = stamped ? UInt32(fields[5]) ?? 0 : 0
            listener.feed(stream, MotionReport(count: count, value: Vec3(x, y, z), stamp: stamp)) { "" }
        }
        listener.report()
        return 0
    }
}
#endif
