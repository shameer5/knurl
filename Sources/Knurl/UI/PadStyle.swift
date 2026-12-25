import AppKit
import KnurlCore
import SwiftUI

/// How the trackpad drawing looks. Every style draws the same zones at the sizes the settings give them: a strip
/// is as thick as the edge is wide, a corner piece is as large as the corner. What changes is the shape of the
/// corner piece, and the strips make room for it.
enum PadStyle: String, CaseIterable {
    /// Square patches and straight strips. What shipped first.
    case classic
    /// One band around the rim, cut by even gaps into corner elbows and edge strips.
    case ring
    /// Round corner buttons. The strips' ends curve around them.
    case buttons
    /// Corner pads with slanted shoulders, and strips cut on the same slant, longer along the rim.
    case mitred
    /// Corner pads with S-curved shoulders, which the strips' ends follow.
    case organic
    /// Control Centre's parts: capsule sliders with the glyph at the low end, round toggles in the corners.
    case capsule
    /// Quarter-round corner pieces. The strips' ends are arcs about the same centre.
    case fan

    // The muted styles. A zone is part of the pad's outline rather than a piece set inside it, its solid part is
    // equally thin at every size, and it is grey until it is used or marked.

    /// The rim's own line swells along a zone and thins out again at its ends. A corner is the rim's curve, swollen.
    case rim
    /// `ring` grown into the rim: one thin band around the pad, cut into corner elbows and edge strips.
    case bezel
    /// The pad's outline grows low ears where the zones are. Inside there are only glyphs.
    case tabs
    /// Every zone is a shallow tray pressed into the edge: the outline steps in around it, as deep as the zone.
    case tray
    /// No shapes, only light: a zone glows from the rim as far in as it reaches. What the app draws.
    case glow
    /// Fine ridges across the rim along each edge, like a knob's knurl, which fill like a gauge. Corners as in `rim`.
    case knurl
    /// `bezel` cut into teeth like the rim of a knurled knob, around the corners too. A strip's teeth fill like a gauge.
    case bezelKnurl = "bezel-knurl"
    /// `knurl`'s fine ridges, around the corners too, with `glow`'s light behind them.
    case glowKnurl = "glow-knurl"

    var isMuted: Bool { ![.classic, .ring, .buttons, .mitred, .organic, .capsule, .fan].contains(self) }
    /// Shows a level by how brightly a strip shines, not by how much of it is filled.
    var shines: Bool { self == .glow || self == .glowKnurl }
    /// Draws past the rim, which `TrackpadView` clips its zones to.
    var reachesOut: Bool { self == .tabs }
    /// How wide a finger on the pad is drawn, in millimetres: a fingertip, or less beside quiet zones.
    var fingerMM: CGFloat { isMuted ? 6 : 9 }

    /// The style a drawing uses unless it is given one. A dev build can be told
    /// another with `--pad-style <name>`, or `--pad-style=<name>` where a bare name would be read as something else,
    /// as the snapshot harness does.
    static let current: PadStyle = {
        #if DEBUG
        let arguments = CommandLine.arguments
        for (index, argument) in arguments.enumerated() {
            let name = argument == "--pad-style" ? arguments.dropFirst(index + 1).first
                : argument.hasPrefix("--pad-style=") ? String(argument.dropFirst("--pad-style=".count)) : nil
            if let style = name.flatMap(PadStyle.init(rawValue:)) { return style }
        }
        #endif
        return .glow
    }()
}

/// How large the drawn part of a symbol is. SF Symbols are not the square their size suggests: "playpause.fill" is
/// half as wide again as its size, a padlock a third narrower, and each keeps its own empty margin around that.
enum SymbolInk {
    /// For a font size of one. Measured once for each symbol.
    private static var known: [String: CGSize] = [:]

    static func size(of symbol: String, at fontSize: CGFloat) -> CGSize {
        let ems = known[symbol] ?? measured(symbol)
        known[symbol] = ems
        return CGSize(width: ems.width * fontSize, height: ems.height * fontSize)
    }

    /// Drawn large into a bitmap, and the rows and columns that hold any of it counted.
    private static func measured(_ symbol: String) -> CGSize {
        let probe: CGFloat = 64
        guard let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: probe, weight: .semibold)) else { return CGSize(width: 1, height: 1) }
        let wide = Int(image.size.width.rounded(.up)), high = Int(image.size.height.rounded(.up))
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: wide, pixelsHigh: high, bitsPerSample: 8,
                                            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                            bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return CGSize(width: 1, height: 1) }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(in: CGRect(origin: .zero, size: image.size))
        NSGraphicsContext.restoreGraphicsState()
        guard let data = bitmap.bitmapData else { return CGSize(width: 1, height: 1) }
        var left = wide, right = 0, top = high, bottom = 0
        for y in 0..<high {
            for x in 0..<wide where data[y * bitmap.bytesPerRow + 4 * x + 3] > 50 {
                (left, right, top, bottom) = (min(left, x), max(right, x + 1), min(top, y), max(bottom, y + 1))
            }
        }
        guard right > left else { return CGSize(width: 1, height: 1) }
        return CGSize(width: CGFloat(right - left) / probe, height: CGFloat(bottom - top) / probe)
    }
}

/// The outline of every zone in one style, for one size of drawing and one pair of zone sizes.
///
/// The corner piece is drawn first. A strip is then the band along its edge, less everything within a gap of the
/// corner pieces at its ends, so its ends follow them at the same distance all the way. Where the band is thicker
/// than the corner piece, two strips meet behind it and are mitred apart. `classic` has no outlines here:
/// `TrackpadView` draws it as it always has.
struct PadShapes {
    struct Piece {
        var outline = Path()
        /// The centre of the piece's glyph, and its point size.
        var glyphAt = CGPoint.zero
        var glyphSize: CGFloat = 8
        /// False when the piece is too thin to hold its glyph, which then sits beside it, inside the pad.
        var holdsGlyph = true
        /// The whole zone, as deep as it reaches. Only the muted styles draw it.
        var area = Path()
        /// The point of the glyph that `glyphAt` places: its centre, or an edge or a corner of the box it is drawn in.
        var glyphAnchor = UnitPoint.center

        func applying(_ transform: CGAffineTransform) -> Piece {
            // A mirrored piece hangs its glyph by the mirrored point.
            let x = glyphAnchor.x - 0.5, y = glyphAnchor.y - 0.5
            let anchor = UnitPoint(x: 0.5 + transform.a * x + transform.c * y, y: 0.5 + transform.b * x + transform.d * y)
            return Piece(outline: outline.applying(transform), glyphAt: glyphAt.applying(transform), glyphSize: glyphSize,
                         holdsGlyph: holdsGlyph, area: area.applying(transform), glyphAnchor: anchor)
        }

        /// The frame of a glyph whose drawn part is `ink` large, its anchored point at `glyphAt`.
        func glyphFrame(_ ink: CGSize) -> CGRect {
            CGRect(x: glyphAt.x - glyphAnchor.x * ink.width, y: glyphAt.y - glyphAnchor.y * ink.height,
                   width: ink.width, height: ink.height)
        }
    }

