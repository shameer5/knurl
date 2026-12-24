import KnurlCore
import SwiftUI

/// A drawing of the trackpad at its real proportions: edge strips, corner patches, and live fingers.
/// Shared by Settings, onboarding, and the debug console.
///
/// Every zone is its own piece, set in from the rim and from its neighbours by the same gap. An edge strip
/// runs between the corner patches at its two ends rather than under them, so no two zones overlap.
struct TrackpadView: View {
    var settings: KnurlSettings
    var geometry = PadGeometry.fallback
    /// Live fingers; only contacts are drawn.
    var touches: [RawTouch] = []
    /// The slide in progress, if any: its strip fills to the level.
    var slide: TouchFeed.Slide?
    /// The corners that are lit: tapped once and waiting, or just fired.
    var corners: [PadCorner: CornerLight] = [:]
    /// Called with the zone that was clicked. Pass it to make zones clickable.
    var onPick: ((PadZone) -> Void)?
    /// A zone to mark from outside, such as the one whose settings row is under the pointer.
    var highlight: PadZone?
    /// Draw inactive zones too (faint outlines), so they can be found and clicked.
    var showsInactiveZones = false
    /// The look of the zones. What a click lands on is the same in every style.
    var style = PadStyle.current

    /// The gap around every zone, in millimetres.
    static let gapMM = 1.2
    static let rimRadiusMM = 5.5
    static let zoneRadiusMM = 1.8

