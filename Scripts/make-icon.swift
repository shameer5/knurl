// Draws the Knurl app icon and builds Resources/AppIcon.icns.
//
// Run:    swift Scripts/make-icon.swift
//
// Needs only the Command Line Tools (AppKit, SwiftUI for the continuous-corner path, and `iconutil`).
// Writes: Resources/AppIcon.icns
//         Resources/AppIcon-1024.png
//         .build/AppIcon.iconset/   the ten PNGs iconutil packs, kept for review
//
// The art is drawn once per point size, not scaled down from 1024: geometry is snapped to whole points,
// and small sizes drop the ridges, ticks and hairlines and widen the orange strip so it survives at 16 px.

import AppKit
import SwiftUI

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func white(_ alpha: CGFloat) -> CGColor { rgb(0xFFFFFF, alpha) }
func black(_ alpha: CGFloat) -> CGColor { rgb(0x000000, alpha) }

/// The app's one accent, Theme.Palette.accent (dark).
let accent: UInt32 = 0xFF6A1F

/// A rounded rectangle with continuous (squircle) corners, the shape macOS icons use.
func squircle(_ rect: CGRect, radius: CGFloat) -> CGPath {
    RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect).cgPath
}

extension CGContext {
    func clipped(to path: CGPath, _ draw: () -> Void) {
        saveGState()
        addPath(path)
        clip()
        draw()
        restoreGState()
    }