    private(set) var strips: [PadEdge: Piece] = [:]
    private(set) var corners: [PadCorner: Piece] = [:]

    private init(_ key: Key) {
        let draft = Draft(style: key.style, scale: key.scale, edgeMM: key.edgeMM, cornerMM: key.cornerMM)
        let w = key.width, h = key.height
        // One corner piece, mirrored into the four corners.
        let pad = draft.pad
        corners[.topLeft] = pad
        corners[.topRight] = pad.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: w, ty: 0))
        corners[.bottomLeft] = pad.applying(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: h))
        corners[.bottomRight] = pad.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h))
        // One strip for each length, laid along the four edges. A level rises from a strip's low end: the left
        // end of a strip that lies flat, the bottom of one that stands.
        strips[.top] = draft.strip(length: w, pad: pad.outline.cgPath, lowEndFirst: true)
        strips[.bottom] = strips[.top]?.applying(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: h))
        strips[.left] = draft.strip(length: h, pad: pad.outline.cgPath, lowEndFirst: false)
            .applying(CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0))
        strips[.right] = strips[.left]?.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: w, ty: 0))
    }

    // MARK: Lookup

    private struct Key: Hashable {
        var style: PadStyle
        var width: CGFloat, height: CGFloat, scale: CGFloat
        var edgeMM: Double, cornerMM: Double
    }

    /// The outlines last asked for. A drawing asks again on every touch frame, and the answer rarely changes.
    private static var known: [Key: PadShapes] = [:]

    /// The outlines for a drawing of `size`, at `scale` points to the millimetre.
    static func shapes(style: PadStyle, size: CGSize, scale: CGFloat, settings: KnurlSettings) -> PadShapes {
        let key = Key(style: style, width: size.width, height: size.height, scale: scale,
                      edgeMM: settings.edgeWidthMM, cornerMM: settings.cornerSizeMM)
        if let shapes = known[key] { return shapes }
        // ponytail: forgets everything when full. Dragging a size slider is what fills it; keep the newest if that ever shows.
        if known.count >= 64 { known.removeAll() }
        let shapes = PadShapes(key)
        known[key] = shapes
        return shapes
    }

    /// The part of an edge that its strip covers, as fractions of the edge's length.
    static func stripSpan(style: PadStyle, settings: KnurlSettings, lengthMM: Double) -> ClosedRange<Double> {
        // Outlines do not depend on the drawing's size, so one drawn at a point to the millimetre measures them.
        let pad = shapes(style: style, size: CGSize(width: lengthMM, height: lengthMM), scale: 1, settings: settings)
        guard lengthMM > 0, let frame = pad.strips[.top]?.outline.boundingRect, !frame.isNull, frame.width > 0 else {
            return 0.5...0.5
        }
        return (frame.minX / lengthMM)...(frame.maxX / lengthMM)
    }
}

/// One corner piece and one strip, worked out with the pad's corner at the origin and the edge along x.
private struct Draft {
    let style: PadStyle
    /// The gap around every piece, the edge's width, the corner's size and the rim's radius, in the drawing's units.
    let gap: CGFloat, edge: CGFloat, corner: CGFloat, rim: CGFloat
    /// The radius of a piece's own corners, and the same before a style has tightened it.
    let soft: CGFloat, zone: CGFloat
    /// Points to the millimetre.
    let mm: CGFloat

    init(style: PadStyle, scale: CGFloat, edgeMM: Double, cornerMM: Double) {
        self.style = style
        mm = scale
        gap = TrackpadView.gapMM * scale
        edge = edgeMM * scale
        corner = cornerMM * scale
        rim = TrackpadView.rimRadiusMM * scale
        zone = TrackpadView.zoneRadiusMM * scale
        // Pieces cut from one band, or to fit a neighbour, keep tighter corners than pieces that stand apart.
        soft = zone * ([.ring, .buttons, .mitred].contains(style) ? 0.7 : 1)
    }

    /// How far a mitre runs along the rim for each unit it goes into the pad. 1 would be a picture frame's 45°;
    /// at that a corner pad of the usual size is cut to a lozenge.
    private static let mitreLean: CGFloat = 0.5
    /// The angle each arc of an S-shoulder turns through. More is rounder, and soon a blob.
    private static let ogeeSweep = CGFloat.pi / 4

    /// How thick a strip is drawn, and how large a corner piece.
    private var thickness: CGFloat { max(gap, edge - gap) }
    private var side: CGFloat { max(gap, corner - gap) }
    /// The radius at a strip's corners: `soft`, or less where the strip is too thin for it.
    private var stripSoft: CGFloat { min(soft, thickness * 0.46) }
    private var padSoft: CGFloat { min(soft, side * 0.25) }

    /// The corner's square with the rim's curve at its outer corner, drawn `inset` smaller all round. Every corner
    /// piece starts from one of these drawn small and is then grown back, which rounds its corners.
    private func square(inset: CGFloat) -> CGPath {
        UnevenRoundedRectangle(topLeadingRadius: max(0, rim - gap - inset), style: .continuous)
            .path(in: CGRect(x: gap, y: gap, width: side, height: side).insetBy(dx: inset, dy: inset)).cgPath
    }

    // MARK: Corner pieces

    var pad: PadShapes.Piece {
        let middle = gap + side / 2
        switch style {
        case .classic:
            return .init()
        case .ring:
            return elbow
        case .buttons, .capsule:
            return .init(outline: Path(ellipseIn: disc), glyphAt: CGPoint(x: disc.midX, y: disc.midY), glyphSize: max(8, side * 0.4))
        case .mitred:
            return .init(outline: Path(bevelled), glyphAt: CGPoint(x: middle, y: middle), glyphSize: max(8, side * 0.34))
        case .organic:
            return .init(outline: Path(shouldered), glyphAt: CGPoint(x: middle, y: middle), glyphSize: max(8, side * 0.38))
        case .fan:
            // The middle of the largest circle a quarter disc holds.
            let centre = gap + side * 0.42
            return .init(outline: Path(quarter), glyphAt: CGPoint(x: centre, y: centre), glyphSize: max(8, side * 0.36))
        case .rim, .bezel, .tabs, .tray, .glow, .knurl, .bezelKnurl, .glowKnurl:
            return quietPad
        }
    }

    /// The band's corner: an L as thick as the band and as long as the corner is large. A corner no larger than
    /// the band is thick is the whole square.
    private var elbow: PadShapes.Piece {
        let depth = min(edge, corner), block = depth - gap
        let r = min(soft, block * 0.46)
        // The pad inside the band. Its corner is concentric with the rim's where the band is thin enough for that,
        // and never tighter than a piece's own corners.
        let hollow = Path(roundedRect: CGRect(x: edge - r, y: edge - r, width: 4 * corner, height: 4 * corner),
                          cornerRadius: max(rim - edge, zone) + r, style: .continuous).cgPath
        let outline = Path(square(inset: r).subtracting(hollow).grown(by: r))

        // The glyph sits in the bend, in the middle of the largest circle that fits between the rim's curve and
        // the band's inner sides. A band too thin for it leaves the glyph in the nook the elbow wraps.
        let root = CGFloat(2).squareRoot()
        if block >= 22 || corner <= edge {
            let centre = max((gap + depth) / 2, (depth + gap + rim * (root - 1)) / (1 + root))
            return .init(outline: outline, glyphAt: CGPoint(x: centre, y: centre), glyphSize: max(8, block * 0.4))
        }
        let nook = corner - edge
        let centre = edge + max(10.5, nook / 2)
        return .init(outline: outline, glyphAt: CGPoint(x: centre, y: centre), glyphSize: min(13, max(9.5, nook * 0.42)), holdsGlyph: false)
    }