    @State private var hovered: PadZone?

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let scale = size.width / geometry.widthMM // points per millimetre
            let rim = RoundedRectangle(cornerRadius: Self.rimRadiusMM * scale, style: .continuous)
            ZStack(alignment: .topLeading) {
                Color.clear
                if style == .classic {
                    ForEach(PadEdge.allCases, id: \.self) { edge in
                        strip(edge, in: size, scale: scale)
                    }
                    ForEach(PadCorner.allCases, id: \.self) { corner in
                        patch(corner, in: size, scale: scale)
                    }
                } else {
                    PadZones(style: style, settings: settings, size: size, scale: scale, slide: slide, corners: corners,
                             isMarked: isMarked, showsInactiveZones: showsInactiveZones)
                }
                ForEach(touches.filter(\.isContact)) { touch in
                    Circle()
                        .fill(Color.white.opacity(0.94))
                        .overlay(Circle().strokeBorder(Theme.Palette.accent, lineWidth: 1.5))
                        .frame(width: style.fingerMM * scale, height: style.fingerMM * scale)
                        .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                        .position(x: touch.x * size.width, y: (1 - touch.y) * size.height)
                        .allowsHitTesting(false)
                }
            }
            .clipShape(rim)
            .padSurface(in: rim) {
                if style.isMuted {
                    ForEach(PadCorner.allCases.filter { settings.enabled && settings[$0] != .none }, id: \.self) { corner in
                        CornerClock(light: corners[corner]) { look in
                            CornerGlow(corner: corner, side: settings.cornerSizeMM * scale, size: size, rim: rim, look: look)
                        }
                    }
                }
            }
            .overlay {
                if style.reachesOut {
                    PadZones(style: style, settings: settings, size: size, scale: scale, slide: slide,
                             isMarked: isMarked, showsInactiveZones: showsInactiveZones, outside: true)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(rim)
            .onTapGesture { point in
                if let zone = zone(at: point, in: size, scale: scale) { onPick?(zone) }
            }
            .onContinuousHover { phase in
                guard onPick != nil else { return }
                switch phase {
                case let .active(point): hovered = zone(at: point, in: size, scale: scale)
                case .ended: hovered = nil
                }
            }
        }
        .aspectRatio(geometry.widthMM / geometry.heightMM, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Trackpad diagram")
    }

    // MARK: Zones

    private func isMarked(_ zone: PadZone) -> Bool { hovered == zone || highlight == zone }

    private var dashes: StrokeStyle { StrokeStyle(lineWidth: 1, dash: [3, 3]) }

    /// A slider: a tinted lane that fills with the level while a finger slides along it.
    private func strip(_ edge: PadEdge, in size: CGSize, scale: CGFloat) -> some View {
        let frame = drawnFrame(of: edge, in: size, scale: scale)
        let shape = RoundedRectangle(cornerRadius: Self.zoneRadiusMM * scale, style: .continuous)
        let target = settings[edge]
        let isOn = settings.enabled && target != .off
        let isSliding = isOn && slide?.edge == edge
        let marked = isMarked(.edge(edge))

        return ZStack(alignment: edge.isVertical ? .bottom : .leading) {
            if isOn {
                // A quiet groove until it is in use; the colour is kept for the glyph, the corners and the level.
                if marked || isSliding { Theme.Palette.accent.opacity(0.3) } else { Theme.Palette.textPrimary.opacity(0.08) }
                if isSliding, let level = slide?.level {
                    Theme.Palette.accent
                        .frame(width: edge.isVertical ? nil : frame.width * level,
                               height: edge.isVertical ? frame.height * level : nil)
                }
            }
        }
        .frame(width: frame.width, height: frame.height)
        .clipShape(shape)
        .overlay {
            if isOn, !isSliding {
                Image(systemName: target.symbol)
                    .font(.system(size: max(8, min(frame.width, frame.height) * 0.56), weight: .semibold))
                    .foregroundStyle(Theme.Palette.accent)
            } else if !isOn, showsInactiveZones {
                shape.strokeBorder(Theme.Palette.textTertiary.opacity(marked ? 1 : 0.5), style: dashes)
            }
        }
        .overlay {
            if isOn, marked { shape.strokeBorder(Theme.Palette.accent, lineWidth: 1.5) }
        }
        .offset(x: frame.minX, y: frame.minY)
        .animation(Theme.Motion.quick, value: marked)
    }

    /// A button: a solid key in the corner, rounded to follow the rim.
    private func patch(_ corner: PadCorner, in size: CGSize, scale: CGFloat) -> some View {
        let frame = drawnFrame(of: corner, in: size, scale: scale)
        let rim = (Self.rimRadiusMM - Self.gapMM) * scale, inner = Self.zoneRadiusMM * scale
        let shape = UnevenRoundedRectangle(topLeadingRadius: corner == .topLeft ? rim : inner,
                                           bottomLeadingRadius: corner == .bottomLeft ? rim : inner,
                                           bottomTrailingRadius: corner == .bottomRight ? rim : inner,
                                           topTrailingRadius: corner == .topRight ? rim : inner,
                                           style: .continuous)
        let action = settings[corner]
        let isOn = settings.enabled && action != .none
        let marked = isMarked(.corner(corner))

        return ZStack {
            if isOn {
                shape.fill(Theme.Palette.accent.opacity(marked ? 1 : 0.88))
                Image(systemName: action.symbol)
                    .font(.system(size: max(8, frame.width * 0.4), weight: .semibold))
                    .foregroundStyle(Theme.Palette.onAccent)
                if marked { shape.strokeBorder(Theme.Palette.textPrimary, lineWidth: 1.5) }
            } else if showsInactiveZones {
                shape.strokeBorder(Theme.Palette.textTertiary.opacity(marked ? 1 : 0.5), style: dashes)
            }
        }
        .frame(width: frame.width, height: frame.height)
        .offset(x: frame.minX, y: frame.minY)
        .animation(Theme.Motion.quick, value: marked)
    }

    // MARK: Geometry (view space: origin top-left)

    /// The part of an edge that its strip covers, as fractions of the edge's length. The corners take the rest.
    static func stripSpan(settings: KnurlSettings, lengthMM: Double, style: PadStyle = .current) -> ClosedRange<Double> {
        if style != .classic { return PadShapes.stripSpan(style: style, settings: settings, lengthMM: lengthMM) }
        let margin = min(0.45, (max(settings.cornerSizeMM, settings.edgeWidthMM) + gapMM) / lengthMM)
        return margin...(1 - margin)
    }

    private func drawnFrame(of edge: PadEdge, in size: CGSize, scale: CGFloat) -> CGRect {
        let gap = Self.gapMM * scale
        let thickness = max(gap, settings.edgeWidthMM * scale - gap)
        let length = edge.isVertical ? size.height : size.width
        let span = Self.stripSpan(settings: settings, lengthMM: edge.isVertical ? geometry.heightMM : geometry.widthMM,
                                  style: .classic)
        let start = span.lowerBound * length, run = (span.upperBound - span.lowerBound) * length
        switch edge {
        case .left: return CGRect(x: gap, y: start, width: thickness, height: run)
        case .right: return CGRect(x: size.width - gap - thickness, y: start, width: thickness, height: run)
        case .top: return CGRect(x: start, y: gap, width: run, height: thickness)
        case .bottom: return CGRect(x: start, y: size.height - gap - thickness, width: run, height: thickness)
        }
    }

    private func drawnFrame(of corner: PadCorner, in size: CGSize, scale: CGFloat) -> CGRect {
        let gap = Self.gapMM * scale
        let side = max(gap, settings.cornerSizeMM * scale - gap)
        let isLeft = corner == .topLeft || corner == .bottomLeft
        let isTop = corner == .topLeft || corner == .topRight
        return CGRect(x: isLeft ? gap : size.width - gap - side, y: isTop ? gap : size.height - gap - side,
                      width: side, height: side)
    }

    /// What a click lands on. These are the recognizer's zones, without the drawn gaps, so no click falls between two.
    private func zoneFrame(of edge: PadEdge, in size: CGSize, scale: CGFloat) -> CGRect {
        let width = settings.edgeWidthMM * scale
        switch edge {
        case .left: return CGRect(x: 0, y: 0, width: width, height: size.height)
        case .right: return CGRect(x: size.width - width, y: 0, width: width, height: size.height)
        case .top: return CGRect(x: 0, y: 0, width: size.width, height: width)
        case .bottom: return CGRect(x: 0, y: size.height - width, width: size.width, height: width)
        }
    }

    private func zoneFrame(of corner: PadCorner, in size: CGSize, scale: CGFloat) -> CGRect {
        let side = settings.cornerSizeMM * scale
        switch corner {
        case .topLeft: return CGRect(x: 0, y: 0, width: side, height: side)
        case .topRight: return CGRect(x: size.width - side, y: 0, width: side, height: side)
        case .bottomLeft: return CGRect(x: 0, y: size.height - side, width: side, height: side)
        case .bottomRight: return CGRect(x: size.width - side, y: size.height - side, width: side, height: side)
        }
    }

    /// Corners win over edges where they overlap, matching the recognizer.
    private func zone(at point: CGPoint, in size: CGSize, scale: CGFloat) -> PadZone? {
        let visible: (PadZone) -> Bool = { zone in
            if showsInactiveZones { return true }
            switch zone {
            case let .edge(edge): return settings[edge] != .off
            case let .corner(corner): return settings[corner] != .none
            }
        }
        if let corner = PadCorner.allCases.first(where: { zoneFrame(of: $0, in: size, scale: scale).contains(point) }),
           visible(.corner(corner)) {
            return .corner(corner)
        }
        if let edge = PadEdge.allCases.first(where: { zoneFrame(of: $0, in: size, scale: scale).contains(point) }),
           visible(.edge(edge)) {
            return .edge(edge)
        }
        return nil
    }
}
