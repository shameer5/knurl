import AppKit

/// The menu bar item: the app's only permanent presence.
final class StatusMenu: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let enabledItem = NSMenuItem(title: "Enabled", action: #selector(toggleEnabled), keyEquivalent: "")
    /// Always there: it says where Knurl stands, checks when asked, and fetches a newer version when there is one.
    private let updateItem = NSMenuItem(title: "", action: #selector(update), keyEquivalent: "")
    private var updateRow: UpdateRow?

    override init() {
        super.init()
        item.button?.toolTip = "Knurl"

        let menu = NSMenu()
        // The update row is switched off while Knurl is asking, which a menu that enables its own items would undo.
        menu.autoenablesItems = false
        menu.delegate = self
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
        updateItem.target = self
        menu.addItem(updateItem)
        menu.addItem(.separator())
        menu.addItem(entry("Quit Knurl", #selector(quit), key: "q"))
        item.menu = menu
        refresh()
    }

    func refresh() {
        let enabled = SettingsStore.shared.settings.enabled
        enabledItem.state = enabled ? .on : .off
        item.button?.appearsDisabled = !enabled

        let updater = Updater.shared
        let row = UpdateRow(updater.standing, isAsking: updater.isAsking, running: updater.running)
        guard row != updateRow else { return }
        if row.marksIcon != updateRow?.marksIcon { item.button?.image = Self.icon(dot: row.marksIcon) }
        updateRow = row
        row.show(on: updateItem)
    }

    /// The orange arrow would vanish into the highlight, which is orange too.
    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        updateRow?.show(on: updateItem, highlighted: item === updateItem)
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

    @objc private func update() {
        let updater = Updater.shared
        if case .available = updater.standing { return updater.openDownloadPage() }
        // The menu has closed by now, so the answer shows where the eye still is: under the menu bar icon.
        updater.check { answered in
            switch (answered, updater.standing) {
            case let (true, .available(version)):
                HUD.shared.toast(corner: .topRight, symbol: "arrow.down.circle.fill", label: "Knurl \(version) is out")
            case (true, .upToDate):
                HUD.shared.toast(corner: .topRight, symbol: "checkmark.circle", label: "Up to Date")
            default:
                HUD.shared.toast(corner: .topRight, symbol: "exclamationmark.circle", label: "Could not check for updates")
            }
        }
    }
    #if DEBUG
    @objc private func openDebugConsole() { Windows.showDebugConsole() }
    #endif

    /// A trackpad outline with its right edge filled in. Template image, so it follows the menu bar's colour.
    /// With `dot`, a dot sits on the outline's top right corner: a newer version is waiting.
    static func icon(dot: Bool) -> NSImage {
        // The dot reaches past the outline, so its picture is larger by this much on every side.
        // The outline stays in the middle, where it was.
        let margin = dot ? Self.dotMargin : .zero
        let image = NSImage(size: NSSize(width: 18 + 2 * margin.width, height: 18 + 2 * margin.height), flipped: false) { _ in
            NSColor.black.set()
            let pad = NSBezierPath(roundedRect: NSRect(x: 1.5 + margin.width, y: 3.5 + margin.height, width: 15, height: 11),
                                   xRadius: 3, yRadius: 3)
            pad.lineWidth = 1.4
            pad.stroke()
            NSBezierPath(roundedRect: NSRect(x: 12 + margin.width, y: 5.7 + margin.height, width: 2.3, height: 6.6),
                         xRadius: 1.15, yRadius: 1.15).fill()
            if dot, let context = NSGraphicsContext.current?.cgContext {
                // A clear ring keeps the dot apart from the outline it sits on.
                context.setBlendMode(.clear)
                context.fillEllipse(in: Self.dotFrame.insetBy(dx: -1.3, dy: -1.3))
                context.setBlendMode(.normal)
                context.fillEllipse(in: Self.dotFrame)
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = dot ? "Knurl, update available" : "Knurl"
        return image
    }

    static let dotMargin = NSSize(width: 2, height: 1)
    /// In the dotted picture's own points, measured from its bottom left.
    static let dotFrame = NSRect(x: 16, y: 13.4, width: 6, height: 6)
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