    /// The round button's frame. A small one moves in from the rim's corner until the curve is a gap away, as
    /// the straight sides are.
    private var disc: CGRect {
        let radius = side / 2
        let centre = max(gap + radius, rim - (rim - gap - radius) / CGFloat(2).squareRoot())
        return CGRect(x: centre - radius, y: centre - radius, width: side, height: side)
    }

    /// The corner's square with the shoulders beside the strips cut off on a slant, as deep as the strips are
    /// thick, but never into the rim's curve.
    private var bevelled: CGPath {
        let r = padSoft
        let lean = Self.mitreLean
        let bevel = max(0, min(thickness, (corner - rim - soft / 2) / lean))
        guard bevel > 0 else { return square(inset: r).grown(by: r) }
        // The cut runs from the rim, `lean` of its depth short of the pad's side, down to the side.
        let length = bevel * (1 + lean * lean).squareRoot()
        let out = CGVector(dx: bevel / length, dy: -bevel * lean / length)
        let through = CGPoint(x: corner - bevel * lean - r * out.dx, y: gap - r * out.dy)
        return square(inset: r)
            .intersection(.half(through: through, facing: out))
            .intersection(.half(through: CGPoint(x: through.y, y: through.x), facing: CGVector(dx: out.dy, dy: out.dx)))
            .grown(by: r)
    }

    /// The corner's square with an S-curve at each shoulder: two equal arcs, the first leaving the rim and the
    /// second meeting the pad's side, both at right angles. As deep as the strips are thick where there is room.
    private var shouldered: CGPath {
        let r = padSoft
        let sweep = Self.ogeeSweep
        // The arcs' radius. The S is 2·sin(sweep) of it deep and 2·(1 − cos(sweep)) of it wide.
        let arc = min(thickness / (2 * sin(sweep)), (corner - rim - soft) / (2 * (1 - cos(sweep))))
        let plain = square(inset: r)
        // Too small to draw as a curve: a rounded square.
        guard arc > r * 1.25 else { return plain.grown(by: r) }

        let width = 2 * arc * (1 - cos(sweep)), depth = 2 * arc * sin(sweep)
        let first = CGPoint(x: corner - width + arc, y: gap), second = CGPoint(x: corner - arc, y: gap + depth)
        // Drawn `r` inside the finished outline: the hollow arc is wider by that much and the rounded one tighter.
        let steps = 16
        let from = asin(r / (arc + r))
        var points: [CGPoint] = (0...steps).map { step in
            let angle = from + (sweep - from) * CGFloat(step) / CGFloat(steps)
            return CGPoint(x: first.x - (arc + r) * cos(angle), y: first.y + (arc + r) * sin(angle))
        }
        points += (1...steps).map { step in
            let angle = sweep * (1 - CGFloat(step) / CGFloat(steps))
            return CGPoint(x: second.x + (arc - r) * cos(angle), y: second.y - (arc - r) * sin(angle))
        }
        // What the S cuts away: everything outside it, towards the strip.
        let far = 4 * corner
        let notch = CGMutablePath()
        notch.addLines(between: points + [CGPoint(x: far, y: gap + depth), CGPoint(x: far, y: -far), CGPoint(x: points[0].x, y: -far)])
        notch.closeSubpath()
        let mirrored = notch.moved(by: CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0))
        return plain.subtracting(notch).subtracting(mirrored).grown(by: r)
    }

    /// A quarter disc about the corner, reaching as far along each edge as the corner is large.
    private var quarter: CGPath {
        let r = padSoft
        let reach = side - r
        return square(inset: r)
            .intersection(CGPath(ellipseIn: CGRect(x: gap - reach, y: gap - reach, width: 2 * reach, height: 2 * reach), transform: nil))
            .grown(by: r)
    }

    // MARK: Strips

    /// The strip along an edge of this length. `lowEndFirst` says which end a level rises from.
    func strip(length: CGFloat, pad: CGPath, lowEndFirst: Bool) -> PadShapes.Piece {
        if style.isMuted { return quietStrip(length: length) }
        let size = max(8, thickness * 0.56)
        // A strip too thin for its glyph leaves it just inside the pad.
        let holds = thickness >= 12
        let across = holds ? gap + thickness / 2 : edge + 7

        if style == .capsule {
            let margin = min(0.45 * length, max(corner, edge) + gap)
            let track = CGRect(x: margin, y: gap, width: length - 2 * margin, height: thickness)
            // The glyph rides the low end, where the level's knob starts. Beside a thin track it goes to the
            // middle instead: at the ends the glyphs of two strips would crowd one corner.
            let along = !holds ? length / 2 : lowEndFirst ? track.minX + thickness / 2 : track.maxX - thickness / 2
            return .init(outline: Path(roundedRect: track, cornerRadius: thickness / 2),
                         glyphAt: CGPoint(x: along, y: across), glyphSize: size, holdsGlyph: holds)
        }

        // Drawn `r` smaller and grown back, which rounds every corner the cuts leave.
        let r = stripSoft
        let clear = pad.grown(by: gap + r)
        // Half the gap from the corner's diagonal, so that two strips meeting behind a corner piece keep the gap.
        let mitre = (gap / 2 + r) * CGFloat(2).squareRoot()
        // No part of a strip lies between a round button and the rim's corner.
        let start = style == .buttons ? disc.midX : gap + r
        let band = CGRect(x: start, y: gap + r, width: max(0, length - 2 * start), height: thickness - 2 * r)
        let outline = CGPath(rect: band, transform: nil)
            .intersection(.half(through: CGPoint(x: mitre, y: 0), facing: CGVector(dx: -1, dy: 1)))
            .intersection(.half(through: CGPoint(x: length - mitre, y: 0), facing: CGVector(dx: 1, dy: 1)))
            .subtracting(clear)
            .subtracting(clear.moved(by: CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: length, ty: 0)))
            .grown(by: r)
        return .init(outline: Path(outline), glyphAt: CGPoint(x: length / 2, y: across), glyphSize: size, holdsGlyph: holds)
    }
}

// MARK: Muted styles

