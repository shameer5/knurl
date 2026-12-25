import KnurlCore
import SwiftUI

/// The trackpad drawing with a readout under it. On the welcome page a made-up finger plays on it;
/// on the other pages it shows the real one.
struct PadStage: View {
    var settings: KnurlSettings
    @ObservedObject var feed: TouchFeed
    var demo: Bool

    @State private var demoStart = Date()
    /// Assumed until the window says otherwise, so a missed report can only cost some idle work.
    @State private var onScreen = true

    var body: some View {
        // The demo's clock and the live touch stream run only while the window can be seen; see `WindowVisibility`.
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !(demo && onScreen))) { context in
            let shown = demo
                ? DemoFinger.frame(at: OnboardingMotion.still ? DemoFinger.stillTime : context.date.timeIntervalSince(demoStart),
                                   settings: demoSettings, geometry: feed.geometry)
                : DemoFinger.Frame(touches: feed.touches, slide: feed.slide, readout: feed.slide)
            VStack(spacing: Theme.Space.l) {
                TrackpadView(settings: demo ? demoSettings : settings, geometry: feed.geometry,
                             touches: shown.touches, slide: shown.slide, corners: demo ? [:] : feed.corners)
                    .accessibilityValue(demo ? "A demonstration: a finger slides along each edge in turn"
                                             : "Shows your fingers as they touch the trackpad")
                Readout(slide: shown.readout, idle: demo ? "" : "Live view of your trackpad")
                    .accessibilityHidden(demo)
            }
        }
        .background {
            // Only the shared feed has a trackpad behind it; a preview feed shows what it was given.
            if !demo, feed === TouchFeed.shared { Color.clear.watchingTouches() }
        }
        .background(WindowVisibility { onScreen = $0 }.frame(width: 0, height: 0))
        .animation(OnboardingMotion.still ? nil : Theme.Motion.snappy, value: feed.geometry)
        .onAppear { demoStart = Date() }
        .onChange(of: demo) { _, isDemo in
            if isDemo { demoStart = Date() }
        }
    }

    /// The demo shows the zones even if Knurl is switched off, or there would be nothing to watch.
    private var demoSettings: KnurlSettings {
        var copy = settings
        copy.enabled = true
        return copy
    }
}

/// The edge in use and its level, as a monospaced figure.
private struct Readout: View {
    let slide: TouchFeed.Slide?
    let idle: String

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            if let slide {
                Text(slide.edge.title)
                Spacer(minLength: 0)
                Text(slide.target.title)
                Text(slide.figure)
                    .font(Theme.Typeface.readout)
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .frame(minWidth: 26, alignment: .trailing)
            } else {
                Text(idle)
                Spacer(minLength: 0)
            }
        }
        .font(Theme.Typeface.caption)
        .foregroundStyle(Theme.Palette.textSecondary)
        .padding(.horizontal, Theme.Space.xs)
        .frame(height: 16)
    }
}

/// The welcome page's made-up finger. A pure function of time: it feeds the drawing and nothing else,
/// so no volume, brightness or backlight is touched.
enum DemoFinger {
    struct Frame {
        var touches: [RawTouch] = []
        /// Set while the finger is down; lights the strip and fills it to the level.
        var slide: TouchFeed.Slide?
        /// What the readout shows. Holds its figure while the finger is lifted.
        var readout: TouchFeed.Slide?
    }

    // One edge's turn, in seconds: wait, land, glide, hold, lift.
    private static let landAt = 0.5, glideAt = 0.7, glideFor = 1.4, liftAt = 2.3, turn = 2.8
    /// Mid-glide on the first edge: the picture shown when nothing may move.
    static let stillTime = glideAt + glideFor * 0.58

    static func frame(at time: TimeInterval, settings: KnurlSettings, geometry: PadGeometry) -> Frame {
        let edges = settings.edgesInUse
        guard !edges.isEmpty else { return Frame() }
        let time = max(0, time)
        let edge = edges[Int(time / turn) % edges.count]
        let local = time.truncatingRemainder(dividingBy: turn)

        // Ease in and out, like a hand; up on the right, down on the left, across the top.
        let t = ((local - glideAt) / glideFor).clamped(to: 0...1)
        let eased = t * t * (3 - 2 * t)
        let forwards = edge == .right || edge == .top
        let along = forwards ? 0.24 + 0.52 * eased : 0.76 - 0.52 * eased

        // The level is the position along the edge, so the fill's end sits under the fingertip.
        // An edge that scrubs has a made-up song of four minutes to scrub in.
        let slide = TouchFeed.Slide(edge: edge, target: settings[edge], level: along, seconds: settings[edge] == .playback ? along * 240 : nil)
        guard local >= landAt, local < liftAt else { return Frame(readout: slide) }

        // The strip is drawn between the corners, so the fingertip is placed along the strip, not the whole edge.
        let span = TrackpadView.stripSpan(settings: settings, lengthMM: edge.isVertical ? geometry.heightMM : geometry.widthMM)
        let at = span.lowerBound + (span.upperBound - span.lowerBound) * along
        // Far enough in from the edge that the drawn fingertip is not cut off by it.
        let inset = settings.edgeWidthMM * 0.6
        let x: Double, y: Double
        switch edge {
        case .left: (x, y) = (inset / geometry.widthMM, at)
        case .right: (x, y) = (1 - inset / geometry.widthMM, at)
        case .top: (x, y) = (at, 1 - inset / geometry.heightMM)
        case .bottom: (x, y) = (at, inset / geometry.heightMM)
        }
        let finger = RawTouch(id: 1, state: 4, x: x, y: y, size: 1, majorAxisMM: 9, minorAxisMM: 7)
        return Frame(touches: [finger], slide: slide, readout: slide)
    }
}
