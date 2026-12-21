import AppKit

/// The Shortcuts app, through the command-line tool macOS ships with it. Needs no permission.
enum ShortcutsApp {
    static let tool = URL(fileURLWithPath: "/usr/bin/shortcuts")
    static let app = URL(fileURLWithPath: "/System/Applications/Shortcuts.app")

    /// A process is only sure to report its end while something holds on to it. Main thread only.
    private static var running: Set<Process> = []

    /// The user's shortcuts by name. Takes a moment: call it off the main thread.
    static func names(tool: URL = tool) -> [String] {
        let process = Process()
        let output = Pipe()
        process.executableURL = tool
        process.arguments = ["list"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return [] }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? parse(String(decoding: data, as: UTF8.self)) : []
    }

    /// One name per line. Two shortcuts can share a name; the tool runs the first, so the list shows it once.
    static func parse(_ list: String) -> [String] {
        var seen = Set<String>()
        return list.split(whereSeparator: \.isNewline).map(String.init)
            .filter { seen.insert($0).inserted }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Starts the shortcut and says whether it could be started. `finished` hears on the main thread
    /// whether it ran to the end. Main thread only.
    @discardableResult
    static func run(_ name: String, tool: URL = tool, finished: @escaping (Bool) -> Void = { _ in }) -> Bool {
        let process = Process()
        process.executableURL = tool
        // "--" so that a name starting with a dash is not read as an option.
        process.arguments = ["run", "--", name]
        // The tool takes its input from stdin when there is one, and prints the shortcut's result.
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { process in
            DispatchQueue.main.async {
                running.remove(process)
                finished(process.terminationStatus == 0)
            }
        }
        do { try process.run() } catch { return false }
        running.insert(process)
        return true
    }

    #if DEBUG
    /// Runs two harmless system tools in place of the real one, so nothing of the user's is started.
    static func selfCheck() {
        assert(parse("Beta\nalpha\n\nBeta\nItem 10\nItem 9\n") == ["alpha", "Beta", "Item 9", "Item 10"])
        assert(parse("") == [])
        var endings: [String: Bool] = [:]
        for stand in ["true", "false"] {
            let started = run("anything", tool: URL(fileURLWithPath: "/usr/bin/\(stand)")) { endings[stand] = $0 }
            assert(started, "/usr/bin/\(stand) did not start")
        }
        assert(!run("anything", tool: URL(fileURLWithPath: "/nonexistent/shortcuts")), "a missing tool must not count as started")
        let deadline = Date().addingTimeInterval(5)
        while endings.count < 2, Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        assert(endings == ["true": true, "false": false], "tool endings were reported as \(endings)")
        assert(running.isEmpty)
    }
    #endif
}

/// The shortcut names for a picker, loaded in the background. Main thread only.
final class ShortcutList: ObservableObject {
    static let shared = ShortcutList()

    @Published private(set) var names: [String] = []
    /// False until the first load ends, so an empty list is not mistaken for "no shortcuts".
    @Published private(set) var isLoaded = false
    private var isFixed = false

    func refresh() {
        guard !isFixed else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let names = ShortcutsApp.names()
            DispatchQueue.main.async {
                if self.names != names { self.names = names }
                if !self.isLoaded { self.isLoaded = true }
            }
        }
    }

    /// A fixed list that never asks the tool, for previews and snapshots.
    static func preview(_ names: [String]) -> ShortcutList {
        let list = ShortcutList()
        list.names = names
        list.isLoaded = true
        list.isFixed = true
        return list
    }
}