extension Draft {
    /// How far a muted style's solid part reaches from the rim, whatever the size of the zone: it says where the zone
    /// is. The glyph says what it does, and a wash how deep it reaches.
    private var lip: CGFloat {
        switch style {
        case .bezel, .knurl, .tabs, .glowKnurl: 1.5 * mm
        // Teeth are too small to blur: their ends fall on whole pixels.
        case .bezelKnurl: crisp(1.5 * mm)
        case .rim: 1.0 * mm
        default: 1.1 * mm
        }
    }
    /// How far apart ridges are, or teeth, and how wide the cut between two teeth: a third of that.
    private var pitch: CGFloat { (style == .bezelKnurl ? 1.2 : 1.5) * mm }
    private var slot: CGFloat { crisp(crisp(pitch) / 3) }
    /// How wide a ridge is drawn.
    private var ridge: CGFloat { 0.35 * mm }
    /// The nearest whole number of half points, which are the pixels of a Retina screen.
    private func crisp(_ length: CGFloat) -> CGFloat { max(0.5, (2 * length).rounded() / 2) }
    /// A corner's, a little heavier in `rim`, where a button meets two sliders.
    private var cornerLip: CGFloat { style == .rim ? 1.35 * mm : lip }
    /// How far along the rim a swelling takes to reach its full thickness.
    private var taper: CGFloat { 3.2 * mm }
    private var glyph: CGFloat { 3.6 * mm }
    /// The least room a glyph keeps from the lines around it: a quarter of its size.
    private var clear: CGFloat { 0.9 * mm }
    /// How rounded a tray's walls turn into the rim.
    private var flare: CGFloat { 0.6 * mm }
    /// Past anything drawn, for cuts that should reach beyond the drawing.
    private var far: CGFloat { 4 * (corner + edge + rim) }
    /// How far the solid part reaches into the pad, which the glyphs keep clear of.
    private func inner(_ lip: CGFloat) -> CGFloat {
        switch style {
        case .rim, .bezel, .bezelKnurl, .glowKnurl: lip
        // A ridge's round end reaches half its width further.
        case .knurl: lip + ridge / 2
        default: 0
        }
    }
    private var transposed: CGAffineTransform { CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0) }
    private var root2: CGFloat { CGFloat(2).squareRoot() }

    /// How far inside the rim the glyphs' keyline runs. Every glyph hangs from it by the edge of its own drawn part,
    /// in a corner by two, so a wide glyph keeps the same room as a narrow one: `clear` where the solid part's curve
    /// passes the keyline's corner, and about twice that, half a glyph, along its straight runs.
    private var keyline: CGFloat {
        let solid = max(inner(lip), inner(cornerLip))
        return solid + clear + max(0, rim - solid - clear) * (1 - 1 / root2)
    }

    /// How far short of the line between a corner and a strip each of them stops. Among teeth the gap has to be
    /// wider than a cut to be seen.
    private var short: CGFloat { style == .bezelKnurl ? pitch : gap / 2 }

    var quietPad: PadShapes.Piece {
        let end = corner - short
        // Where a tray keeps the middle of its glyph: on the corner's diagonal.
        let along = keyline + glyph / 2
        var area = CGPath(rect: CGRect(x: -far, y: -far, width: far + corner, height: far + corner), transform: nil)
        let outline: CGPath
        switch style {
        case .bezel:
            outline = elbow(end)
        case .tabs:
            outline = band(from: -2, to: lip).intersection(nearCorner(end, depth: -lip))
        case .tray:
            // As round as `fan`'s quarter disc where that leaves the glyph room, and squarer where it would not.
            let u = end - along - 0.7 * glyph - 0.5 * mm, v = end - along - 0.5 * glyph - 0.5 * mm
            let round = min(end, max(0, u + v + (2 * max(0, u) * max(0, v)).squareRoot()))
            area = Path(roundedRect: CGRect(x: -far, y: -far, width: far + end, height: far + end), cornerRadius: round,
                        style: .circular).cgPath
                .union(flared(at: end, toward: 1))
                .union(flared(at: end, toward: 1).moved(by: transposed))
            outline = area
        case .glow:
            area = CGPath(ellipseIn: CGRect(x: -end, y: -end, width: 2 * end, height: 2 * end), transform: nil)
            outline = area
        case .bezelKnurl:
            outline = cornerTeeth(end)
        case .glowKnurl:
            area = CGPath(ellipseIn: CGRect(x: -end, y: -end, width: 2 * end, height: 2 * end), transform: nil)
            outline = cornerRidges(end)
        default:
            outline = band(from: -cornerLip, to: 1).intersection(nearCorner(end, depth: cornerLip))
        }
        if style == .tray {
            return .init(outline: Path(outline), glyphAt: CGPoint(x: along, y: along), glyphSize: glyph, area: Path(area))
        }
        return .init(outline: Path(outline), glyphAt: CGPoint(x: keyline, y: keyline), glyphSize: glyph, area: Path(area),
                     glyphAnchor: .topLeading)
    }

    func quietStrip(length: CGFloat) -> PadShapes.Piece {
        // A tray shows how deep it reaches, so it keeps clear of the other edge's where that reaches past the corner.
        let a = (style == .tray ? max(corner, edge) : corner) + short
        let b = max(a, length - a)
        let track = Path(roundedRect: CGRect(x: a, y: -lip, width: b - a, height: 2 * lip), cornerRadius: lip / 2).cgPath
        var area = CGPath(rect: CGRect(x: a, y: -far, width: b - a, height: far + edge), transform: nil)
        let outline: CGPath
        switch style {
        case .bezel, .glow:
            outline = track
        case .tabs:
            outline = swell(a, b, depth: -lip)
        case .tray:
            area = trayStrip(a, b)
            outline = track
        case .knurl:
            outline = ridges(a, b)
        case .glowKnurl:
            outline = teeth(a, b, width: crisp(ridge), tapered: true)
        case .bezelKnurl:
            outline = teeth(a, b, width: crisp(pitch) - slot, tapered: false)
        default:
            outline = swell(a, b, depth: lip)
        }
        if style == .tray {
            // In the middle of a tray that holds it, and past one too narrow to.
            let across = edge >= glyph + 2 * clear ? edge / 2 : edge + clear + glyph / 2
            return .init(outline: Path(outline), glyphAt: CGPoint(x: length / 2, y: across), glyphSize: glyph, area: Path(area))
        }
        return .init(outline: Path(outline), glyphAt: CGPoint(x: length / 2, y: keyline), glyphSize: glyph, area: Path(area),
                     glyphAnchor: .top)
    }

    /// The rim moved outwards by `offset`, inwards where it is negative, its corner kept concentric.
    private func rimShape(_ offset: CGFloat) -> CGPath {
        Path(roundedRect: CGRect(x: -offset, y: -offset, width: far, height: far), cornerRadius: max(0, rim + offset),
             style: .continuous).cgPath
    }

    private func band(from inner: CGFloat, to outer: CGFloat) -> CGPath {
        rimShape(outer).subtracting(rimShape(inner))
    }

    /// Everything nearer the corner than `end` along both edges, except that by the rim the cut eases from the rim
    /// at `end` to `depth` from it over `taper`, outside the rim where `depth` is negative.
    private func nearCorner(_ end: CGFloat, depth: CGFloat) -> CGPath {
        let side: CGFloat = depth < 0 ? -1 : 1
        let ease = min(taper, end / 2)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -far, y: -side * far))
        path.addLine(to: CGPoint(x: end, y: -side * far))
        path.addLine(to: CGPoint(x: end, y: 0))
        path.addCurve(to: CGPoint(x: end - ease, y: depth), control1: CGPoint(x: end - ease / 2, y: 0),
                      control2: CGPoint(x: end - ease / 2, y: depth))
        path.addLine(to: CGPoint(x: end - ease, y: side * far))
        path.addLine(to: CGPoint(x: -far, y: side * far))
        path.closeSubpath()
        return path.intersection(path.moved(by: transposed))
    }

    /// A band along the top edge from `a` to `b`, `depth` from the rim, outside it where negative, easing into the
    /// rim at both ends.
    private func swell(_ a: CGFloat, _ b: CGFloat, depth: CGFloat) -> CGPath {
        let ease = min(taper, (b - a) / 2)
        // Past the rim's line: outside it for a band inside, so that no seam shows along it, and over the pad's own
        // hairline for one outside, which takes its place.
        let base: CGFloat = depth < 0 ? 2 : -1
        let path = CGMutablePath()
        path.move(to: CGPoint(x: a, y: base))
        path.addLine(to: CGPoint(x: a, y: 0))
        path.addCurve(to: CGPoint(x: a + ease, y: depth), control1: CGPoint(x: a + ease / 2, y: 0),
                      control2: CGPoint(x: a + ease / 2, y: depth))
        path.addLine(to: CGPoint(x: b - ease, y: depth))
        path.addCurve(to: CGPoint(x: b, y: 0), control1: CGPoint(x: b - ease / 2, y: depth),
                      control2: CGPoint(x: b - ease / 2, y: 0))
        path.addLine(to: CGPoint(x: b, y: base))
        path.closeSubpath()
        return path
    }

    /// `bezel`'s corner: the band along the rim as far as the corner reaches, cut square a little short of the strips.
    private func elbow(_ end: CGFloat) -> CGPath {
        // Drawn `r` smaller and grown back, which rounds the cut ends.
        let r = lip / 2
        return band(from: r - lip, to: lip - r)
            .intersection(CGPath(rect: CGRect(x: -far, y: -far, width: far + end - r, height: far + end - r), transform: nil))
            .grown(by: r)
    }

    private func trayStrip(_ a: CGFloat, _ b: CGFloat) -> CGPath {
        Path(roundedRect: CGRect(x: a, y: -far, width: b - a, height: far + edge), cornerRadius: min(zone, edge / 2),
             style: .continuous).cgPath
            .union(flared(at: a, toward: -1))
            .union(flared(at: b, toward: 1))
    }

    /// What turns a tray's wall at `x` along the top edge into the rim, on the side `toward` points to.
    private func flared(at x: CGFloat, toward side: CGFloat) -> CGPath {
        let square = CGRect(x: side > 0 ? x : x - flare, y: -far, width: flare, height: far + flare)
        let round = CGRect(x: side > 0 ? x : x - 2 * flare, y: 0, width: 2 * flare, height: 2 * flare)
        return CGPath(rect: square, transform: nil).subtracting(CGPath(ellipseIn: round, transform: nil))
    }

    /// `knurl`'s ridges across the rim from `a` to `b`, shorter towards both ends.
    private func ridges(_ a: CGFloat, _ b: CGFloat) -> CGPath {
        let count = max(1, Int(((b - a) / pitch).rounded()))
        let lines = CGMutablePath()
        for index in 0..<count {
            let x = a + (b - a) * (CGFloat(index) + 0.5) / CGFloat(count)
            let near = min(1, min(x - a, b - x) / taper)
            lines.move(to: CGPoint(x: x, y: -1))
            lines.addLine(to: CGPoint(x: x, y: lip * (0.4 + 0.6 * near * near * (3 - 2 * near))))
        }
        return lines.copy(strokingWithWidth: ridge, lineCap: .round, lineJoin: .round, miterLimit: 1)
    }

    // MARK: Around the corner

    /// A point on the rim, `s` along it from the middle of the corner's curve: along the top edge where positive, down
    /// the left edge where negative. And the way into the pad from there. The curve is taken for a circle's, which it
    /// is to within a hair.
    private func onRim(_ s: CGFloat) -> (at: CGPoint, inward: CGVector) {
        let half = rim * .pi / 4
        guard abs(s) > half else {
            let angle = 1.25 * .pi + s / rim
            return (CGPoint(x: rim + rim * cos(angle), y: rim + rim * sin(angle)), CGVector(dx: -cos(angle), dy: -sin(angle)))
        }
        let along = rim + abs(s) - half
        return s > 0 ? (CGPoint(x: along, y: 0), CGVector(dx: 0, dy: 1)) : (CGPoint(x: 0, y: along), CGVector(dx: 1, dy: 0))
    }

    /// How far a corner's run goes along the rim, either way from the middle of the curve, to stop at `end` along both edges.
    private func run(to end: CGFloat) -> CGFloat { rim * .pi / 4 + max(0, end - rim) }

    /// Lines across the rim at each place along it, from just outside to `depth` inside.
    private func across(_ places: [CGFloat], depth: (CGFloat) -> CGFloat) -> CGPath {
        let lines = CGMutablePath()
        for s in places {
            let (at, inward) = onRim(s), depth = depth(s)
            lines.move(to: CGPoint(x: at.x - inward.dx, y: at.y - inward.dy))
            lines.addLine(to: CGPoint(x: at.x + inward.dx * depth, y: at.y + inward.dy * depth))
        }
        return lines
    }

    /// Ridges around the corner, shorter towards both ends of its run as a strip's are.
    private func cornerRidges(_ end: CGFloat) -> CGPath {
        let run = run(to: end)
        let count = max(1, Int((2 * run / pitch).rounded()))
        let places = (0..<count).map { -run + 2 * run * (CGFloat($0) + 0.5) / CGFloat(count) }
        return across(places) { s in
            let near = min(1, (run - abs(s)) / taper)
            return lip * (0.4 + 0.6 * near * near * (3 - 2 * near))
        }
        .copy(strokingWithWidth: crisp(ridge), lineCap: .butt, lineJoin: .miter, miterLimit: 1)
    }

    /// `bezel`'s corner with even cuts across it, which leave teeth: square on the straight runs, wedges around the curve.
    private func cornerTeeth(_ end: CGFloat) -> CGPath {
        let run = run(to: end)
        let count = max(1, Int((2 * run / pitch).rounded()))
        let cuts = (1..<count).map { -run + 2 * run * CGFloat($0) / CGFloat(count) }
        return band(from: -lip, to: 1)
            .intersection(CGPath(rect: CGRect(x: -far, y: -far, width: far + end, height: far + end), transform: nil))
            .subtracting(across(cuts) { _ in 2 * lip }
                .copy(strokingWithWidth: slot, lineCap: .butt, lineJoin: .miter, miterLimit: 1))
    }

    /// A row of teeth across the rim from `a` to `b`, each `width` wide: `bezel`'s strip cut up, or ridges where they
    /// are thin and `tapered`, shorter towards both ends. Whole pixels wide and apart, so that none comes out softer
    /// than the next.
    private func teeth(_ a: CGFloat, _ b: CGFloat, width: CGFloat, tapered: Bool) -> CGPath {
        let step = crisp(pitch)
        let count = max(1, Int(((b - a - width) / step).rounded(.down)) + 1)
        let first = crisp(a + (b - a - (CGFloat(count - 1) * step + width)) / 2)
        let row = CGMutablePath()
        for index in 0..<count {
            let x = first + CGFloat(index) * step
            let near = tapered ? min(1, min(x + width / 2 - a, b - x - width / 2) / taper) : 1
            row.addRect(CGRect(x: x, y: -1, width: width, height: 1 + crisp(lip * (0.4 + 0.6 * near * near * (3 - 2 * near)))))
        }
        return row
    }
}

