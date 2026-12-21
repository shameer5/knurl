#if DEBUG
import KnurlCore
import SwiftUI

/// The frames of the moving picture at the top of the README: one slide up the right edge, drawn by the app's
/// own views so that the picture cannot drift from them. `Scripts/readme-images.py` renders them and puts them
/// together. `readme-styles`, the sheet of styles further down the README, is in `PadStyleSheet`.
enum ReadmeShots {
    static let frames = 16
    /// The ends of the slide. Between them the meter's fill stays clear of its number.
    private static let low = 0.22, high = 0.78

    static var snapshots: [Snapshot.Spec] {
        (0..<frames).map { index in
            Snapshot.Spec(String(format: "readme-slide-%02d", index), size: CGSize(width: 720, height: 412)) {
                slide(at: level(index))
            }
        }
    }

    /// Eased, so the finger starts and stops the way a hand does.
    private static func level(_ index: Int) -> Double {
        let t = Double(index) / Double(frames - 1)
        return low + (high - low) * (t * t * (3 - 2 * t))
    }

    /// The trackpad with a finger part of the way up its right edge, beside the meter the screen shows meanwhile.
    private static func slide(at level: Double) -> some View {
        HStack(spacing: 56) {
            TrackpadView(settings: .init(),
                         touches: [RawTouch(id: 1, state: 4, x: 0.968, y: 0.1 + 0.8 * level, size: 1, majorAxisMM: 9, minorAxisMM: 7)],
                         slide: .init(edge: .right, target: .volume, level: level))
                .frame(width: 520)
            // The meter is always dark: it floats over whatever is on the screen.
            MeterView(target: .volume, vertical: true, level: level)
                .environment(\.colorScheme, .dark)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
#endif
