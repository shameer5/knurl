import Foundation
import Testing
@testable import KnurlCore

private typealias Colour = (UInt8, UInt8, UInt8)

private let black: Colour = (0, 0, 0), white: Colour = (255, 255, 255), green: Colour = (30, 215, 96), blue: Colour = (20, 120, 250)

/// A picture of 128 by 128 pixels, row by row, four bytes to a pixel with the alpha last. `colour` says what stands at
/// the middle of a pixel, and nil is nothing drawn.
private func picture(_ colour: (Double, Double) -> Colour?) -> [UInt8] {
    var pixels = [UInt8](repeating: 0, count: 128 * 128 * 4)
    for y in 0..<128 {
        for x in 0..<128 {
            guard let (red, green, blue) = colour(Double(x) + 0.5, Double(y) + 0.5) else { continue }
            pixels.replaceSubrange((y * 128 + x) * 4..<(y * 128 + x) * 4 + 4, with: [red, green, blue, 255])
        }
    }
    return pixels
}

/// The tile that macOS 26 stands every icon on: 102 pixels wide in the middle of the picture, with round corners.
private func onTile(_ x: Double, _ y: Double) -> Bool {
    let (acrossX, acrossY) = (abs(x - 64), abs(y - 64))
    guard acrossX <= 51, acrossY <= 51 else { return false }
    return hypot(max(acrossX - 28, 0), max(acrossY - 28, 0)) <= 23
}

private func inDisc(_ x: Double, _ y: Double, _ radius: Double, around middle: (Double, Double) = (64, 64)) -> Bool {
    hypot(x - middle.0, y - middle.1) <= radius
}

private func mark(of icon: [UInt8]) -> RoundMark? { RoundMark(in: icon, width: 128, height: 128) }

/// The tile itself, cut round just inside its rim.
private func isTheTile(_ mark: RoundMark) -> Bool {
    abs(mark.x - 64) <= 0.5 && abs(mark.y - 64) <= 0.5 && (47...51).contains(mark.radius)
}

@Suite struct TheRoundMarkOfAnIcon {
    /// Spotify's: a green disc alone on a black tile. The disc is the mark, and none of the black comes with it.
    @Test func aDiscAloneOnAPlainTileIsTheMark() throws {
        let found = try #require(mark(of: picture { x, y in inDisc(x, y, 38) ? green : onTile(x, y) ? black : nil }))
        #expect(abs(found.x - 64) <= 0.5 && abs(found.y - 64) <= 0.5)
        #expect((35...38).contains(found.radius))
    }

