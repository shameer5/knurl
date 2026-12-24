#if DEBUG
import AppKit
import KnurlCore

/// Everything worth pasting into a bug report, as plain text. Main thread only.
enum Diagnostics {
    /// Pure: reading the report changes nothing. `recording` is the file `copyReport` saved alongside it.
    static func report(recording: URL? = nil) -> String {
        let settings = SettingsStore.shared.settings
        let status = MultitouchBridge.shared.status
        var lines: [String] = []

        lines.append("Knurl diagnostic report")
        lines.append("when:      \(ISO8601DateFormatter().string(from: Date()))")
        lines.append("macOS:     \(ProcessInfo.processInfo.operatingSystemVersionString)")
        lines.append("model:     \(model)")
        lines.append("")
        lines.append("PERMISSIONS")
        lines.append("accessibility access: \(AXIsProcessTrusted())")
        lines.append("click tap installed:  \(ClickTap.shared.isInstalled)")
        lines.append("")
        lines.append("TRACKPAD")
        lines.append("framework loaded:     \(status.frameworkLoaded)")
        lines.append("frames received:      \(status.frameCount)")
        lines.append("last frame:           " + (status.lastFrameAge.map { String(format: "%.1f s ago", $0) } ?? "never"))
        lines.append("malformed frames:     \(status.malformedFrames)")
        if status.pads.isEmpty { lines.append("no trackpad found") }
        for pad in status.pads {
            lines.append(String(format: "pad: %.1f × %.1f mm, %@, family %d, recognizer: %@",
                                pad.geometry.widthMM, pad.geometry.heightMM,
                                pad.builtIn ? "built-in" : "external", pad.family, pad.engineSummary))
        }
        lines.append("")
        lines.append("SYSTEM LEVELS")
        for target in [EdgeTarget.volume, .brightness, .keyboard] {
            let value = SystemLevels.get(target).map { "\(Int(($0 * 100).rounded())) %" } ?? "unavailable"
            lines.append("\(target.title): \(value)")
        }
        lines.append("muted: " + (Audio.isMuted.map(String.init) ?? "unavailable"))
        lines.append("keyboard backlight suppressed by ambient light: \(KeyboardLight.isSuppressedByAmbientLight)")
        lines.append("")
        lines.append("SETTINGS")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        lines.append((try? encoder.encode(settings)).flatMap { String(data: $0, encoding: .utf8) } ?? "unreadable")
        lines.append("")
        lines.append("TOUCH RECORDING (replay with: Knurl --replay <file>)")
        lines.append(recording.map(place(of:)) ?? "saved to a file when this report is copied")
        lines.append("")
        lines.append("LOG (last 200 lines)")
        lines.append(Log.store.text(last: 200))
        return lines.joined(separator: "\n")
    }

    /// A file's path as the report shows it: from `~` when it lies in the home folder. A path from the root
    /// starts with the account's name, and the report is pasted into public issues.
    static func place(of file: URL) -> String {
        (file.path as NSString).abbreviatingWithTildeInPath
    }

    /// Copies the report and saves the recent touches beside it, so the moment can be replayed.
    static func copyReport() {
        let recording = TouchRecorder.shared.save(settings: SettingsStore.shared.settings)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report(recording: recording), forType: .string)
    }

    private static var model: String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var buffer = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &buffer, &size, nil, 0)
        return String(cString: buffer)
    }
}
#endif
