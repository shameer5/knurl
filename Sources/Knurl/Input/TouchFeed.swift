import Combine
import KnurlCore
import SwiftUI

/// What the UI observes: live fingers, the slide in progress, and every gesture event. Main thread only.
final class TouchFeed: ObservableObject {
    static let shared = TouchFeed()

    struct Slide: Equatable {
        var edge: PadEdge
        var target: EdgeTarget
        var level: Double
        /// Where in the track a player is, for a slide that moves one.
        var seconds: Double?

        /// What the finger is changing, as a figure: a time in a track, or else a share in percent.
        var figure: String { seconds.map(Playhead.text) ?? "\(Int((level * 100).rounded()))" }
    }

    /// Live touches. Only updated while at least one view is watching.
    @Published private(set) var touches: [RawTouch] = []
    @Published private(set) var geometry = PadGeometry.fallback
    /// Set by the router while an edge slide is in progress.
    @Published var slide: Slide?
    /// The corners that are lit: one that waits for its next tap, or has just fired. Each goes out by itself.
    /// None is while no view is watching: a light keeps a clock running.
    @Published private(set) var corners: [PadCorner: CornerLight] = [:]
    /// Every gesture event after it has been acted on. Delivered on the main thread.
    let events = PassthroughSubject<EngineEvent, Never>()

    private var watchers = 0
    var isWatched: Bool { watchers > 0 }

    func watch() {
        watchers += 1
        MultitouchBridge.shared.setFeedEnabled(true)
    }

    func unwatch() {
        watchers = max(0, watchers - 1)
        guard watchers == 0 else { return }
        MultitouchBridge.shared.setFeedEnabled(false)
        touches = []
        corners = [:]
    }

    func ingest(_ touches: [RawTouch], geometry: PadGeometry) {
        if self.geometry != geometry { self.geometry = geometry }
        if self.touches != touches { self.touches = touches }
    }

    /// Lights the corner that waits for its next tap, and lets go of one that no longer does.
    func arm(_ armed: ArmedCorner?) {
        for (corner, light) in corners where light.isArmed && corner != armed?.corner {
            show(.released(from: light.look()), in: corner)
        }
        guard let armed else { return }
        let left = armed.until - ProcessInfo.processInfo.systemUptime
        show(.armed(for: left, from: corners[armed.corner]?.look() ?? .init()), in: armed.corner)
    }

    /// Lights the corner that just fired.
    func fire(_ corner: PadCorner) {
        show(.fired(calm: Theme.Motion.reduced), in: corner)
    }

    private func show(_ light: CornerLight, in corner: PadCorner) {
        guard isWatched else { return }
        corners[corner] = light
        DispatchQueue.main.asyncAfter(deadline: .now() + light.duration) { [weak self] in
            // Unless another light has taken its place.
            if self?.corners[corner]?.began == light.began { self?.corners[corner] = nil }
        }
    }

    /// A feed with fixed contents, for previews and snapshots.
    static func preview(touches: [RawTouch] = [], slide: Slide? = nil, corners: [PadCorner: CornerLight] = [:]) -> TouchFeed {
        let feed = TouchFeed()
        feed.touches = touches
        feed.slide = slide
        feed.corners = corners
        return feed
    }
}

extension View {
    /// Streams live touches into `TouchFeed.shared` while this view's window can be seen.
    func watchingTouches() -> some View {
        background(WindowVisibility { $0 ? TouchFeed.shared.watch() : TouchFeed.shared.unwatch() }
            .frame(width: 0, height: 0))
    }
}
