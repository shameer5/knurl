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
    }

    /// Live touches. Only updated while at least one view is watching.
    @Published private(set) var touches: [RawTouch] = []
    @Published private(set) var geometry = PadGeometry.fallback
    /// Set by the router while an edge slide is in progress.
    @Published var slide: Slide?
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
    }

    func ingest(_ touches: [RawTouch], geometry: PadGeometry) {
        if self.geometry != geometry { self.geometry = geometry }
        if self.touches != touches { self.touches = touches }
    }

    /// A feed with fixed contents, for previews and snapshots.
    static func preview(touches: [RawTouch] = [], slide: Slide? = nil) -> TouchFeed {
        let feed = TouchFeed()
        feed.touches = touches
        feed.slide = slide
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
