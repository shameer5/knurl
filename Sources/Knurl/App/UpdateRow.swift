import AppKit
import KnurlCore

/// How the update row of the menu-bar menu reads. The tour's drawing of the menu shows the same row.
struct UpdateRow: Equatable {
    enum Glyph: Equatable {
        case none, tick, arrow

        var symbol: String? {
            switch self {
            case .none: nil
            case .tick: "checkmark.circle"
            case .arrow: "arrow.down.circle.fill"
            }
        }
    }

    let title: String
    let glyph: Glyph
    /// A version: the newer one when there is one, else the one that is running.
    let badge: String
    let isEnabled: Bool

    init(_ standing: UpdateCheck.Standing, isAsking: Bool, running: String) {
        switch standing {
        // A release that is out stays on offer while Knurl asks again.
        case let .available(version): (title, glyph, badge, isEnabled) = ("Update Available", .arrow, version.description, true)
        case _ where isAsking: (title, glyph, badge, isEnabled) = ("Checking for Updates…", .none, running, false)
        case .upToDate: (title, glyph, badge, isEnabled) = ("Up to Date", .tick, running, true)
        case .unknown: (title, glyph, badge, isEnabled) = ("Check for Updates", .none, running, true)
        }
    }

    /// A newer version is waiting, so the menu bar icon carries a dot.
    var marksIcon: Bool { glyph == .arrow }

    /// Puts the row on a menu item. The glyph goes where a tick would, as the item's state image: an image of
    /// its own would push the titles of its group aside.
    func show(on item: NSMenuItem, highlighted: Bool = false) {
        item.title = title
        item.isEnabled = isEnabled
        item.badge = NSMenuItemBadge(string: badge)
        item.onStateImage = glyph.menuImage(highlighted: highlighted)
        item.state = glyph == .none ? .off : .on
    }
}

private extension UpdateRow.Glyph {
    /// macOS draws a symbol in the tick column in the text's colour, whatever colours the symbol was given.
    /// So the orange arrow is a plain picture, and under the highlight, which is orange too, it gives way to the
    /// symbol in the text's colour.
    func menuImage(highlighted: Bool) -> NSImage? {
        switch self {
        case .none: nil
        case .tick: picture(tint: nil, strength: 0.6)
        case .arrow: picture(tint: highlighted ? nil : .controlAccentColor)
        }
    }

    /// The symbol in one colour, or as a template when `tint` is nil. `strength` fades a template towards the
    /// secondary text colour.
    private func picture(tint: NSColor?, strength: CGFloat = 1) -> NSImage? {
        let size = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        guard let symbol, let drawn = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(size) else {
            return nil
        }
        let image = NSImage(size: drawn.size, flipped: false) { rect in
            drawn.draw(in: rect, from: .zero, operation: .sourceOver, fraction: strength)
            if let tint {
                tint.set()
                rect.fill(using: .sourceIn)
            }
            return true
        }
        image.isTemplate = tint == nil
        return image
    }
}
