import AppKit
import UniformTypeIdentifiers

/// The apps a corner or a palm rest can open. An app is remembered by its bundle identifier, so it is still
/// found after it has been moved or updated.
enum Apps {
    static func url(of id: String) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
    }

    /// The name the Finder shows, without ".app". nil if the app is not on this Mac.
    static func name(of id: String) -> String? {
        url(of: id).map { url in
            let shown = FileManager.default.displayName(atPath: url.path)
            return shown.hasSuffix(".app") ? String(shown.dropLast(4)) : shown
        }
    }

    static func icon(of id: String) -> NSImage? {
        url(of: id).map { NSWorkspace.shared.icon(forFile: $0.path) }
    }

    /// The system's file panel, opened on the Applications folder. Hands back the chosen app's bundle identifier.
    static func choose(then pick: @escaping (String) -> Void) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Choose the app to open"
        panel.prompt = "Choose"
        panel.begin { response in
            guard response == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
            pick(id)
        }
    }
}