// Core Graphics' own path arithmetic: SwiftUI's puts off the work, and two of its intersections in a row come out wrong.
private extension CGPath {
    /// The outline moved outwards by `distance`. Corners that point outwards come out round, at that radius.
    func grown(by distance: CGFloat) -> CGPath {
        guard distance > 0 else { return self }
        return union(copy(strokingWithWidth: 2 * distance, lineCap: .butt, lineJoin: .round, miterLimit: 10))
    }

    func moved(by transform: CGAffineTransform) -> CGPath {
        var transform = transform
        return copy(using: &transform) ?? self
    }

    /// Everything on one side of a line: the side that `facing` points away from. Large enough to cut any drawing with.
    static func half(through point: CGPoint, facing: CGVector) -> CGPath {
        let length = (facing.dx * facing.dx + facing.dy * facing.dy).squareRoot()
        let out = CGVector(dx: facing.dx / length, dy: facing.dy / length), along = CGVector(dx: -out.dy, dy: out.dx)
        let far: CGFloat = 10_000
        let path = CGMutablePath()
        path.addLines(between: [
            CGPoint(x: point.x + along.dx * far, y: point.y + along.dy * far),
            CGPoint(x: point.x - along.dx * far, y: point.y - along.dy * far),
            CGPoint(x: point.x - (along.dx + out.dx) * far, y: point.y - (along.dy + out.dy) * far),
            CGPoint(x: point.x + (along.dx - out.dx) * far, y: point.y + (along.dy - out.dy) * far),
        ])
        path.closeSubpath()
        return path
    }
}

