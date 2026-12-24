// Draws the picture behind the disk image's window.
//
// Run:    swift Scripts/make-dmg-background.swift
//
// Needs only the Command Line Tools (AppKit and Core Text).
// Writes: Resources/dmg-background.png       640 by 440, one pixel a point
//         Resources/dmg-background@2x.png    the same at two pixels a point
//
// The window shows 640 by 400 of it. The 40 points below are more of the same surface: Finder puts the
// picture's top left in the window's and shows as much as fits, so a title bar that is not the height
// Scripts/dmg-window.swift counts on shows surface, where a picture cut to size would show a white strip.
//
// Scripts/make-dmg.sh packs the two into one file for Finder. Scripts/dmg-window.swift puts the icons over
// them: Knurl.app with its middle at (170, 244) and the link to Applications at (516, 130), counted from the
// top left. The corner behind Applications is lit, and a streak runs to it from Knurl. Move an icon there and
// the picture here has to follow.

import AppKit

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
let size = CGSize(width: 640, height: 400)        // what the window shows
let below: CGFloat = 40                             // drawn under it, in the surface's last colour

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

/// The orange of Knurl's website, which this window is drawn to sit beside.
let orange: UInt32 = 0xF7821B
let ink: UInt32 = 0x1F1C19

func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: sRGB, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
}

func systemFont(_ design: NSFontDescriptor.SystemDesign, size: CGFloat, weight: NSFont.Weight) -> CTFont {
    let plain = NSFont.systemFont(ofSize: size, weight: weight)
    return NSFont(descriptor: plain.fontDescriptor.withDesign(design) ?? plain.fontDescriptor, size: size) ?? plain
}

func picture(scale: CGFloat) -> CGImage {
    let context = CGContext(data: nil, width: Int(size.width * scale), height: Int((size.height + below) * scale),
                            bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    // Points from the top left, the way Finder counts the places of icons.
    context.translateBy(x: 0, y: (size.height + below) * scale)
    context.scaleBy(x: scale, y: -scale)
    let everywhere: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]

    // The trackpad's surface in daylight.
    context.drawLinearGradient(gradient([(0, rgb(0xEBE9E6)), (1, rgb(0xDFDDDA))]),
                               start: .zero, end: CGPoint(x: 0, y: size.height), options: everywhere)

    // The lit corner, top right.
    context.drawRadialGradient(gradient([(0, rgb(orange)), (0.3, rgb(orange, 0.45)), (0.7, rgb(orange, 0))]),
                               startCenter: CGPoint(x: size.width, y: 0), startRadius: 0,
                               endCenter: CGPoint(x: size.width, y: 0), endRadius: 310, options: [])

    // The light a window catches along its top.
    context.setFillColor(rgb(0xFFFFFF, 0.7))
    context.fill(CGRect(x: 0, y: 0, width: size.width, height: 1))

    // The streak from Knurl to the corner: its light first, then the line, faint at the tail.
    let streak = CGMutablePath()
    streak.move(to: CGPoint(x: 236, y: 228))
    streak.addQuadCurve(to: CGPoint(x: 446, y: 162), control: CGPoint(x: 352, y: 214))

    // A blurred copy is drawn as the shadow of a line that is itself off the picture. A shadow's offset and
    // blur are counted in pixels, whatever the scale, and its blur is twice the spread of the light wanted.
    let away: CGFloat = 4 * size.width
    context.saveGState()
    context.setShadow(offset: CGSize(width: away * scale, height: 0), blur: 12 * scale, color: rgb(orange, 0.35))
    context.translateBy(x: -away, y: 0)
    context.addPath(streak)
    context.setLineWidth(7)
    context.setLineCap(.round)
    context.setStrokeColor(rgb(0x000000))
    context.strokePath()
    context.restoreGState()

    context.saveGState()
    context.addPath(streak.copy(strokingWithWidth: 4.5, lineCap: .round, lineJoin: .round, miterLimit: 10))
    context.clip()
    context.drawLinearGradient(gradient([(0, rgb(orange, 0)), (0.7, rgb(orange, 0.9)), (1, rgb(0xFFD1A6))]),
                               start: CGPoint(x: 232, y: 0), end: CGPoint(x: 444, y: 0), options: everywhere)
    context.restoreGState()

    // The two lines. A baseline is given, and the letters are turned back upright in a picture counted downward.
    func write(_ words: String, _ font: CTFont, tracking: CGFloat, color: CGColor, baseline: CGPoint) {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: words, attributes: [
            .font: font, .kern: tracking,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ]))
        context.saveGState()
        context.setFillColor(color)
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        context.textPosition = baseline
        CTLineDraw(line, context)
        context.restoreGState()
    }
    write("Corners are buttons", systemFont(.serif, size: 27, weight: .regular), tracking: -0.4,
          color: rgb(ink), baseline: CGPoint(x: 40, y: 72))
    write("This one installs", systemFont(.default, size: 13, weight: .regular), tracking: 0,
          color: rgb(ink, 0.62), baseline: CGPoint(x: 40, y: 96))

    return context.makeImage()!
}

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let resources = root.appendingPathComponent("Resources")
for (name, scale) in [("dmg-background.png", CGFloat(1)), ("dmg-background@2x.png", 2)] {
    let file = resources.appendingPathComponent(name)
    // Written by ImageIO with no properties of its own, so the file says sRGB and nothing about this Mac.
    guard let destination = CGImageDestinationCreateWithURL(file as CFURL, "public.png" as CFString, 1, nil) else {
        FileHandle.standardError.write(Data("make-dmg-background: cannot write \(file.path)\n".utf8))
        exit(1)
    }
    CGImageDestinationAddImage(destination, picture(scale: scale), nil)
    guard CGImageDestinationFinalize(destination) else {
        FileHandle.standardError.write(Data("make-dmg-background: cannot write \(file.path)\n".utf8))
        exit(1)
    }
    print("wrote Resources/\(name)")
}
