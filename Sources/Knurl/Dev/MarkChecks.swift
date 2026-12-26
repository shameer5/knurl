#if DEBUG
import AppKit
import KnurlCore
import SwiftUI

extension SelfTest {
    /// The picture of a player on the meter. The icons it is cut from are made up here, all but one: Music's, which is
    /// on every Mac. Its icon is read, and nothing is asked of the app.
    static func markChecks(_ check: (String, Bool, String) -> Void) {
        typealias Paint = (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat)
        /// `image` drawn 64 pixels wide, and what stands at a pixel of that, counted from the top left.
        func pixels(of image: NSImage) -> (Int, Int) -> Paint {
            guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64, bitsPerSample: 8, samplesPerPixel: 4,
                                                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else {
                return { _, _ in (0, 0, 0, 0) }
            }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            image.draw(in: NSRect(x: 0, y: 0, width: 64, height: 64))
            NSGraphicsContext.restoreGraphicsState()
            return { x, y in
                guard let colour = bitmap.colorAt(x: x, y: y) else { return (0, 0, 0, 0) }
                return (colour.redComponent, colour.greenComponent, colour.blueComponent, colour.alphaComponent)
            }
        }
        /// An icon 256 points wide. With a `tile` it is one as macOS 26 draws them, and `sign` is drawn on that.
        func icon(tile: NSColor?, in box: NSRect = NSRect(x: 26, y: 26, width: 204, height: 204), sign: @escaping () -> Void) -> NSImage {
            NSImage(size: NSSize(width: 256, height: 256), flipped: false) { _ in
                if let tile {
                    tile.setFill()
                    NSBezierPath(roundedRect: box, xRadius: box.width * 0.225, yRadius: box.width * 0.225).fill()
                }
                sign()
                return true
            }
        }
        func colour(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> NSColor { NSColor(deviceRed: red, green: green, blue: blue, alpha: 1) }
        // Two pixels in from the left, the right, the top and the bottom, and four more just inside the circle that fits.
        let rim = [(2, 32), (61, 32), (32, 2), (32, 61), (11, 11), (52, 11), (11, 52), (52, 52)]
        // The corners, and four more just outside that circle.
        let outside = [(0, 0), (63, 0), (0, 63), (63, 63), (8, 8), (55, 8), (8, 55), (55, 55)]
        func isClear(_ look: (Int, Int) -> Paint) -> Bool { outside.allSatisfy { look($0.0, $0.1).alpha < 0.05 } }

        // Spotify's kind: a green disc alone on a black tile.
        let disc = pixels(of: Apps.roundMark(of: icon(tile: .black) {
            colour(0.12, 0.84, 0.38).setFill()
            NSBezierPath(ovalIn: NSRect(x: 52, y: 52, width: 152, height: 152)).fill()
        }))
        func isGreen(_ paint: Paint) -> Bool { paint.green > 0.6 && paint.red < 0.4 }
        let leftOfTile = (0..<64).flatMap { y in (0..<64).map { disc($0, y) } }.filter { $0.alpha > 0.5 && !isGreen($0) }.count
        check("the mark of an icon that is a disc alone on a plain tile is that disc, and none of the tile",
              rim.allSatisfy { disc($0.0, $0.1).alpha > 0.9 && isGreen(disc($0.0, $0.1)) } && isClear(disc) && leftOfTile == 0,
              "\(leftOfTile) pixels of the tile left")

        // The same kind lower and further left in its picture than the middle. A picture's rows are counted from the top
        // and drawing from the bottom, and a cut that mixed the two up would sit too high and take tile along.
        let low = pixels(of: Apps.roundMark(of: icon(tile: .black, in: NSRect(x: 10, y: 6, width: 180, height: 180)) {
            colour(0.12, 0.84, 0.38).setFill()
            NSBezierPath(ovalIn: NSRect(x: 33, y: 29, width: 134, height: 134)).fill()
        }))
        let lowLeftOfTile = (0..<64).flatMap { y in (0..<64).map { low($0, y) } }.filter { $0.alpha > 0.5 && !isGreen($0) }.count
        check("a mark is cut where its icon stands in the picture, also off the middle",
              rim.allSatisfy { low($0.0, $0.1).alpha > 0.9 && isGreen(low($0.0, $0.1)) } && isClear(low) && lowLeftOfTile == 0,
              "\(lowLeftOfTile) pixels of the tile left")

        // Music's kind: a sign that is no disc. Cut at any circle of its own it would lose a part.
        let note = pixels(of: Apps.roundMark(of: icon(tile: colour(0.98, 0.2, 0.3)) {
            NSColor.white.setFill()
            NSRect(x: 118, y: 80, width: 22, height: 100).fill()
        }))
        check("an icon whose sign is no disc keeps its tile, cut round",
              rim.allSatisfy { note($0.0, $0.1).alpha > 0.9 && note($0.0, $0.1).red > 0.8 && note($0.0, $0.1).green < 0.5 } && isClear(note)
                  && note(32, 32).green > 0.9, "")

        // What an icon could be before macOS 26.
        let cone = icon(tile: nil) {
            colour(1, 0.55, 0).setFill()
            let shape = NSBezierPath()
            shape.move(to: NSPoint(x: 128, y: 236))
            shape.line(to: NSPoint(x: 40, y: 20))
            shape.line(to: NSPoint(x: 216, y: 20))
            shape.fill()
        }
        check("an icon that stands on no tile is shown as it is", Apps.roundMark(of: cone) === cone, "")

        let music = Apps.mark(of: "com.apple.Music")
        let fromMusic = music.map(pixels)
        check("Music's icon gives a round mark, the same one each time, and an app that is not on this Mac gives none",
              fromMusic.map { look in rim.allSatisfy { look($0.0, $0.1).alpha > 0.9 } && isClear(look) } == true
                  && music === Apps.mark(of: "com.apple.Music") && Apps.mark(of: "com.shameer.knurl.no-such-app") == nil,
              music == nil ? "no mark for Music" : "")

        check("the mark of an app carries the app's name, for VoiceOver", music != nil && music?.accessibilityDescription == Apps.name(of: "com.apple.Music"),
              "it says \(music?.accessibilityDescription ?? "nothing")")

        // Spotify's own, where it is on this Mac: the icon whose disc all of this is for. Only the icon is read.
        let spotify = Apps.icon(of: "com.spotify.client").map { pixels(of: Apps.roundMark(of: $0)) }
        let spotifyRim = spotify.map { look in rim.map { look($0.0, $0.1) } } ?? []
        check("Spotify's icon, where it is on this Mac, gives its green disc and none of its black tile",
              spotify.map { look in spotifyRim.allSatisfy { $0.alpha > 0.9 && $0.green > 0.5 && $0.green > $0.red + 0.2 } && isClear(look) } ?? true,
              spotify == nil ? "Spotify is not on this Mac"
                  : spotifyRim.map { String(format: "%.2f %.2f %.2f", $0.red, $0.green, $0.blue) }.joined(separator: " | "))

        // VoiceOver cannot see a mark. The meter says the name that the mark carries, and none where it shows no mark.
        let named = NSImage(size: NSSize(width: 40, height: 40))
        named.accessibilityDescription = "Made-up Player"
        func said(mark: NSImage?) -> String {
            MeterView(target: .playback, vertical: false, level: 0.2, track: .init(place: 45, length: 225), mark: mark).spokenLabel
        }
        let title = EdgeTarget.playback.title, plain = said(mark: nil), withName = said(mark: named)
        check("the meter tells VoiceOver which player its mark is of, and names none where it shows no mark",
              withName.hasPrefix("\(title) in Made-up Player, ") && plain.hasPrefix("\(title) ") && !plain.contains("Made-up Player")
                  && withName.hasSuffix(String(plain.dropFirst(title.count + 1))),
              "with a mark: \(withName) | with none: \(plain)")

        // The pictures that hold another app's mark are a developer's to look at and nobody's to publish.
        let unasked = Snapshot.chosen(from: HUD.snapshots, []).map(\.name), asked = Snapshot.chosen(from: HUD.snapshots, ["hud-mark"]).map(\.name)
        check("a run of every picture leaves out those with a player's mark, and a run that names them draws them",
              !unasked.contains { $0.hasPrefix("hud-mark") } && unasked.contains("hud-scrub-song")
                  && !asked.isEmpty && asked.allSatisfy { $0.hasPrefix("hud-mark") },
              "\(unasked.filter { $0.hasPrefix("hud-mark") }.count) drawn unasked, \(asked.count) when named")

        // On the meter, at the start of a track, where nothing of it is filled yet and nothing else is white but the symbol.
        // The mark is of a colour that nothing else there has. A picture keeps colours its own way, so the count is of
        // whatever is far more red and blue than green.
        let magenta = NSImage(size: NSSize(width: 40, height: 40), flipped: false) { rect in
            colour(1, 0, 1).setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
        let model = HUDModel()
        model.content = .meter(target: .playback, edge: .bottom)
        model.contentAtLockScreen = model.content
        (model.visible, model.level, model.track, model.mark) = (true, 0, .init(place: 0, length: 225), magenta)
        // The meter of the bottom edge in a picture of 480 by 300 points: 188 by 44, in the middle, 16 from the bottom.
        let size = CGSize(width: 480, height: 300), meter = CGRect(x: 146, y: 240, width: MeterView.long, height: MeterView.short)
        /// Where the mark is drawn, in points from the top left, and how many pixels at the meter's round end are white.
        func drawn(atLockScreen: Bool) -> (mark: CGRect, white: Int)? {
            let view = HUDRootView(model: model, isAtLockScreen: atLockScreen).background(Color.black)
            guard let bitmap = Snapshot.rendering({ Snapshot.bitmap(of: view, size: size, dark: true) }) else { return nil }
            let scale = CGFloat(bitmap.pixelsWide) / size.width
            var (mark, white) = (CGRect.null, 0)
            for y in Int(meter.minY * scale)..<Int(meter.maxY * scale) {
                for x in Int(meter.minX * scale)..<Int((meter.minX + meter.height) * scale) {
                    guard let colour = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                    let (red, green, blue) = (colour.redComponent, colour.greenComponent, colour.blueComponent)
                    if red > 0.8, green < 0.5, blue > 0.8 {
                        mark = mark.union(CGRect(x: CGFloat(x) / scale, y: CGFloat(y) / scale, width: 1 / scale, height: 1 / scale))
                    }
                    if red > 0.8, green > 0.8, blue > 0.8 { white += 1 }
                }
            }
            return (mark, white)
        }
        let moved = drawn(atLockScreen: false), middle = CGPoint(x: meter.minX + meter.height / 2, y: meter.midY)
        let inPlace = moved.map { abs($0.mark.midX - middle.x) <= 0.75 && abs($0.mark.midY - middle.y) <= 0.75
            && abs($0.mark.width - MeterView.markSize) <= 1 && abs($0.mark.height - MeterView.markSize) <= 1 && $0.white == 0 } == true
        check("the meter draws the mark of the player that is moved, in the middle of its round end, and no symbol", inPlace,
              moved.map { "the mark at \($0.mark), \($0.white) white pixels" } ?? "no picture")
        let locked = drawn(atLockScreen: true)
        check("in front of the lock screen the edge's symbol stands there, and no mark", locked.map { $0.mark.isNull && $0.white > 100 } == true,
              locked.map { "the mark at \($0.mark), \($0.white) white pixels" } ?? "no picture")

        // As the lock screen overlay's checks do it: the overlay is placed as ever, and taken for over before any of it is drawn.
        let name = "a meter for a level shows no mark left over from a player"
        var slide = ScrubSlide(edgeMM: 100, mode: .relative, sensitivity: 1, at: 0)
        if let reading = PlayerReading(position: 40, length: 200, isPlaying: false) { slide.answered(reading, by: Player.all[0], at: 0) }
        guard let playhead = slide.playhead else { return check(name, false, "no playhead to show") }
        let hud = HUD(isLocked: { false })
        hud.beginMeter(target: .playback, edge: .bottom, playhead: playhead, mark: magenta)
        hud.model.visible = false
        let handedOn = hud.model.mark === magenta
        hud.beginMeter(target: .volume, edge: .right, level: 0.5, muted: false)
        hud.model.visible = false
        check(name, handedOn && hud.model.mark == nil, "handed to the meter \(handedOn), still there \(hud.model.mark != nil)")
        hud.window?.orderOut(nil)
    }
}
#endif
