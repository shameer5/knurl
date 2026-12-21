import AppKit
import SwiftUI

/// The app's windows. It has no Dock icon, so each one is opened from the menu bar. Main thread only.
enum Windows {
    private static var settings: NSWindow?
    private static var onboarding: NSWindow?

    static func showSettings() {
        if settings == nil {
            settings = make(title: "Knurl Settings", size: SettingsRootView.windowSize, toolbar: true) {
                SettingsRootView(store: .shared, feed: .shared, permissions: .shared)
            }
        }
        present(settings)
    }

    /// A fresh tour each time, from the first page unless told otherwise.
    static func showOnboarding(startAt page: OnboardingPage = .welcome) {
        onboarding?.close()
        onboarding = make(title: "Welcome to Knurl", size: OnboardingRootView.windowSize) {
            OnboardingRootView(store: .shared, feed: .shared, permissions: .shared, startAt: page) { onboarding?.close() }
        }
        present(onboarding)
    }

    /// A closed window is thrown away, so nothing in it keeps running and the next open starts fresh.
    /// Closing the tour ends it, whether by its last button or the red one.
    private final class Closer: NSObject, NSWindowDelegate {
        func windowWillClose(_ notification: Notification) {
            guard let window = notification.object as? NSWindow else { return }
            if window === onboarding {
                // SwiftUI does not say when a window closes, so the pages that hold gestures or taps back while
                // they are tried cannot let go of them themselves.
                AppDelegate.gesturesPaused = false
                PalmTaps.shared.isRehearsing = false
                SettingsStore.shared.settings.hasOnboarded = true
            }
            // Let go on the next turn: the window is still in the middle of closing.
            DispatchQueue.main.async {
                if window === settings { settings = nil }
                if window === onboarding { onboarding = nil }
            }
        }
    }

    private static let closer = Closer()

    #if DEBUG
    private static var debugConsole: NSWindow?

    static func showDebugConsole() {
        if debugConsole == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1040, height: 720),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
            window.title = "Knurl Debug Console"
            window.isReleasedWhenClosed = false
            window.contentMinSize = NSSize(width: 860, height: 560)
            window.contentView = NSHostingView(rootView: DebugConsoleView(store: .shared, feed: .shared,
                                                                          permissions: .shared, log: Log.store))
            window.center()
            window.setFrameAutosaveName("KnurlDebugConsole")
            debugConsole = window
        }
        present(debugConsole)
    }

    /// One line per open window on standard error: what a terminal cannot see for itself.
    static func describe() {
        for window in NSApp.windows where window.isVisible {
            let items = window.toolbar?.items.map(\.itemIdentifier.rawValue).joined(separator: ", ") ?? "no toolbar"
            let layout = window.contentLayoutRect.size
            let line = "window \"\(window.title)\" \(Int(window.frame.width))x\(Int(window.frame.height))"
                + " usable \(Int(layout.width))x\(Int(layout.height)) level \(window.level.rawValue) toolbar: \(items)\n"
            FileHandle.standardError.write(Data(line.utf8))
        }
    }
    #endif

    /// A fixed-size window. With `toolbar`, the view's SwiftUI toolbar becomes the window's own, which is where
    /// the system draws its glass. Without it the content runs under a bare title bar and owns the whole surface.
    private static func make<Content: View>(title: String, size: CGSize, toolbar: Bool = false,
                                            @ViewBuilder content: () -> Content) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = title
        window.isReleasedWhenClosed = false
        window.delegate = closer
        let host = NSHostingController(rootView: content().frame(width: size.width, height: size.height))
        if toolbar {
            host.sceneBridgingOptions = [.toolbars]
            window.toolbarStyle = .unified
        } else {
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
        }
        window.contentViewController = host
        window.setContentSize(size)
        window.center()
        return window
    }

    private static func present(_ window: NSWindow?) {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
