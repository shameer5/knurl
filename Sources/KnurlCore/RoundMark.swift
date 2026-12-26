import Foundation

/// Which circle of an app's icon the meter shows for a player while an edge scrubs.
///
/// Since macOS 26 every icon stands on a tile. A disc that stands alone in the middle of a plain tile is the sign people
/// know the app by, and the tile around it is cut away: Spotify's green disc, without its black. Every other icon keeps
/// its tile, cut round. A sign that is no disc would lose a part, and one drawn for its tile's colour could not be read
/// on the meter, which is light where it is filled and dark where it is not.
///
/// The numbers were set on the icons of eight apps, drawn 256 pixels wide on a MacBook Air (13-inch, M4) with
/// macOS 26.5.2: Spotify, Music, TV, QuickTime Player, Safari, Chrome, Arc and Dia. Every tile was 206 pixels wide.
/// Spotify, Safari and Chrome came out as their disc and the other five as their tile. What was measured there:
/// - The lighter rim of a tile reached four pixels in. So a tile is cut at 0.96 of its half width, and its colour is
///   read further in, at 0.92, where every one of the eight was drawn in all ninety points.
/// - On that circle a plain tile strayed from its own colour by 39 of 255 at most, which was Music's, a shaded one.
///   The nearest a disc came to its tile's colour was 102, Safari's. The 40 lies between, just above the first: a tile
///   that is shaded more than Music's does not count as plain, and is kept.
/// - A disc was whole one and a half pixels further in than where it was first met (Spotify's), two and a half
///   (Safari's) and three (Chrome's, which has a shadow). Hence three.
/// - One pixel inside the whole disc nothing of the tile was left, in any of the three.
/// Chosen and not measured: that 86 of the ninety points make a whole circle, that two points may differ before
/// something counts as met, that no disc is looked for under 0.3 of the half width, and the sixteen pixels under which
/// nothing is. No icon of a free shape was on that Mac: the tests draw one.
public struct RoundMark: Equatable, Sendable {
    /// The middle and the radius, in pixels from the picture's first column and its first row.
    public let x: Double, y: Double, radius: Double

    /// How much of its half width a tile keeps when it is cut round: just inside the rim, which macOS draws lighter.
    public static let insideTile = 0.96

    /// `pixels` is the icon row by row, four bytes to a pixel with the alpha last. nil if it stands on no tile, as an
    /// icon of a free shape did before macOS 26: nothing is cut away from that one.
    public init?(in pixels: [UInt8], width: Int, height: Int) {
        // Divided, where a size that is far too large would overflow if it were multiplied.
        guard width > 0, height > 0, pixels.count / 4 / width >= height else { return nil }
        func isDrawn(_ x: Int, _ y: Int) -> Bool { pixels[(y * width + x) * 4 + 3] >= 128 }
        var (left, right, top, bottom) = (width, -1, height, -1)
        for y in 0..<height {
            for x in 0..<width where isDrawn(x, y) {
                (left, right, top, bottom) = (min(left, x), max(right, x), min(top, y), max(bottom, y))
            }
        }
        guard right >= left else { return nil }
        let half = Double(max(right - left, bottom - top) + 1) / 2
        // Under sixteen pixels across there is too little to tell a disc from its tile, and the pixel that is taken off
        // a disc's edge could be all of it.
        guard half >= 8 else { return nil }
        let (middleX, middleY) = (Double(left + right + 1) / 2, Double(top + bottom + 1) / 2)

        /// The colours on a circle around the middle, one every four degrees. nil where nothing is drawn.
        func circle(_ radius: Double) -> [[Int]?] {
            (0..<90).map { step in
                let angle = Double(step) * .pi / 45
                let (x, y) = (Int((middleX + radius * cos(angle)).rounded(.down)), Int((middleY + radius * sin(angle)).rounded(.down)))
                guard (0..<width).contains(x), (0..<height).contains(y), isDrawn(x, y) else { return nil }
                let first = (y * width + x) * 4
                return [Int(pixels[first]), Int(pixels[first + 1]), Int(pixels[first + 2])]
            }
        }

        // A tile is drawn all the way round just inside its rim. A cone or a letter is not.
        let rim = half * 0.92
        let onRim = circle(rim).compactMap { $0 }
        guard onRim.count >= 86 else { return nil }
        // What is drawn need not be square, and the circle is to stay inside it.
        let tile = RoundMark(x: middleX, y: middleY, radius: min(half * Self.insideTile, Double(min(right - left, bottom - top) + 1) / 2))
        let colour = (0..<3).map { channel in onRim.map { $0[channel] }.sorted()[onRim.count / 2] }
        func isTile(_ other: [Int]) -> Bool { zip(other, colour).allSatisfy { abs($0 - $1) <= 40 } }
        // A tile is plain where its rim has one colour all the way round. Where more than two points differ, the sign
        // reaches the rim or the tile has more colours than one, and the icon keeps its tile.
        // ponytail: a disc on a tile of more than one colour is not looked for. Compare each circle with the tile at
        // the same angle if an icon like that ever turns up.
        guard onRim.filter({ !isTile($0) }).count <= 2 else { self = tile; return }

        // Inwards from the rim. The first thing met has to be a disc around the middle: within three pixels, which is
        // what a soft edge or a shadow takes, the circle is no longer tile anywhere. Anything else met first would be
        // cut off.
        // ponytail: three things are not seen and go with the tile. What stands in a corner of the tile, outside the
        // circle that fits in it. What is thinner than the points are apart, one every four degrees with two let
        // through: a line from the disc to the rim, or a dot. And what reaches no more than three pixels past the
        // disc. Look at every pixel outside the disc if an icon ever keeps something there.
        var met: Double?
        for radius in stride(from: rim, through: half * 0.3, by: -0.5) {
            let sign = circle(radius).filter { $0.map { !isTile($0) } ?? false }.count
            if sign >= 86 {
                // A pixel further in, so that none of the edge's mix with the tile comes along.
                self.init(x: middleX, y: middleY, radius: radius - 1)
                return
            }
            if sign > 2, met == nil { met = radius }
            if let met, met - radius > 3 { break }
        }
        self = tile
    }

    private init(x: Double, y: Double, radius: Double) {
        self.x = x
        self.y = y
        self.radius = radius
    }
}
