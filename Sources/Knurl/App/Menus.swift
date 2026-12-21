import AppKit

/// The menu bar item: the app's only permanent presence.
final class StatusMenu: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let enabledItem = NSMenuItem(title: "Enabled", action: #selector(toggleEnabled), keyEquivalent: "")

    override init() {
        super.init()
        item.button?.image = Self.icon
        item.button?.toolTip = "Knurl"

        let menu = NSMenu()
        enabledItem.target = self
        menu.addItem(enabledItem)
        menu.addItem(.separator())
        menu.addItem(entry("Settings…", #selector(openSettings), key: ","))
        menu.addItem(entry("Welcome Tour", #selector(openOnboarding)))
        #if DEBUG
        menu.addItem(.separator())
        menu.addItem(entry("Debug Console", #selector(openDebugConsole), key: "d"))
        #endif
        menu.addItem(.separator())
        menu.addItem(entry("Quit Knurl", #selector(quit), key: "q"))
        item.menu = menu
        refresh()
    }

    func refresh() {
        let enabled = SettingsStore.shared.settings.enabled
        enabledItem.state = enabled ? .on : .off
        item.button?.appearsDisabled = !enabled
    }

    private func entry(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func toggleEnabled() { SettingsStore.shared.settings.enabled.toggle() }
    @objc private func openSettings() { Windows.showSettings() }
    @objc private func openOnboarding() { Windows.showOnboarding() }
    @objc private func quit() { NSApp.terminate(nil) }
    #if DEBUG
    @objc private func openDebugConsole() { Windows.showDebugConsole() }
    #endif

    /// A trackpad outline with its right edge filled in. Template image, so it follows the menu bar's colour.
    private static let icon: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.set()
            let pad = NSBezierPath(roundedRect: NSRect(x: 1.5, y: 3.5, width: 15, height: 11), xRadius: 3, yRadius: 3)
            pad.lineWidth = 1.4
            pad.stroke()
            NSBezierPath(roundedRect: NSRect(x: 12, y: 5.7, width: 2.3, height: 6.6), xRadius: 1.15, yRadius: 1.15).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Knurl"
        return image
    }()
}

/// An app with no Dock icon still needs a main menu, or ⌘W, ⌘Q, ⌘C and friends do nothing in its windows.
enum MainMenu {
    static func make() -> NSMenu {
        let main = NSMenu()

        let app = NSMenu()
        app.addItem(withTitle: "Quit Knurl", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        add(app, to: main)

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        add(edit, to: main)

        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        add(window, to: main)

        return main
    }

    private static func add(_ submenu: NSMenu, to main: NSMenu) {
        let item = NSMenuItem()
        item.submenu = submenu
        main.addItem(item)
    }
}
