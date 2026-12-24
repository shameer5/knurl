#if DEBUG
import KnurlCore
import SwiftUI

/// Sheets for choosing a style for the trackpad drawing. Every picture on them is a `TrackpadView` at the width
/// Settings shows it, so what is chosen is what ships.
///
///     Knurl --snapshot <dir> pad-sheet pad-extremes pad-muted --both
///
/// `pad-sheet` has a row for each of the first styles and a column for each state. `pad-extremes` has them with
/// all zones on, at the ends of both size sliders. `pad-muted` has the muted styles, with `ring` and `fan` to
/// compare, at the ends of both sliders and with an edge wider than its corner; `pad-muted-use` has them in use,
/// small and large, with zones off and with one marked; `pad-muted-detail` has each muted style at twice the width,
/// at the smallest sizes and at large ones. `pad-pick`, `pad-pick-levels` and `pad-pick-detail` have only the four
/// taken further: at rest, with a slide at three levels, and at twice the width. `pad-corner` follows the light of a
/// double tap from moment to moment, with and without Reduce Motion, and `pad-corner-detail` shows it close.
enum PadStyleSheet {
    /// The drawing's width in Settings, and the room left around it for its shadow.
    private static let padWidth: CGFloat = 292, margin: CGFloat = 24
    private static let labelWidth: CGFloat = 104, headerHeight: CGFloat = 36
    private static func cell(_ width: CGFloat) -> CGSize {
        let geometry = PadGeometry.fallback
        return CGSize(width: width + 2 * margin, height: width * geometry.heightMM / geometry.widthMM + 2 * margin)
    }

    /// What one picture shows: the settings, and what is happening on the pad.
    private struct Scene {
        var title: String
        var settings = KnurlSettings()
        var slide: TouchFeed.Slide?
        var highlight: PadZone?
        /// The light on the top-right corner, held at one moment.
        var light: CornerLight?
        var showsInactiveZones = true
        /// Where a finger rests along the strip that is sliding, from its low end. nil for no finger.
        var finger: Double?

        func sized(edge: Double, corner: Double) -> Scene {
            var scene = self
            scene.title = "Edge \(Int(edge)) mm, corner \(Int(corner)) mm"
            scene.settings.edgeWidthMM = edge
            scene.settings.cornerSizeMM = corner
            return scene
        }
    }

    private static let resting = Scene(title: "Resting")

    private static var allOn: Scene {
        var scene = Scene(title: "All on")
        scene.settings.bottomEdge = .volume
        scene.settings.bottomLeftCorner = .missionControl
        scene.settings.bottomRightCorner = .lockScreen
        return scene
    }

    /// Slides are relative by default, so the finger need not be where the level ends.
    private static let inUse = Scene(title: "In use", slide: .init(edge: .right, target: .volume, level: 0.62),
                                     highlight: .corner(.topLeft), finger: 0.3)

    private static func drawing(_ style: PadStyle, _ scene: Scene, width: CGFloat) -> some View {
        let geometry = PadGeometry.fallback
        var touches: [RawTouch] = []
        if let finger = scene.finger, let edge = scene.slide?.edge {
            let span = TrackpadView.stripSpan(settings: scene.settings, lengthMM: edge.isVertical ? geometry.heightMM : geometry.widthMM,
                                              style: style)
            let along = span.lowerBound + (span.upperBound - span.lowerBound) * finger
            let across = scene.settings.edgeWidthMM * 0.6
            let x: Double, y: Double
            switch edge {
            case .left: (x, y) = (across / geometry.widthMM, along)
            case .right: (x, y) = (1 - across / geometry.widthMM, along)
            case .top: (x, y) = (along, 1 - across / geometry.heightMM)
            case .bottom: (x, y) = (along, across / geometry.heightMM)
            }
            touches = [RawTouch(id: 1, state: 4, x: x, y: y, size: 1, majorAxisMM: 9, minorAxisMM: 7)]
        }
        return TrackpadView(settings: scene.settings, geometry: geometry, touches: touches, slide: scene.slide,
                            corners: scene.light.map { [.topRight: $0] } ?? [:], highlight: scene.highlight,
                            showsInactiveZones: scene.showsInactiveZones, style: style)
            .frame(width: width)
            .frame(width: cell(width).width, height: cell(width).height)
            // Each picture says what it is, so a part of a sheet can be passed around on its own.
            .overlay(alignment: .bottom) {
                Text("\(style.rawValue) · \(scene.title)")
                    .font(Theme.Typeface.caption)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .padding(.bottom, 4)
            }
    }

    /// A labelled table of drawings: a row for each label, a column for each title.
    private static func sheet(_ name: String, width: CGFloat = padWidth, columns: [String],
                              rows: [(label: String, cells: [(PadStyle, Scene)])]) -> Snapshot.Spec {
        let cell = Self.cell(width)
        let size = CGSize(width: labelWidth + CGFloat(columns.count) * cell.width + margin,
                          height: headerHeight + CGFloat(rows.count) * cell.height + margin)
        return Snapshot.Spec(name, size: size) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Color.clear.frame(width: labelWidth, height: 1)
                    ForEach(columns.indices, id: \.self) { index in
                        Text(columns[index])
                            .font(Theme.Typeface.caption)
                            .foregroundStyle(Theme.Palette.textSecondary)
                            .frame(width: cell.width)
                    }
                }
                .frame(height: headerHeight, alignment: .bottom)
                ForEach(rows.indices, id: \.self) { row in
                    HStack(spacing: 0) {
                        Text(rows[row].label)
                            .font(Theme.Typeface.mono(13, weight: .semibold))
                            .foregroundStyle(Theme.Palette.textPrimary)
                            .padding(.leading, margin)
                            .frame(width: labelWidth, alignment: .leading)
                        ForEach(rows[row].cells.indices, id: \.self) { index in
                            drawing(rows[row].cells[index].0, rows[row].cells[index].1, width: width)
                        }
                    }
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
    }

