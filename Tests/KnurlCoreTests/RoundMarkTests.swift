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
}