private extension Path {
    /// A line of this width just inside the outline.
    func inline<S: ShapeStyle>(_ style: S, width: CGFloat, dash: [CGFloat] = []) -> some View {
        stroke(style, style: StrokeStyle(lineWidth: 2 * width, dash: dash)).clipShape(self)
    }
}

/// The zones of the drawing in every style but the classic one, which `TrackpadView` draws itself.
struct PadZones: View {
    var style: PadStyle
    var settings: KnurlSettings
    var size: CGSize
    /// Points per millimetre.
    var scale: CGFloat
    var slide: TouchFeed.Slide?
    var corners: [PadCorner: CornerLight] = [:]
    var isMarked: (PadZone) -> Bool
    var showsInactiveZones: Bool
    /// Draw only what lies past the rim, for a layer laid over the pad without its clip.
    var outside = false
    @Environment(\.self) private var environment

    var body: some View {
        let shapes = PadShapes.shapes(style: style, size: size, scale: scale, settings: settings)
        ZStack {
            ForEach(PadEdge.allCases, id: \.self) { edge in
                if let piece = shapes.strips[edge] {
                    if style.isMuted { quietStrip(edge, piece) } else { strip(edge, piece) }
                }
            }
            ForEach(PadCorner.allCases, id: \.self) { corner in
                if let piece = shapes.corners[corner] {
                    if style.isMuted {
                        CornerClock(light: corners[corner]) { quietKey(corner, piece, $0) }
                    } else {
                        key(corner, piece)
                    }
                }
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private var dashes: [CGFloat] { [3, 3] }

    /// A slider: a quiet groove with its glyph, which fills with the level while a finger slides along it.
    private func strip(_ edge: PadEdge, _ piece: PadShapes.Piece) -> some View {
        let target = settings[edge]
        let isOn = settings.enabled && target != .off
        let isSliding = isOn && slide?.edge == edge
        let marked = isMarked(.edge(edge))
        // Control Centre's slider keeps a neutral track and its glyph, which the level's round end always holds.
        let isCapsule = style == .capsule

        return ZStack {
            if isOn {
                piece.outline.fill(marked || (isSliding && !isCapsule) ? Theme.Palette.accent.opacity(0.3) : Theme.Palette.textPrimary.opacity(0.08))
                if isSliding, let level = slide?.level {
                    filled(piece.outline.boundingRect, to: level, along: edge).fill(Theme.Palette.accent).clipShape(piece.outline)
                }
                if marked { piece.outline.inline(Theme.Palette.accent, width: 1.5) }
                if !isSliding || isCapsule || !piece.holdsGlyph {
                    Image(systemName: target.symbol)
                        .font(.system(size: piece.glyphSize, weight: .semibold))
                        .foregroundStyle(isSliding && piece.holdsGlyph ? Theme.Palette.onAccent : Theme.Palette.accent)
                        .position(piece.glyphAt)
                }
            } else if showsInactiveZones {
                piece.outline.inline(Theme.Palette.textTertiary.opacity(marked ? 1 : 0.5), width: 1, dash: dashes)
            }
        }
        .animation(Theme.Motion.quick, value: marked)
    }

    /// The part of a strip's frame that a level fills, from its low end.
    private func filled(_ frame: CGRect, to level: Double, along edge: PadEdge) -> Path {
        // A capsule's level ends in a round knob, which is all that shows at nothing.
        let knob = style == .capsule ? min(frame.width, frame.height) : 0
        let level = min(1, max(0, level))
        let part: CGRect
        if edge.isVertical {
            let height = knob + (frame.height - knob) * level
            part = CGRect(x: frame.minX, y: frame.maxY - height, width: frame.width, height: height)
        } else {
            part = CGRect(x: frame.minX, y: frame.minY, width: knob + (frame.width - knob) * level, height: frame.height)
        }
        return Path(roundedRect: part, cornerRadius: knob / 2)
    }

    /// A button: a solid key in the corner.
    private func key(_ corner: PadCorner, _ piece: PadShapes.Piece) -> some View {
        let action = settings[corner]
        let isOn = settings.enabled && action != .none
        let marked = isMarked(.corner(corner))

        return ZStack {
            if isOn {
                piece.outline.fill(Theme.Palette.accent.opacity(marked ? 1 : 0.88))
                Image(systemName: action.symbol)
                    .font(.system(size: piece.glyphSize, weight: .semibold))
                    .foregroundStyle(piece.holdsGlyph ? Theme.Palette.onAccent : Theme.Palette.accent)
                    .position(piece.glyphAt)
                if marked { piece.outline.inline(Theme.Palette.textPrimary, width: 1.5) }
            } else if showsInactiveZones {
                piece.outline.inline(Theme.Palette.textTertiary.opacity(marked ? 1 : 0.5), width: 1, dash: dashes)
            }
        }
        .animation(Theme.Motion.quick, value: marked)
    }

    // MARK: Muted styles

    /// The solid part of a zone at rest.
    private var quiet: Color { Theme.Palette.textPrimary.opacity(0.2) }
    /// The styles whose zones are all wash. A tray's strip shows a track while it is in use; light shows nothing solid.
    private var isWash: Bool { style == .tray || style == .glow }
    /// Whether this layer draws a zone's solid part: the one inside the rim does unless it reaches out.
    private var drawsSolid: Bool { style.reachesOut == outside }

    private func quietStrip(_ edge: PadEdge, _ piece: PadShapes.Piece) -> some View {
        let target = settings[edge]
        let isOn = settings.enabled && target != .off
        let level = isOn && slide?.edge == edge ? slide?.level : nil
        let marked = isMarked(.edge(edge))
        let lit = marked || level != nil

        return ZStack {
            if isOn {
                if !outside { edgeWash(edge, piece, lit: lit, level: level) }
                if drawsSolid { solid(piece, marked: marked, level: level, along: edge) }
                if !outside { quietGlyph(target.symbol, piece, lit: lit) }
            } else if showsInactiveZones, drawsSolid {
                ghost(piece, marked: marked)
            }
        }
        .animation(Theme.Motion.quick, value: marked)
    }

    private func quietKey(_ corner: PadCorner, _ piece: PadShapes.Piece, _ look: CornerLight.Look) -> some View {
        let action = settings[corner]
        let isOn = settings.enabled && action != .none
        let marked = isMarked(.corner(corner))

        return ZStack {
            if isOn {
                // What the corner shows at rest makes way for the light of a tap, which lies under it.
                if !outside { cornerWash(corner, piece, lit: marked).opacity(1 - look.strength) }
                if drawsSolid, !isWash { solid(piece, marked: marked, level: nil, along: nil) }
                if !outside { quietGlyph(action.symbol, piece, lit: marked, bloom: look.icon) }
            } else if showsInactiveZones, drawsSolid {
                ghost(piece, marked: marked)
            }
        }
        .animation(Theme.Motion.quick, value: marked)
    }

    /// The part on the rim: grey, or the accent while marked, filled to the level while in use. In `tabs` it is the
    /// pad's own surface and hairline, grown out past the rim.
    @ViewBuilder private func solid(_ piece: PadShapes.Piece, marked: Bool, level: Double?, along edge: PadEdge?) -> some View {
        if style.shines {
            // Light is not filled like a bar. Ridges in it shine as it does, and plain light has nothing solid at all.
            if style == .glowKnurl {
                piece.outline.fill(level.map { Theme.Palette.accent.opacity(min(1, shine($0) + 0.25)) }
                    ?? (marked ? Theme.Palette.accent : quiet))
            }
        } else {
            if style == .tabs {
                piece.outline.fill(Theme.Palette.background)
                piece.outline.fill(marked ? Theme.Palette.accent : Theme.Palette.surfaceRaised)
            } else if !isWash || marked || level != nil {
                piece.outline.fill(marked ? Theme.Palette.accent : quiet)
            }
            if let level, let edge {
                filled(piece.outline.boundingRect, to: level, along: edge).fill(Theme.Palette.accent).clipShape(piece.outline)
            }
            if style == .tabs {
                piece.outline.inline(marked ? Theme.Palette.accent : Theme.Palette.hairline, width: 1).mask(pastRim)
            }
        }
    }

    /// A zone that is off, faint enough to leave the pad quiet. An ear that is off is not there until it is marked.
    @ViewBuilder private func ghost(_ piece: PadShapes.Piece, marked: Bool) -> some View {
        let dashed = piece.outline.inline(Theme.Palette.textTertiary.opacity(marked ? 1 : 0.35), width: 1, dash: dashes)
        if style == .bezelKnurl || style == .glowKnurl {
            // Teeth and ridges are too fine to outline in dashes: they stay, barely there.
            piece.outline.fill(Theme.Palette.textPrimary.opacity(marked ? 0.22 : 0.07))
        } else if style != .tabs {
            dashed
        } else if marked {
            dashed.mask(pastRim)
        }
    }

    /// Everything past the pad's hairline, where `tabs` draws its ears' outline.
    private var pastRim: some View {
        var path = Path(CGRect(origin: .zero, size: size).insetBy(dx: -50, dy: -50))
        path.addPath(Path(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1),
                          cornerRadius: TrackpadView.rimRadiusMM * scale - 1, style: .continuous))
        return path.fill(style: FillStyle(eoFill: true))
    }

    /// `bloom` takes the icon from its own colour through the accent (1) to white (2).
    private func quietGlyph(_ symbol: String, _ piece: PadShapes.Piece, lit: Bool, bloom: Double = 0) -> some View {
        let frame = piece.glyphFrame(SymbolInk.size(of: symbol, at: piece.glyphSize))
        var colour = lit ? Theme.Palette.accent : Theme.Palette.textSecondary
        if bloom > 0 {
            colour = colour.mixed(with: Theme.Palette.accent, by: min(1, bloom), in: environment)
                .mixed(with: Theme.Palette.onAccent, by: max(0, bloom - 1), in: environment)
        }
        // As text: drawn as an image, a glyph that stands alone can lose its colour in an offscreen snapshot.
        return Text(Image(systemName: symbol))
            .font(.system(size: piece.glyphSize, weight: .semibold))
            .foregroundStyle(colour)
            // A symbol sits a little below the middle of its line of text.
            .position(x: frame.midX, y: frame.midY - 0.024 * piece.glyphSize)
    }

    /// How deep a strip reaches: a wash from the rim, or the tray it lies in.
    @ViewBuilder private func edgeWash(_ edge: PadEdge, _ piece: PadShapes.Piece, lit: Bool, level: Double?) -> some View {
        let depth = settings.edgeWidthMM * scale
        switch style {
        case .glow, .glowKnurl:
            // While a strip is slid its light is the gauge: dim and close to the rim at nothing, bright and wide at everything.
            let colour = level.map { Theme.Palette.accent.opacity(shine($0)) } ?? light(lit)
            piece.area.fill(fromRim(edge, depth: depth, colour, hot: level.map { 1.4 + 3.2 * $0 } ?? 2.2))
                .mask(alongEdge(edge, piece))
        case .tray:
            tray(piece, lit: lit)
        default:
            if lit {
                piece.area.fill(fromRim(edge, depth: depth, Theme.Palette.accent.opacity(0.16))).mask(alongEdge(edge, piece))
            }
        }
    }

    @ViewBuilder private func cornerWash(_ corner: PadCorner, _ piece: PadShapes.Piece, lit: Bool) -> some View {
        let reach = settings.cornerSizeMM * scale
        switch style {
        case .glow, .glowKnurl:
            piece.area.fill(fromCorner(corner, radius: reach, light(lit)))
        case .tray:
            tray(piece, lit: lit)
        default:
            if lit { piece.area.fill(fromCorner(corner, radius: reach * 1.2, Theme.Palette.accent.opacity(0.12))) }
        }
    }

    /// `glow`'s light: a faint grey at rest, the accent while marked.
    private func light(_ lit: Bool) -> Color {
        lit ? Theme.Palette.accent.opacity(0.4) : Theme.Palette.textPrimary.opacity(0.11)
    }

    /// How strongly a strip of light shines at a level. Never dark: a finger is on it.
    private func shine(_ level: Double) -> Double { 0.25 + 0.7 * min(1, max(0, level)) }

    /// A tray's wall, with a little shade inside it; the floor is tinted only while the tray is in use or marked.
    @ViewBuilder private func tray(_ piece: PadShapes.Piece, lit: Bool) -> some View {
        if lit { piece.area.fill(Theme.Palette.accent.opacity(0.1)) }
        piece.area.inline((lit ? Theme.Palette.accent : Theme.Palette.textPrimary).opacity(0.05), width: 3)
        piece.area.inline(lit ? Theme.Palette.accent : Theme.Palette.textPrimary.opacity(0.16), width: 1)
    }

    /// Light from a rim, as three bells: a bright line on the rim itself, a halo `hot` millimetres wide whatever the
    /// zone's size, and a faint one that reaches as far as `depth`. Bells, not ramps: a ramp's end shows as a line.
    private func falloff(_ color: Color, depth: CGFloat, hot: CGFloat = 2.2) -> Gradient {
        let line = 0.45 * scale, halo = hot * scale / 2, reach = max(1, depth) / 2.5
        func bell(_ d: CGFloat, _ width: CGFloat) -> CGFloat { exp(-d * d / (2 * width * width)) }
        let last = 18
        return Gradient(stops: (0...last).map { step in
            // Closer together near the rim, where the light changes fastest.
            let along = pow(CGFloat(step) / CGFloat(last), 2), d = along * depth
            let strength = 0.45 * bell(d, line) + 0.4 * bell(d, halo) + 0.15 * bell(d, reach)
            return .init(color: color.opacity(step == last ? 0 : strength), location: along)
        })
    }

    /// A wash that fades from an edge's rim to `depth` inside it.
    private func fromRim(_ edge: PadEdge, depth: CGFloat, _ color: Color, hot: CGFloat = 2.2) -> LinearGradient {
        let x = depth / size.width, y = depth / size.height
        let (start, end): (UnitPoint, UnitPoint) = switch edge {
        case .top: (.top, UnitPoint(x: 0.5, y: y))
        case .bottom: (.bottom, UnitPoint(x: 0.5, y: 1 - y))
        case .left: (.leading, UnitPoint(x: x, y: 0.5))
        case .right: (.trailing, UnitPoint(x: 1 - x, y: 0.5))
        }
        return LinearGradient(gradient: falloff(color, depth: depth, hot: hot), startPoint: start, endPoint: end)
    }

    private func fromCorner(_ corner: PadCorner, radius: CGFloat, _ color: Color) -> RadialGradient {
        // From the rim's curve, which passes the pad's corner this far off.
        let rim = 0.45 * TrackpadView.rimRadiusMM * scale
        return RadialGradient(gradient: falloff(color, depth: radius - rim), center: corner.point, startRadius: rim, endRadius: radius)
    }

    /// Fades a strip in at one end and out at the other.
    private func alongEdge(_ edge: PadEdge, _ piece: PadShapes.Piece) -> LinearGradient {
        let frame = piece.area.boundingRect
        let length = edge.isVertical ? frame.height : frame.width
        let ease = min(0.5, 7 * scale / max(1, length))
        // Eased in and out, not ramped, for the same reason as the light itself.
        let rise: [(at: CGFloat, strength: CGFloat)] = [(0, 0), (0.2, 0.1), (0.4, 0.35), (0.6, 0.65), (0.8, 0.9), (1, 1)]
        let stops = rise.map { Gradient.Stop(color: .black.opacity($0.strength), location: ease * $0.at) }
            + rise.reversed().map { Gradient.Stop(color: .black.opacity($0.strength), location: 1 - ease * $0.at) }
        let (start, end) = edge.isVertical
            ? (UnitPoint(x: 0.5, y: frame.minY / size.height), UnitPoint(x: 0.5, y: frame.maxY / size.height))
            : (UnitPoint(x: frame.minX / size.width, y: 0.5), UnitPoint(x: frame.maxX / size.width, y: 0.5))
        return LinearGradient(stops: stops, startPoint: start, endPoint: end)
    }
}

/// The light of a corner that was tapped: the website's, in the size the corner has here. It lies on the pad's
/// surface, under everything else that is drawn there, and the surface keeps it inside the rim. On the website part
/// of a bloom falls past the rim.
struct CornerGlow: View {
    var corner: PadCorner
    /// The corner's side, in points.
    var side: CGFloat
    /// The pad's size.
    var size: CGSize
    var look: CornerLight.Look

    var body: some View {
        if look.strength > 0 {
            let accent = Theme.Palette.accent
            // Full in the pad's corner, and out at 1.7 times the corner's side.
            Rectangle()
                .fill(RadialGradient(stops: [.init(color: accent, location: 0), .init(color: accent.opacity(0.45), location: 0.43),
                                             .init(color: accent.opacity(0), location: 1)],
                                     center: corner.point, startRadius: 0, endRadius: 1.7 * side * look.size))
                .opacity(look.strength)
            // Around the tip. A blurred disc on the website, and here the bell such a disc blurs to: an offscreen
            // picture draws no blur, and a gradient costs less. `reach` is three times the bell's width.
            let reach = 0.78 * side, inward = 0.18 * side
            Circle()
                .fill(RadialGradient(stops: stride(from: 0, through: 1, by: 0.125).map {
                    .init(color: accent.opacity(0.59 * exp(-4.5 * $0 * $0)), location: $0)
                }, center: .center, startRadius: 0, endRadius: reach))
                .frame(width: 2 * reach, height: 2 * reach)
                .opacity(look.flare)
                .position(x: abs(corner.point.x * size.width - inward), y: abs(corner.point.y * size.height - inward))
        }
    }
}

private extension PadCorner {
    /// Where on the drawing the corner is.
    var point: UnitPoint {
        switch self {
        case .topLeft: .topLeading
        case .topRight: .topTrailing
        case .bottomLeft: .bottomLeading
        case .bottomRight: .bottomTrailing
        }
    }
}

private extension Color {
    /// The colour part of the way to another one.
    func mixed(with other: Color, by amount: Double, in environment: EnvironmentValues) -> Color {
        let a = resolve(in: environment), b = other.resolve(in: environment), t = Float(amount)
        return Color(Color.Resolved(red: a.red + (b.red - a.red) * t, green: a.green + (b.green - a.green) * t,
                                    blue: a.blue + (b.blue - a.blue) * t, opacity: a.opacity + (b.opacity - a.opacity) * t))
    }
}