    /// A slide at about 60 % and a marked corner, at one size.
    private static func using(edge: Double, corner: Double) -> Scene {
        var scene = allOn.sized(edge: edge, corner: corner)
        scene.title += " · in use"
        scene.slide = .init(edge: .right, target: .volume, level: 0.6)
        scene.highlight = .corner(.topLeft)
        scene.finger = 0.3
        return scene
    }

    /// A slide at a level, at the default sizes, the finger where an absolute slide would have it.
    private static func level(_ level: Double) -> Scene {
        var scene = allOn
        scene.title = "Right edge at \(Int(level * 100)) %"
        scene.slide = .init(edge: .right, target: .volume, level: level)
        scene.finger = level
        return scene
    }

    /// The top-right corner some time after the tap that fired it.
    private static func fired(_ seconds: Double, calm: Bool = false) -> Scene {
        Scene(title: String(format: "Fired %.2f s ago", seconds), light: .fired(calm: calm).held(after: seconds))
    }

    private static let armed = Scene(title: "Armed", light: .armed(for: 0.45).held(after: 0.2))

    private static var marking: Scene {
        var scene = allOn
        scene.title = "Default sizes · top edge marked"
        scene.highlight = .edge(.top)
        return scene
    }

    static var snapshots: [Snapshot.Spec] {
        let scenes = [resting, allOn, inUse]
        let ends = [(4.0, 8.0), (4, 25), (20, 8), (20, 25)].map { allOn.sized(edge: $0.0, corner: $0.1) }
        let first = PadStyle.allCases.filter { !$0.isMuted }
        // The muted styles, then the two kept from the round before them.
        let muted = PadStyle.allCases.filter(\.isMuted) + [.ring, .fan]
        let sizes = [(4.0, 8.0), (4, 25), (14, 8), (14, 25), (20, 12)].map { allOn.sized(edge: $0.0, corner: $0.1) }
        var off = resting
        off.title = "Default sizes · three zones off"
        let uses = [using(edge: 4, corner: 8), using(edge: 14, corner: 25), off, marking]
        let large = [(4.0, 8.0), (14, 25)].map { allOn.sized(edge: $0.0, corner: $0.1) }
        // The shortlist: `bezel`, `glow`, and each of them crossed with `knurl`.
        let picked: [PadStyle] = [.bezel, .bezelKnurl, .glowKnurl, .glow]
        var defaults = allOn
        defaults.title = "Default sizes"
        let rest = [allOn.sized(edge: 4, corner: 8), defaults, allOn.sized(edge: 14, corner: 25), off]
        let levels = [level(0.1), level(0.5), level(1), marking]
        let close = [allOn.sized(edge: 4, corner: 8), level(0.6)]
        // Before the second tap; the moment of it; the bloom at its widest, settled, and on its way out.
        let moments = [0, 0.09, 0.18, 0.48, 0.65, 0.9]
        return [
            sheet("pad-corner", columns: ([resting, armed] + moments.map { fired($0) }).map(\.title),
                  rows: [("glow", ([resting, armed] + moments.map { fired($0) }).map { (.glow, $0) }),
                         ("reduced", ([resting, armed] + moments.map { fired($0, calm: true) }).map { (.glow, $0) })]),
            sheet("pad-corner-detail", width: 2 * padWidth, columns: [armed, fired(0.18), fired(0.48)].map(\.title),
                  rows: [("glow", [armed, fired(0.18), fired(0.48)].map { (.glow, $0) })]),
            sheet("pad-pick", columns: rest.map(\.title),
                  rows: picked.map { style in (style.rawValue, rest.map { (style, $0) }) }),
            sheet("pad-pick-levels", columns: levels.map(\.title),
                  rows: picked.map { style in (style.rawValue, levels.map { (style, $0) }) }),
            sheet("pad-pick-detail", width: 2 * padWidth, columns: close.map(\.title),
                  rows: picked.map { style in (style.rawValue, close.map { (style, $0) }) }),
            sheet("pad-sheet", columns: scenes.map(\.title),
                  rows: first.map { style in (style.rawValue, scenes.map { (style, $0) }) }),
            sheet("pad-extremes", columns: ends.map(\.title),
                  rows: first.map { style in (style.rawValue, ends.map { (style, $0) }) }),
            sheet("pad-muted", columns: sizes.map(\.title),
                  rows: muted.map { style in (style.rawValue, sizes.map { (style, $0) }) }),
            sheet("pad-muted-use", columns: uses.map(\.title),
                  rows: muted.map { style in (style.rawValue, uses.map { (style, $0) }) }),
            sheet("pad-muted-detail", width: 2 * padWidth, columns: large.map(\.title),
                  rows: PadStyle.allCases.filter(\.isMuted).map { style in (style.rawValue, large.map { (style, $0) }) }),
        ]
    }
}
#endif