    /// A gradient across `rect`, top to bottom or left to right, through the current clip.
    func fill(_ rect: CGRect, horizontal: Bool = false, _ stops: [(CGFloat, CGColor)]) {
        let gradient = CGGradient(colorsSpace: sRGB, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
        let end = horizontal ? CGPoint(x: rect.maxX, y: rect.minY) : CGPoint(x: rect.minX, y: rect.maxY)
        drawLinearGradient(gradient, start: rect.origin, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    /// Fills `path` with a soft shadow or glow behind it. Shadow sizes are in points; y grows downward.
    func fill(_ path: CGPath, _ color: CGColor, shadow: CGColor, blur: CGFloat, dy: CGFloat = 0, scale: CGFloat) {
        saveGState()
        // Core Graphics measures shadows in pixels and ignores the flip, hence the scale and the minus sign.
        setShadow(offset: CGSize(width: 0, height: -dy * scale), blur: blur * scale, color: shadow)
        addPath(path)
        setFillColor(color)
        fillPath()
        restoreGState()
    }

    /// A rim of light (or shade) just inside the edge of `path`, coloured by a top-to-bottom gradient.
    func rim(_ path: CGPath, in rect: CGRect, width: CGFloat, _ stops: [(CGFloat, CGColor)]) {
        clipped(to: path) {
            addPath(path)
            setLineWidth(width * 2)
            replacePathWithStrokedPath()
            clip()
            fill(rect, stops)
        }
    }
}

/// One icon at `points` × `points`, rendered at `scale` pixels per point.
func drawIcon(points pt: CGFloat, scale: CGFloat) -> CGImage {
    let pixels = Int(pt * scale)
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                        space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // Work in points with the origin at the top left.
    ctx.translateBy(x: 0, y: CGFloat(pixels))
    ctx.scaleBy(x: scale, y: -scale)

    let small = pt <= 32  // 16 and 32 pt: shapes only
    let full = pt >= 256  // 256 and 512 pt: every detail

    // The standard grid: an 824 body in a 1024 canvas, rounded outward to whole points (14, 26, 104, 206, 412).
    let side = 2 * (pt * 824 / 1024 / 2).rounded(.up)
    let body = CGRect(x: (pt - side) / 2, y: (pt - side) / 2, width: side, height: side)
    let bodyPath = squircle(body, radius: side * 0.225)

    let pad = body.insetBy(dx: (side * 0.125).rounded(), dy: (side * 0.2325).rounded())
    let padPath = squircle(pad, radius: pad.height * 0.18)
    let stripWidth = (pad.width * (small ? 0.26 : 0.15)).rounded()
    let strip = CGRect(x: pad.maxX - stripWidth, y: pad.minY, width: stripWidth, height: pad.height)
    let litHeight = (pad.height * 0.62).rounded()
    let lit = CGRect(x: strip.minX, y: strip.maxY - litHeight, width: stripWidth, height: litHeight)
    let stripPath = padPath.intersection(CGPath(rect: strip, transform: nil))
    let litPath = padPath.intersection(CGPath(rect: lit, transform: nil))

    // Body: graphite, lit from above, with a soft shadow that stays inside the canvas margin.
    ctx.fill(bodyPath, rgb(0x1C1C1F), shadow: black(0.4), blur: max(0.75, pt * 0.024), dy: max(0.5, pt * 0.012), scale: scale)
    ctx.clipped(to: bodyPath) {
        ctx.fill(body, [(0, rgb(0x3B3B40)), (1, rgb(0x18181A))])
    }
    ctx.rim(bodyPath, in: body, width: 1, [(0, white(small ? 0.22 : 0.34)), (0.3, white(0.06)), (0.7, black(0)), (1, black(0.35))])

    // Trackpad: a raised plate.
    ctx.fill(padPath, rgb(0x3A3A40), shadow: black(small ? 0.35 : 0.55), blur: max(0.5, pt * 0.03), dy: max(0.5, pt * 0.01), scale: scale)
    ctx.clipped(to: padPath) {
        ctx.fill(pad, small ? [(0, rgb(0x73737C)), (1, rgb(0x595961))] : [(0, rgb(0x5B5B63)), (1, rgb(0x3E3E44))])
        if !small {
            // A soft sheen from the upper left, as on glass.
            let sheen = CGGradient(colorsSpace: sRGB, colors: [white(0.10), white(0)] as CFArray, locations: [0, 1])!
            ctx.drawRadialGradient(sheen, startCenter: CGPoint(x: pad.minX + pad.width * 0.2, y: pad.minY), startRadius: 0,
                                   endCenter: CGPoint(x: pad.minX + pad.width * 0.2, y: pad.minY), endRadius: pad.width * 0.75, options: [])
        }
    }

    // Right edge: the level strip. Unlit above the level, glowing below it.
    ctx.clipped(to: stripPath) {
        ctx.setFillColor(rgb(small ? 0x3A1B0A : 0x24150C))
        ctx.fill(strip)
    }
    if pt >= 32 {
        ctx.fill(litPath, rgb(accent), shadow: rgb(accent, 0.55), blur: side * 0.10, scale: scale)
        ctx.fill(litPath, rgb(accent), shadow: rgb(accent, 0.85), blur: side * 0.035, scale: scale)
    }
    ctx.clipped(to: litPath) {
        ctx.fill(lit, [(0, rgb(0xFF9148)), (1, rgb(0xF25A10))])
        if !small {
            // Shaded like a roller seen edge-on.
            ctx.fill(lit, horizontal: true, [(0, black(0.25)), (0.3, white(0.10)), (0.7, white(0.06)), (1, black(0.22))])
        }
    }

    if !small {
        // Knurling: fine ridges across the strip.
        let pitch: CGFloat = pt >= 512 ? 6 : 4
        let ridge: CGFloat = pt >= 512 ? 2 : 1
        ctx.clipped(to: stripPath) {
            var y = strip.maxY - pitch
            while y > strip.minY {
                ctx.setFillColor(black(0.32))
                ctx.fill(CGRect(x: strip.minX, y: y, width: stripWidth, height: ridge))
                ctx.setFillColor(white(y >= lit.minY ? 0.22 : 0.07))
                ctx.fill(CGRect(x: strip.minX, y: y + ridge, width: stripWidth, height: 1))
                y -= pitch
            }
            // Where the level stands.
            ctx.setFillColor(rgb(0xFFD9B8))
            ctx.fill(CGRect(x: strip.minX, y: lit.minY, width: stripWidth, height: ridge))
            // The seam between pad and strip.
            ctx.setFillColor(black(0.45))
            ctx.fill(CGRect(x: strip.minX, y: strip.minY, width: 1, height: strip.height))
        }
        ctx.rim(padPath, in: pad, width: 1, [(0, white(0.45)), (0.25, white(0.10)), (0.75, black(0)), (1, black(0.30))])
    }

    if full {
        // A hairline scale beside the strip, one tick per 10 %, lit up to the level.
        let top = pad.minY + pad.height * 0.12, bottom = pad.maxY - pad.height * 0.12
        for step in 0...10 {
            let y = (bottom - (bottom - top) * CGFloat(step) / 10).rounded()
            let length = (side * (step % 5 == 0 ? 0.04 : 0.024)).rounded()
            ctx.setFillColor(y >= lit.minY ? rgb(accent, 0.9) : white(0.22))
            ctx.fill(CGRect(x: strip.minX - (side * 0.022).rounded() - length, y: y, width: length, height: 1))
        }
    }

    return ctx.makeImage()!
}

// MARK: Output

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let resources = root.appendingPathComponent("Resources")
let iconset = root.appendingPathComponent(".build/AppIcon.iconset")
let files = FileManager.default

try? files.removeItem(at: iconset)
try files.createDirectory(at: iconset, withIntermediateDirectories: true)
try files.createDirectory(at: resources, withIntermediateDirectories: true)

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let image = drawIcon(points: CGFloat(points), scale: CGFloat(scale))
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
            .write(to: iconset.appendingPathComponent(name))
    }
}

let large = resources.appendingPathComponent("AppIcon-1024.png")
try? files.removeItem(at: large)
try files.copyItem(at: iconset.appendingPathComponent("icon_512x512@2x.png"), to: large)

let icns = resources.appendingPathComponent("AppIcon.icns")
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", icns.path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else {
    FileHandle.standardError.write(Data("make-icon: iconutil failed (status \(iconutil.terminationStatus))\n".utf8))
    exit(1)
}
print("wrote \(icns.path)")
print("wrote \(large.path)")
