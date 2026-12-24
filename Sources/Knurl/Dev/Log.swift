import Foundation

/// The running commentary the debug console shows. Compiles to nothing in release builds.
enum Log {
    enum Category: String, CaseIterable, Identifiable {
        /// Lifecycle: launch, settings, permissions.
        case app
        /// Trackpad devices and raw frames.
        case touch
        /// The recognizer's decisions, with reasons.
        case engine
        /// What a gesture did.
        case action
        /// Values written to the system.
        case system
        /// The click tap.
        case tap
        /// The motion sensor: knocks on the case and double taps beside the trackpad.
        case motion
        var id: String { rawValue }
    }

    #if DEBUG
    static let store = LogStore()

    static func add(_ category: Category, _ message: @autoclosure () -> String) {
        let text = message()
        let time = Date()
        // What a tap on the case led to also goes in the tap journal, and why an unlock stopped: at a lock
        // screen there is no console to read, and one try has to say which step refused.
        if tapJournalLines.contains(where: text.hasPrefix) { journal(text, in: "palm-taps-journal.txt") }
        // The overlay journal does the same for the lock screen: what became of an overlay there, whether a touch at
        // an edge or a corner arrived at all, and what a slide did.
        if text.hasPrefix("lock screen overlay: ") || (category == .engine || text.contains(" slide ")) && Session.isLocked {
            journal(text, in: "overlay-journal.txt")
        }
        if Thread.isMainThread {
            store.append(time: time, category: category, message: text)
        } else {
            DispatchQueue.main.async { store.append(time: time, category: category, message: text) }
        }
    }

    /// A self-test shows overlays and goes through the unlock's steps too. Those are not anybody's, and stay out of the
    /// journals.
    private static let isCheck = CommandLine.arguments.contains("--selftest")
    private static let tapJournalLines = ["unlock: ", "Double tap beside the trackpad → ", "Triple tap beside the trackpad → ",
                                          "motion sensor ", "the motion sensor ", "the keychain would not give "]

    /// The developer build also keeps some lines in a file under `~/Library/Logs/Knurl`, to be read after the
    /// fact. What may go in one is said where it is written. The release build has no such thing: this is
    /// only called from behind `#if DEBUG`, so that not even a file's name is in it.
    static func journal(_ line: String, in name: String) {
        guard !isCheck else { return }
        // Lines come from several threads. One writer at a time.
        guard Thread.isMainThread else { return DispatchQueue.main.async { journal(line, in: name) } }
        let folder = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent("Logs/Knurl", isDirectory: true)
        let file = folder.appendingPathComponent(name)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // ponytail: starts over at half a megabyte, about ten thousand lines. Rotate if the history ever matters.
        if let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 500_000 { try? FileManager.default.removeItem(at: file) }
        let stamp = ISO8601DateFormatter().string(from: Date())
        guard let data = "\(stamp)  \(line)\n".data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: file) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: file)
        }
    }
    #else
    @inline(__always) static func add(_ category: Category, _ message: @autoclosure () -> String) {}
    #endif
}

#if DEBUG
struct LogLine: Identifiable, Equatable {
    let id: Int
    let time: Date
    let category: Log.Category
    let message: String

    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    var timestamp: String { Self.clock.string(from: time) }
    var text: String { "\(timestamp)  \(category.rawValue.padding(toLength: 6, withPad: " ", startingAt: 0))  \(message)" }
}

/// Main thread only.
final class LogStore: ObservableObject {
    @Published private(set) var lines: [LogLine] = []
    private var nextID = 0
    private let limit = 2000

    func append(time: Date, category: Log.Category, message: String) {
        lines.append(LogLine(id: nextID, time: time, category: category, message: message))
        nextID += 1
        if lines.count > limit { lines.removeFirst(lines.count - limit) }
    }

    func clear() {
        lines.removeAll()
    }

    func text(last count: Int? = nil) -> String {
        (count.map { Array(lines.suffix($0)) } ?? lines).map(\.text).joined(separator: "\n")
    }
}
#endif