    /// The waves across that disc are black like the tile. They lie inside it and do not hide where it ends.
    @Test func whatIsInsideTheDiscInTheTilesColourDoesNotHideIt() throws {
        let found = try #require(mark(of: picture { x, y in
            let wave = abs(y - 64) < 4 && abs(x - 64) < 22 || abs(y - 50) < 4 && abs(x - 64) < 26
            return inDisc(x, y, 38) && !wave ? green : onTile(x, y) ? black : nil
        }))
        #expect((35...38).contains(found.radius))
    }

    /// QuickTime Player's: a ring with a tail that reaches past it. Cut at the ring it would lose the tail.
    @Test func aDiscWithATailKeepsItsTile() throws {
        let found = try #require(mark(of: picture { x, y in
            let tail = abs((x - 64) - (y - 64)) < 7 && x > 64 && x < 100
            return inDisc(x, y, 34) || tail ? blue : onTile(x, y) ? white : nil
        }))
        #expect(isTheTile(found))
    }

    /// Music's: a note on a tile that runs from one red to another.
    @Test func aSignThatIsNoDiscKeepsItsTile() throws {
        let found = try #require(mark(of: picture { x, y in
            guard onTile(x, y) else { return nil }
            let note = abs(x - 70) < 5 && abs(y - 60) < 22 || inDisc(x, y, 9, around: (62, 82))
            return note ? white : (250, UInt8(40 + (y - 13) * 0.9), UInt8(60 + (y - 13) * 0.5))
        }))
        #expect(isTheTile(found))
    }

    /// TV's: small light letters on a plain dark tile.
    @Test func smallSignsOnAPlainTileKeepIt() throws {
        let found = try #require(mark(of: picture { x, y in
            guard onTile(x, y) else { return nil }
            let letters = abs(y - 64) < 10 && (abs(x - 45) < 9 || abs(x - 72) < 4 || abs(x - 88) < 6)
            return letters ? white : (20, 20, 22)
        }))
        #expect(isTheTile(found))
    }

    /// The same green disc, off the middle of its tile. That is not the sign this looks for.
    @Test func aDiscOffTheMiddleKeepsItsTile() throws {
        let found = try #require(mark(of: picture { x, y in inDisc(x, y, 30, around: (74, 64)) ? green : onTile(x, y) ? black : nil }))
        #expect(isTheTile(found))
    }

    /// A second thing on the tile beside the disc: cut at the disc it would be lost.
    @Test func aDiscWithSomethingBesideItKeepsItsTile() throws {
        let found = try #require(mark(of: picture { x, y in
            inDisc(x, y, 30) || inDisc(x, y, 5, around: (95, 38)) ? green : onTile(x, y) ? black : nil
        }))
        #expect(isTheTile(found))
    }

    /// Only the circle that fits in the tile is looked at. What stands in a corner outside it is not seen, and goes.
    @Test func whatStandsInACornerOfTheTileIsNotSeen() throws {
        let found = try #require(mark(of: picture { x, y in
            inDisc(x, y, 30) || inDisc(x, y, 5, around: (104, 30)) ? green : onTile(x, y) ? black : nil
        }))
        #expect((27...30).contains(found.radius))
    }

    /// A disc that is the whole icon, as Spotify's was before macOS 26, is cut just inside its rim.
    @Test func aDiscThatIsTheWholeIconIsCutJustInsideItsRim() throws {
        let found = try #require(mark(of: picture { x, y in inDisc(x, y, 51) ? green : nil }))
        #expect(isTheTile(found))
    }

    /// Before macOS 26 an icon could have any shape, like VLC's cone. One that stands on no tile has nothing to cut away.
    @Test func anIconOfAFreeShapeHasNoMark() {
        #expect(mark(of: picture { x, y in y > 20 && y < 110 && abs(x - 64) < (y - 20) * 0.45 ? (255, 140, 0) : nil }) == nil)
    }

    @Test func nothingDrawnHasNoMark() {
        #expect(mark(of: picture { _, _ in nil }) == nil)
        #expect(RoundMark(in: [], width: 0, height: 0) == nil)
        // Fewer bytes than the size asks for.
        #expect(RoundMark(in: [0, 0, 0, 255], width: 2, height: 2) == nil)
    }

    /// The tile need not fill the picture or stand in its middle: the mark is counted from where the tile is.
    @Test func theMarkIsFoundWhereverTheTileStands() throws {
        let found = try #require(mark(of: picture { x, y in
            inDisc(x, y, 20, around: (40, 50)) ? green : abs(x - 40) <= 30 && abs(y - 50) <= 30 ? black : nil
        }))
        #expect(abs(found.x - 40) <= 0.5 && abs(found.y - 50) <= 0.5 && (17...20).contains(found.radius))
    }

    /// A tile is cut inside its rim, which macOS draws lighter, and no further in than that takes.
    @Test func aTileIsCutInsideItsRimAndNoFurther() throws {
        let found = try #require(mark(of: picture { x, y in onTile(x, y) ? black : nil }))
        #expect(found.radius < 51 - 1 && found.radius > 51 * 0.94)
    }

    /// A drawn edge is soft: over two pixels here the disc turns into its tile. The disc is still found, and what is
    /// shown of it has none of the mix in it.
    @Test func aDiscWithASoftEdgeIsFoundWithNoneOfItsEdge() throws {
        func share(_ x: Double, _ y: Double) -> Double { min(max((37 - hypot(x - 64, y - 64)) / 2, 0), 1) }
        let found = try #require(mark(of: picture { x, y in
            guard onTile(x, y) else { return nil }
            let disc = share(x, y)
            return (UInt8(30 * disc), UInt8(215 * disc), UInt8(96 * disc))
        }))
        #expect((33...36).contains(found.radius))
        var mixed = 0
        for row in 0..<128 {
            for column in 0..<128 {
                let (x, y) = (Double(column) + 0.5, Double(row) + 0.5)
                if hypot(x - found.x, y - found.y) <= found.radius, share(x, y) < 0.75 { mixed += 1 }
            }
        }
        #expect(mixed == 0)
    }

    /// Chrome's: a disc with a shadow under it. The shadow is met two and a half pixels before the disc is whole, and
    /// the disc is still the mark.
    @Test func aDiscWithAShadowUnderItIsTheMark() throws {
        let found = try #require(mark(of: picture { x, y in
            let far = hypot(x - 64, y - 64)
            if far <= 36 { return green }
            guard onTile(x, y) else { return nil }
            return far <= 38.5 && y > 64 ? (60, 60, 60) : black
        }))
        #expect((33...36).contains(found.radius))
    }

    /// A tile whose colour goes round like a colour wheel has no colour of its own to tell a disc from, and stays a tile.
    @Test func aTileOfManyColoursIsCutAsATile() throws {
        let found = try #require(mark(of: picture { x, y in
            guard onTile(x, y) else { return nil }
            let turn = atan2(y - 64, x - 64)
            func part(_ shift: Double) -> UInt8 { UInt8(127.5 + 127.5 * cos(turn + shift)) }
            return (part(0), part(2 * .pi / 3), part(4 * .pi / 3))
        }))
        #expect(isTheTile(found))
    }

    /// A disc nearly as wide as its tile, with a tail that reaches the tile's rim. Cut at the disc it would lose the tail.
    @Test func aWideDiscWithATailToTheRimKeepsItsTile() throws {
        let found = try #require(mark(of: picture { x, y in
            let tail = x > 64 && abs(y - 64) < 7
            return inDisc(x, y, 45.5) || tail && onTile(x, y) ? green : onTile(x, y) ? black : nil
        }))
        #expect(isTheTile(found))
    }

    /// A disc need not be large to be the sign: one that is four tenths as wide as its tile.
    @Test func aSmallDiscOnAPlainTileIsTheMark() throws {
        let found = try #require(mark(of: picture { x, y in inDisc(x, y, 20) ? green : onTile(x, y) ? black : nil }))
        #expect((17...20).contains(found.radius))
    }

    /// A dot in the middle of a tile, a fifth as wide as the tile, is not looked for.
    @Test func aDotInTheMiddleKeepsItsTile() throws {
        let found = try #require(mark(of: picture { x, y in inDisc(x, y, 10) ? green : onTile(x, y) ? black : nil }))
        #expect(isTheTile(found))
    }

    /// A tile with a small nick in its rim is still a tile.
    @Test func aTileWithANickInItsRimIsStillATile() throws {
        let found = try #require(mark(of: picture { x, y in
            onTile(x, y) && !(x > 104 && abs(y - 64) < 4.5) ? black : nil
        }))
        #expect(isTheTile(found))
    }

    /// A disc with a small notch in its edge is still the mark, notch and all.
    @Test func aDiscWithANotchInItsEdgeIsTheMark() throws {
        let found = try #require(mark(of: picture { x, y in
            inDisc(x, y, 38) && !(x > 94 && abs(y - 64) < 4.5) ? green : onTile(x, y) ? black : nil
        }))
        #expect((35...38).contains(found.radius))
    }

    /// macOS draws the rim of a tile lighter than the tile. The rim is not taken for the tile's colour, and the tile
    /// is not taken for a disc on it.
    @Test func theLighterRimOfATileIsNotItsColour() throws {
        let found = try #require(mark(of: picture { x, y in
            guard onTile(x, y) else { return nil }
            if inDisc(x, y, 30) { return green }
            let (acrossX, acrossY) = (abs(x - 64), abs(y - 64))
            let inside = acrossX <= 49 && acrossY <= 49 && hypot(max(acrossX - 28, 0), max(acrossY - 28, 0)) <= 21
            return inside ? black : (110, 110, 110)
        }))
        #expect((27...30).contains(found.radius))
    }

    /// A disc may be nearly as wide as its tile: Arc's sign begins at 0.84 of the half width.
    @Test func aDiscNearlyAsWideAsItsTileIsTheMark() throws {
        let found = try #require(mark(of: picture { x, y in inDisc(x, y, 44) ? green : onTile(x, y) ? black : nil }))
        #expect((41...44).contains(found.radius))
    }

    /// A piece of something three pixels outside the disc: cut at the disc it would be lost, so the tile stays.
    @Test func whatStandsJustOutsideTheDiscKeepsTheTile() throws {
        let found = try #require(mark(of: picture { x, y in
            let far = hypot(x - 64, y - 64), piece = far > 33 && far < 36 && x > 64 && abs(y - 64) < 12
            return inDisc(x, y, 30) || piece ? green : onTile(x, y) ? black : nil
        }))
        #expect(isTheTile(found))
    }

    /// A tile that is shaded from top to bottom, as many are, still counts as plain.
    @Test func aDiscOnAShadedTileIsTheMark() throws {
        let found = try #require(mark(of: picture { x, y in
            let shade = UInt8(60 + (y - 64) * 0.55)
            return inDisc(x, y, 38) ? green : onTile(x, y) ? (shade, shade, shade) : nil
        }))
        #expect((35...38).contains(found.radius))
    }

    /// A disc need not be far from its tile's colour to be seen: a dark grey one on black.
    @Test func aDiscNotFarFromItsTilesColourIsTheMark() throws {
        let found = try #require(mark(of: picture { x, y in inDisc(x, y, 38) ? (80, 80, 80) : onTile(x, y) ? (20, 20, 20) : nil }))
        #expect((35...38).contains(found.radius))
    }

    /// A round shape with a piece out of it is drawn most of the way round and is still no tile.
    @Test func aShapeWithAPieceMissingIsNoTile() {
        #expect(mark(of: picture { x, y in
            let angle = atan2(y - 64, x - 64) * 180 / .pi
            return inDisc(x, y, 51) && !(angle > -80 && angle < -10) ? green : nil
        }) == nil)
    }

    /// A disc with a quarter of it missing is no disc, and cut round it would show a hole.
    @Test func aDiscWithAPieceMissingKeepsItsTile() throws {
        let found = try #require(mark(of: picture { x, y in
            inDisc(x, y, 38) && !(x > 64 && y > 64) ? green : onTile(x, y) ? black : nil
        }))
        #expect(isTheTile(found))
    }

    /// A disc on a tile of two colours is not looked for: the tile's other colour is met first.
    @Test func aDiscOnATileOfTwoColoursKeepsItsTile() throws {
        let found = try #require(mark(of: picture { x, y in
            inDisc(x, y, 30) ? green : onTile(x, y) ? (x < 64 ? (20, 20, 20) : (200, 200, 200)) : nil
        }))
        #expect(isTheTile(found))
    }

    /// The circles are looked at every four degrees, and up to two points of a circle may differ. So a line from the
    /// disc to the rim that is thinner than that is not seen, and goes.
    @Test func aThinLineBesideTheDiscIsNotSeen() throws {
        let found = try #require(mark(of: picture { x, y in
            inDisc(x, y, 30) || x > 64 && x < 112 && abs(y - 64) < 1.5 ? green : onTile(x, y) ? black : nil
        }))
        #expect((27...30).contains(found.radius))
    }

    /// Under sixteen pixels across there is too little to tell a disc from its tile.
    @Test func aSpeckHasNoMark() {
        #expect(mark(of: picture { x, y in
            abs(x - 40) < 2 && abs(y - 50) < 2 ? (abs(x - 40) < 1 && abs(y - 50) < 1 ? white : black) : nil
        }) == nil)
        #expect(mark(of: picture { x, y in abs(x - 40) < 6 && abs(y - 50) < 6 ? black : nil }) == nil)
    }

    /// A size whose bytes cannot be counted in a whole number is no picture, and no reason to stop.
    @Test func aSizeTooLargeToCountHasNoMark() {
        #expect(RoundMark(in: [], width: .max, height: .max) == nil)
        #expect(RoundMark(in: [0, 0, 0, 255], width: .max / 2, height: 4) == nil)
    }

    /// What is drawn need not be square. The circle that is cut stays inside it.
    @Test func theCircleOfATileThatIsNotSquareStaysInsideIt() throws {
        let found = try #require(mark(of: picture { _, y in y < 120 ? black : nil }))
        #expect(found.y - found.radius >= 0 && found.y + found.radius <= 120)
        #expect(found.x - found.radius >= 0 && found.x + found.radius <= 128)
    }
}
