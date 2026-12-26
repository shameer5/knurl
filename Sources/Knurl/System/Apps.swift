import AppKit
import KnurlCore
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

    /// The picture the meter shows for a player while an edge scrubs: the round sign in its icon, or the icon's tile cut
    /// round. It is cut from the icon of the app on this Mac when it is first asked for, so Knurl carries no app's
    /// picture. nil if the app is not on this Mac. Main thread only.
    static func mark(of id: String) -> NSImage? {
        if let known = marks[id] { return known }
        let mark = icon(of: id).map(roundMark)
        // VoiceOver cannot see the mark, so the mark says whose it is.
        mark?.accessibilityDescription = name(of: id)
        marks[id] = mark
        return mark
    }

    // ponytail: kept for as long as Knurl runs, so a player whose icon changes with an update keeps its old mark until
    // Knurl is opened again. Compare the app's date if that ever shows.
    private static var marks: [String: NSImage] = [:]

    /// `icon` seen through the circle that `RoundMark` finds in it. One that stands on no tile is handed back as it is.
    static func roundMark(of icon: NSImage) -> NSImage {
        // Looked at 256 pixels wide. On a MacBook Air (13-inch, M4) that and the cut took between one and a half and three
        // thousandths of a second an icon, and 55 for the first icon a program drew, whichever it was.
        let side = 256
        guard let seen = pixels(side, drawing: { icon.draw(in: $0) }), let data = seen.bitmapData,
              let found = RoundMark(in: Array(UnsafeBufferPointer(start: data, count: side * side * 4)), width: side, height: side),
              let cut = pixels(markPixels, drawing: { whole in
                  NSBezierPath(ovalIn: whole).addClip()
                  let scale = whole.width / (2 * found.radius)
                  // The rows of a picture begin at its top, and drawing counts from the bottom.
                  icon.draw(in: NSRect(x: whole.midX - found.x * scale, y: whole.midY - (Double(side) - found.y) * scale,
                                       width: Double(side) * scale, height: Double(side) * scale))
              }) else { return icon }
        let mark = NSImage(size: cut.size)
        mark.addRepresentation(cut)
        return mark
    }

    /// Twice what the meter needs on a display of two pixels to the point.
    private static let markPixels = 80

    /// A picture `side` pixels wide and high, four bytes to a pixel with the alpha last, and `draw` done in it.
    private static func pixels(_ side: Int, drawing draw: (NSRect) -> Void) -> NSBitmapImageRep? {
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                                            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: side * 4, bitsPerPixel: 32),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        context.imageInterpolation = .high
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        draw(NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()
        return bitmap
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
