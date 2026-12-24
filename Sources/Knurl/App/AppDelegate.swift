import AppKit
import KnurlCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusMenu: StatusMenu?
    /// Whether unlocking with a tap was on at the last look. nil before the first.
    private var unlockWasOn: Bool?

    /// Every copy of Knurl there is: the app and its developer build. Two of them running would each act on
    /// every gesture, so a mute would be done and undone at once.
    static let bundleIDs = ["com.shameer.knurl", "com.shameer.knurl.dev"]

    /// The other copies of Knurl among `running`, which a newly opened one asks to quit.
    static func others(among running: [(id: String?, pid: pid_t)], besides own: pid_t, sparing spared: pid_t? = nil) -> [pid_t] {
        running.filter { app in
            guard let id = app.id, app.pid != own, app.pid != spared else { return false }
            return bundleIDs.contains(id) || id == Bundle.main.bundleIdentifier
        }.map(\.pid)
    }

    /// Asks every other running copy of Knurl to quit. The one opened last is the one that stays.
    private func takeOver() {
        var spared: pid_t?
        #if DEBUG
        // `--spare <pid>` leaves that one running, for trying this out beside a copy that must not be touched.
        if let flag = CommandLine.arguments.firstIndex(of: "--spare"), CommandLine.arguments.indices.contains(flag + 1) {
            spared = pid_t(CommandLine.arguments[flag + 1])
        }
        #endif
        let running = NSWorkspace.shared.runningApplications
        let pids = Self.others(among: running.map { ($0.bundleIdentifier, $0.processIdentifier) },
                               besides: ProcessInfo.processInfo.processIdentifier, sparing: spared)
        for app in running where pids.contains(app.processIdentifier) {
            Log.add(.app, "asked another copy of Knurl to quit (pid \(app.processIdentifier))")
            app.terminate()
        }
    }

    /// While set, every gesture is off whatever the settings say. Hand fitting needs the bare trackpad:
    /// a slide along an edge has to be measured, not turned into volume.
    static var gesturesPaused = false {
        didSet {
            guard gesturesPaused != oldValue else { return }
            Log.add(.app, gesturesPaused ? "gestures paused for hand fitting" : "gestures back on")
        #if DEBUG
        // Also where a script can read it: the log lives only in the console window.
        fputs(gesturesPaused ? "gestures paused for hand fitting\n" : "gestures back on\n", stderr)
        #endif
            (NSApp.delegate as? AppDelegate)?.apply(SettingsStore.shared.settings)
        }
    }

    /// What the gesture parts go by: the user's settings, switched off while gestures are paused.
    private static func live(_ settings: KnurlSettings) -> KnurlSettings {
        var live = settings
        if gesturesPaused { live.enabled = false }
        return live
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let store = SettingsStore.shared
        Log.add(.app, "launched; Accessibility access: \(AXIsProcessTrusted())")
        takeOver()
        Unlocker.shared.watch()
        // Before anything goes by the settings, since it may switch unlocking off.
        Unlocker.shared.removeUnreadable()

        MultitouchBridge.shared.onEvents = { GestureRouter.shared.handle($0) }
        MultitouchBridge.shared.onArmed = { GestureRouter.shared.arm($0) }
        apply(store.settings)
        MultitouchBridge.shared.start()

        store.onChange = { [weak self] settings in self?.apply(settings) }
        Permissions.shared.onChange = { _ in ClickTap.shared.sync(with: Self.live(SettingsStore.shared.settings)) }

        NSApp.mainMenu = MainMenu.make()
        statusMenu = StatusMenu()
        Updater.shared.onChange = { [weak self] in self?.statusMenu?.refresh() }
        Updater.shared.watch { SettingsStore.shared.settings.checksForUpdates }

        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification,
                                                          object: nil, queue: .main) { _ in
            MultitouchBridge.shared.restart()
        }

        #if DEBUG
        // `--show settings`, `tour`, `fit`, `taps`, `console` or `meter` opens just that, for looking at one thing.
        if let flag = CommandLine.arguments.firstIndex(of: "--show"), CommandLine.arguments.indices.contains(flag + 1) {
            switch CommandLine.arguments[flag + 1] {
            case "settings": Windows.showSettings()
            case "tour": Windows.showOnboarding()
            case "fit": Windows.showOnboarding(startAt: .fit)
            case "taps": Windows.showOnboarding(startAt: .taps)
            case "console": Windows.showDebugConsole()
            // Stays up until the next real slide ends.
            case "meter": HUD.shared.beginMeter(target: .volume, edge: .right, level: 0.62, muted: false)
            default: break
            }
            // A Dock icon for this run, because screenshot tools only find apps that have one.
            NSApp.setActivationPolicy(.regular)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { Windows.describe() }
            return
        }
        #endif
        if !store.settings.hasOnboarded { Windows.showOnboarding() }
        #if DEBUG
        Windows.showDebugConsole()
        #endif
    }

    func applicationWillTerminate(_ notification: Notification) {
        MultitouchBridge.shared.stop()
        PalmTaps.shared.stop()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Every part that depends on settings hears about a change here, in one place.
    private func apply(_ settings: KnurlSettings) {
        let live = Self.live(settings)
        GestureRouter.shared.apply(live)
        MultitouchBridge.shared.apply(live)
        PalmTaps.shared.apply(live)
        ClickTap.shared.sync(with: live)
        statusMenu?.refresh()
        // Switching the daily check on asks at once, if a day has gone by.
        Updater.shared.checkIfDue()
        // The password is kept only while a tap may unlock the Mac, however that came to be switched off.
        if unlockWasOn != settings.palmUnlock, !settings.palmUnlock {
            LoginPassword.forget()
            Unlocker.shared.startOver()
        }
        unlockWasOn = settings.palmUnlock
        if settings.palmUnlock { Unlocker.shared.switchedOn() }
    }
}
