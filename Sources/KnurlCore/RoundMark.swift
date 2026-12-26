import Foundation

/// Which circle of an app's icon the meter shows for a player while an edge scrubs.
///
/// Since macOS 26 every icon stands on a tile. A disc that stands alone in the middle of a plain tile is the sign people
/// know the app by, and the tile around it is cut away: Spotify's green disc, without its black. Every other icon keeps
/// its tile, cut round. A sign that is no disc would lose a part, and one drawn for its tile's colour could not be read
/// on the meter, which is light where it is filled and dark where it is not.
public struct RoundMark: Equatable, Sendable {
    /// The middle and the radius, in pixels from the picture's first column and its first row.
    public let x: Double, y: Double, radius: Double

    /// How much of its half width a tile keeps when it is cut round: just inside the rim, which macOS draws lighter.
    public static let insideTile = 0.96

    /// `pixels` is the icon row by row, four bytes to a pixel with the alpha last. nil if it stands on no tile, as an
    /// icon of a free shape did before macOS 26: nothing is cut away from that one.
    public init?(in pixels: [UInt8], width: Int, height: Int) {
        guard width > 0, height > 0, pixels.count >= width * height * 4 else { return nil }
        func isDrawn(_ x: Int, _ y: Int) -> Bool { pixels[(y * width + x) * 4 + 3] >= 128 }
        var (left, right, top, bottom) = (width, -1, height, -1)
        for y in 0..<height {
            for x in 0..<width where isDrawn(x, y) {
                (left, right, top, bottom) = (min(left, x), max(right, x), min(top, y), max(bottom, y))
            }
        }
        guard right >= left else { return nil }
        let half = Double(max(right - left, bottom - top) + 1) / 2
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
        let tile = RoundMark(x: middleX, y: middleY, radius: half * Self.insideTile)
        let colour = (0..<3).map { channel in onRim.map { $0[channel] }.sorted()[onRim.count / 2] }
        func isTile(_ other: [Int]) -> Bool { zip(other, colour).allSatisfy { abs($0 - $1) <= 40 } }
        // ponytail: a disc on a tile of more than one colour is not looked for, and such an icon keeps its tile. Compare
        // each circle with the tile at the same angle if an icon like that ever turns up.
        guard onRim.filter(isTile).count >= 81 else { self = tile; return }

        // Inwards from the rim. The first thing met has to be a disc around the middle: within three pixels, which is
        // what a soft edge takes, the circle is no longer tile anywhere. Anything else met first would be cut off.
        // ponytail: what stands in a corner of the tile, outside the circle that fits in it, is not seen and goes with
        // the tile. Look at every pixel outside the disc if an icon ever keeps something there.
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
