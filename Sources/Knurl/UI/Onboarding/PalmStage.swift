import KnurlCore
import SwiftUI

/// The case below the keyboard, with the trackpad in the middle. A mark on each palm rest answers every knock
/// the motion sensor feels (it cannot tell the two sides apart, so both answer), and the bars underneath show
/// how hard each knock was against what a tap has to be.
struct PalmStage: View {
    var settings: KnurlSettings
    @ObservedObject var taps: PalmTapFeed
    var geometry = PadGeometry.fallback

    @State private var pulses: [Pulse] = []
    @State private var pulseCount = 0

    private struct Pulse: Identifiable {
        let id: Int
        /// Hard enough to count.
        let counted: Bool
    }

    /// The drawing's measurements, in millimetres. A sketch of a notebook's deck, not of one model.
    private enum Deck {
        static let width = 300.0
        /// From the top of the drawing to the trackpad: a strip of case, the bottom row of keys, a strip of case.
        static let keysTop = 3.0, keyHeight = 13.0, padTop = 22.0
        /// The case in front of the trackpad.
        static let lip = 7.0
        static let keys = [16.5, 16.5, 16.5, 21, 88, 21, 16.5, 16.5, 16.5, 16.5], keyGap = 3.0
        /// The mark on each palm rest.
        static let mark = 24.0
    }

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            deck
            HStack(spacing: Theme.Space.m) {
                SettingsRootView.KnockBars(knocks: taps.knocks)
                Text(settings.listensForPalmTaps ? taps.summary : "Taps are off")
                    .font(Theme.Typeface.caption)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.Space.xs)
            .frame(height: 28)
            .accessibilityElement(children: .combine)
        }
        .onChange(of: taps.knocks) { old, new in
            // A knock more, or the first knock of a new try. A finished tap that only tidies its bars is not one.
            guard !OnboardingMotion.settled, let last = new.last, new.count > old.count || new.count == 1 else { return }
            pulse(counted: last >= 1)
        }
    }

    private func pulse(counted: Bool) {
        pulseCount += 1
        let id = pulseCount
        pulses.append(Pulse(id: id, counted: counted))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { pulses.removeAll { $0.id == id } }
    }

    private var deck: some View {
        GeometryReader { proxy in
            let scale = proxy.size.width / Deck.width // points per millimetre
            let pad = CGRect(x: (Deck.width - geometry.widthMM) / 2 * scale, y: Deck.padTop * scale,
                             width: geometry.widthMM * scale, height: geometry.heightMM * scale)
            let rim = RoundedRectangle(cornerRadius: TrackpadView.rimRadiusMM * scale, style: .continuous)
            ZStack(alignment: .topLeading) {
                // The case runs on upwards under the keyboard, so the drawing fades out there instead of ending.
                ZStack(alignment: .topLeading) {
                    UnevenRoundedRectangle(bottomLeadingRadius: 14, bottomTrailingRadius: 14, style: .continuous)
                        .fill(Theme.Palette.surface)
                        .overlay(UnevenRoundedRectangle(bottomLeadingRadius: 14, bottomTrailingRadius: 14, style: .continuous)
                            .strokeBorder(Theme.Palette.hairline, lineWidth: 1))
                    keys(scale: scale)
                }
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.3)],
                                     startPoint: .top, endPoint: .bottom))

                Color.clear
                    .padSurface(in: rim)
                    .frame(width: pad.width, height: pad.height)
                    .offset(x: pad.minX, y: pad.minY)

                ForEach([pad.minX / 2, proxy.size.width - pad.minX / 2], id: \.self) { x in
                    mark(size: Deck.mark * scale)
                        .position(x: x, y: pad.midY)
                }
            }
        }
        .aspectRatio(Deck.width / (Deck.padTop + geometry.heightMM + Deck.lip), contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("The case below the keyboard. The palm rests left and right of the trackpad are where to tap.")
    }

    private func keys(scale: CGFloat) -> some View {
        let total = Deck.keys.reduce(0, +) + Deck.keyGap * Double(Deck.keys.count - 1)
        return HStack(spacing: Deck.keyGap * scale) {
            ForEach(Array(Deck.keys.enumerated()), id: \.offset) { _, width in
                RoundedRectangle(cornerRadius: 2.4 * scale, style: .continuous)
                    .fill(Theme.Palette.surface)
                    .overlay(RoundedRectangle(cornerRadius: 2.4 * scale, style: .continuous)
                        .strokeBorder(Theme.Palette.hairline, lineWidth: 1))
                    .frame(width: width * scale, height: Deck.keyHeight * scale)
            }
        }
        .offset(x: (Deck.width - total) / 2 * scale, y: Deck.keysTop * scale)
    }

    /// Where to tap, and the rings that answer a knock.
    private func mark(size: CGFloat) -> some View {
        ZStack {
            Circle()
                .strokeBorder(Theme.Palette.textTertiary, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .frame(width: size, height: size)
            Image(systemName: "hand.tap")
                .font(.system(size: size * 0.5))
                .foregroundStyle(settings.listensForPalmTaps ? Theme.Palette.textSecondary : Theme.Palette.textTertiary)
            ForEach(pulses) { pulse in
                PulseRing(counted: pulse.counted, size: size)
            }
            // A picture cannot move, so there the latest knock's ring is drawn part of the way out.
            if OnboardingMotion.settled, let last = taps.knocks.last {
                Circle()
                    .strokeBorder(last >= 1 ? Theme.Palette.accent : Theme.Palette.textSecondary, lineWidth: last >= 1 ? 2 : 1.5)
                    .frame(width: size * 1.5, height: size * 1.5)
                    .opacity(0.55)
            }
        }
    }
}

/// One ring that spreads from the fingertip and fades. Orange for a knock that counted, grey for one too soft to.
private struct PulseRing: View {
    let counted: Bool
    let size: CGFloat
    @State private var spread = false

    var body: some View {
        Circle()
            .strokeBorder(counted ? Theme.Palette.accent : Theme.Palette.textSecondary, lineWidth: counted ? 2 : 1.5)
            .frame(width: size, height: size)
            .scaleEffect(spread && !Theme.Motion.reduced ? 2.2 : 1)
            .opacity(spread ? 0 : 0.9)
            .onAppear { withAnimation(.easeOut(duration: 0.55)) { spread = true } }
    }
}
