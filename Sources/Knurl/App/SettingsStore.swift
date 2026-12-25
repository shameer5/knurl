import AppKit
import KnurlCore
import ServiceManagement

/// The user's settings, saved to UserDefaults as one JSON value. Main thread only.
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore(defaults: .standard)
    private static let key = "settings"

    private let defaults: UserDefaults?
    /// Called after every change, once it is saved.
    var onChange: ((KnurlSettings) -> Void)?

    @Published var settings: KnurlSettings {
        didSet {
            guard settings != oldValue else { return }
            if let defaults, let data = try? JSONEncoder().encode(settings) { defaults.set(data, forKey: Self.key) }
            onChange?(settings)
        }
    }

    /// Pass nil for a store that never saves, for previews, snapshots and self-tests.
    init(defaults: UserDefaults?) {
        self.defaults = defaults
        if let data = defaults?.data(forKey: Self.key), let saved = try? JSONDecoder().decode(KnurlSettings.self, from: data) {
            settings = saved
        } else {
            settings = KnurlSettings()
        }
    }

    static func preview(_ settings: KnurlSettings = KnurlSettings()) -> SettingsStore {
        let store = SettingsStore(defaults: nil)
        store.settings = settings
        return store
    }

    /// Back to factory gestures, without showing onboarding again. Whether Knurl may ask GitHub by itself is not
    /// a gesture: a reset must not quietly switch that back on.
    func resetToDefaults() {
        var fresh = KnurlSettings()
        fresh.hasOnboarded = settings.hasOnboarded
        fresh.checksForUpdates = settings.checksForUpdates
        settings = fresh
    }
}

/// Accessibility access: needed to swallow corner clicks, to send keys and media keys, and to see what has the
/// keyboard before a seek key is pressed. Main thread only.
final class Permissions: ObservableObject {
    static let shared = Permissions(polling: true)

    @Published private(set) var accessibility: Bool
    var onChange: ((Bool) -> Void)?
    private var timer: Timer?

    private init(polling: Bool, accessibility: Bool = AXIsProcessTrusted()) {
        self.accessibility = accessibility
        guard polling else { return }
        // ponytail: polling. The grant happens in System Settings and there is no public callback for it;
        // one cheap check every 2 s keeps the click tap in step.
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.refresh() }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// A fixed answer, for previews and snapshots.
    static func preview(accessibility: Bool) -> Permissions {
        Permissions(polling: false, accessibility: accessibility)
    }

    func refresh() {
        let trusted = AXIsProcessTrusted()
        guard trusted != accessibility else { return }
        accessibility = trusted
        Log.add(.app, "Accessibility access \(trusted ? "granted" : "removed")")
        onChange?(trusted)
    }

    /// Asks macOS for Accessibility access, and opens the list in System Settings where it is given.
    ///
    /// macOS gives that access to a signature, and an ad-hoc signature is one exact copy's. After an update
    /// from such a copy, or to one signed with another certificate, the list can still show Knurl switched on
    /// while the new copy has none, and then there is nothing left to switch on. So whatever the list holds for
    /// Knurl is cleared first, and macOS asks afresh for the copy that is running.
    func requestAccessibility() {
        guard !AXIsProcessTrusted() else { return refresh() }
        if let id = Bundle.main.bundleIdentifier {
            let cleared = Self.forgetAccessibility(of: id)
            Log.add(.app, cleared ? "cleared the old Accessibility entry" : "the old Accessibility entry could not be cleared")
        }
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options) { openAccessibilitySettings() }
    }

    /// Takes an app out of the Accessibility list with the system's own tool for it, which needs no password.
    @discardableResult
    static func forgetAccessibility(of bundleID: String) -> Bool {
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        tool.arguments = ["reset", "Accessibility", bundleID]
        tool.standardOutput = FileHandle.nullDevice
        tool.standardError = FileHandle.nullDevice
        guard (try? tool.run()) != nil else { return false }
        tool.waitUntilExit()
        return tool.terminationStatus == 0
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}

enum LaunchAtLogin {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// Returns false if macOS refused (for example when running outside an app bundle).
    @discardableResult
    static func set(_ enabled: Bool) -> Bool {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return true
        } catch {
            Log.add(.app, "launch at login \(enabled ? "on" : "off") failed: \(error.localizedDescription)")
            return false
        }
    }
}
