import KnurlCore
import SwiftUI

enum OnboardingPage: Int, CaseIterable {
    case welcome, fit, edges, corners, taps, finish

    /// The pages of the tour on this Mac, in order. Taps on the case are felt by the motion sensor, and a Mac
    /// without one is not shown their page.
    static let shown = allCases.filter { $0 != .taps || MotionSensor.isAvailable }
}

/// The first-run flow: a page for each idea, learned by doing on the real Mac.
/// Words sit on the left and change with the page; the drawing on the right stays put for as long as it is the trackpad.
struct OnboardingRootView: View {
    @ObservedObject var store: SettingsStore
    /// Not observed here: touches change on every frame, and only the stage has to redraw for them.
    let feed: TouchFeed
    /// Not observed here either: the stage shows the knocks, and this view only takes the tries.
    let taps: PalmTapFeed
    @ObservedObject var permissions: Permissions
    /// Not observed here: only the drawing of the menu on the last page shows it.
    let updater: Updater
    /// Call when the user finishes or skips; the window closes and onboarding is marked done.
    var onFinish: () -> Void

    static let windowSize = CGSize(width: 880, height: 600)

    @State private var page: OnboardingPage
    @State private var forward = true
    /// Zones the user has tried on their own trackpad.
    @State private var tried: Set<PadZone> = []
    @State private var entered = OnboardingMotion.still
    @StateObject private var fit = HandFitModel()
    @StateObject private var tapFit = TapFitModel()
    @Environment(\.controlActiveState) private var windowState

    /// Only the shared feed has a trackpad behind it; a preview measures whatever it is fed.
    private var isLive: Bool { feed === TouchFeed.shared }
    /// The fit page measures only in the window being worked in. Left open behind another window it must neither
    /// keep the gestures switched off nor fit the edges to ordinary pointing.
    private var isMeasuring: Bool { page == .fit && (!isLive || windowState == .key) }
    /// Likewise the page for taps: in the window being worked in they are tried and run nothing. Left open
    /// behind another window, a tap does what it is set to do.
    private var isRehearsing: Bool { page == .taps && (taps !== PalmTapFeed.shared || windowState == .key) }

    init(store: SettingsStore, feed: TouchFeed, taps: PalmTapFeed = .shared, permissions: Permissions,
         updater: Updater = .shared, startAt page: OnboardingPage = .welcome, onFinish: @escaping () -> Void) {
        self.store = store
        self.feed = feed
        self.taps = taps
        self.permissions = permissions
        self.updater = updater
        self.onFinish = onFinish
        _page = State(initialValue: page)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Layout.gutter) {
                ZStack(alignment: .leading) {
                    ZStack(alignment: .leading) { words }
                        .id(page)
                        .transition(arrival)
                }
                .frame(width: Layout.column, alignment: .leading)
                .frame(maxHeight: .infinity)
                .modifier(Entrance(shown: entered, order: 0))

                ZStack { stage }
                    .frame(width: Layout.column)
                    .frame(maxHeight: .infinity)
                    .modifier(Entrance(shown: entered, order: 1))
            }
            .padding(.horizontal, Layout.margin)

            bar.modifier(Entrance(shown: entered, order: 2))
        }
        .onReceive(feed.events, perform: record)
        .onReceive(feed.$touches) { touches in
            if isMeasuring { fit.ingest(touches, geometry: feed.geometry, into: store) }
        }
        .onReceive(taps.tries) { attempt in
            if isRehearsing { tapFit.ingest(attempt, into: store) }
        }
        .onAppear {
            entered = true
            measuringChanged()
            rehearsingChanged()
        }
        .onChange(of: isMeasuring) { _, _ in measuringChanged() }
        .onChange(of: isRehearsing) { _, _ in rehearsingChanged() }
    }

    /// Gestures are off exactly while slides are being measured, so that measuring moves no level.
    private func measuringChanged() {
        if !isMeasuring { fit.rest() }
        if isLive { AppDelegate.gesturesPaused = isMeasuring }
    }

    /// Taps run nothing exactly while they are being tried, so that trying mutes no sound and locks no screen.
    private func rehearsingChanged() {
        if taps === PalmTapFeed.shared { PalmTaps.shared.isRehearsing = isRehearsing }
    }

    @ViewBuilder private var words: some View {
        switch page {
        case .welcome: WelcomePage()
        case .fit: FitPage(settings: store.settings, model: fit, isMeasuring: isMeasuring) { fit.undo(in: store) }
        case .edges: EdgesPage(settings: store.settings, tried: tried)
        case .corners: CornersPage(settings: store.settings, permissions: permissions, tried: tried)
        case .taps:
            TapsPage(settings: store.settings, model: tapFit, isListening: isRehearsing,
                     turnOn: { store.settings.palmTaps = true }, undo: { tapFit.undo(in: store) })
        case .finish: FinishPage()
        }
    }

    @ViewBuilder private var stage: some View {
        switch page {
        case .finish: MenuBarSketch(updater: updater).transition(arrival)
        case .taps: PalmStage(settings: store.settings, taps: taps, geometry: feed.geometry).transition(arrival)
        default: PadStage(settings: store.settings, feed: feed, demo: page == .welcome).transition(arrival)
        }
    }

    // MARK: Moving between pages

    /// Arrives from the side it is headed towards and leaves by fading in place, as the HUD does.
    /// Only the arriving view moves, so two pages are never seen sliding over each other.
    private var arrival: AnyTransition {
        guard !Theme.Motion.reduced else { return .opacity }
        return .asymmetric(insertion: .offset(x: forward ? Layout.travel : -Layout.travel).combined(with: .opacity),
                           removal: .opacity.animation(Theme.Motion.quick))
    }

    private func go(_ step: Int) {
        let pages = OnboardingPage.shown
        guard let at = pages.firstIndex(of: page), pages.indices.contains(at + step) else { return }
        forward = step > 0
        withAnimation(OnboardingMotion.settled ? nil : Theme.Motion.gentle) { page = pages[at + step] }
    }

    private func advance() {
        if page == .finish { onFinish() } else { go(1) }
    }

    /// Gestures only count on the page that asks for them, so each item ticks in front of the user.
    private func record(_ event: EngineEvent) {
        let zone: PadZone
        switch (page, event) {
        case let (.edges, .slideBegan(edge, _)), let (.edges, .slideChanged(edge, _, _)): zone = .edge(edge)
        case let (.corners, .cornerTriggered(corner)): zone = .corner(corner)
        default: return
        }
        guard !tried.contains(zone) else { return }
        withAnimation(OnboardingMotion.settled ? nil : Theme.Motion.snappy) { tried.formUnion([zone]) }
    }

    // MARK: Bottom bar

    private var edgesTried: Bool {
        store.settings.edgesInUse.allSatisfy { tried.contains(.edge($0)) }
    }

    private var isSkipping: Bool {
        (page == .edges && !edgesTried) || (page == .fit && !fit.isFitted)
            || (page == .taps && store.settings.listensForPalmTaps && !tapFit.isFitted)
    }

    private var primaryTitle: String {
        if page == .finish { return "Start using Knurl" }
        return isSkipping ? "Skip for now" : "Continue"
    }

    private var bar: some View {
        ZStack {
            StepIndicator(page: page)
            HStack(spacing: Theme.Space.s) {
                Button("Back") { go(-1) }
                    .systemButton()
                    .opacity(page == .welcome ? 0 : 1)
                    .disabled(page == .welcome)
                    .accessibilityHidden(page == .welcome)
                Spacer()
                if page == .finish {
                    Button("Open Settings") {
                        onFinish()
                        Windows.showSettings()
                    }
                    .systemButton()
                }
                Button(primaryTitle, action: advance)
                    .systemButton(prominent: !isSkipping)
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
            .glassGroup()
        }
        .padding(.horizontal, Layout.margin)
        .frame(height: Layout.barHeight)
    }

    private enum Layout {
        static let column: CGFloat = 364
        static let gutter: CGFloat = 48
        static let margin: CGFloat = 52
        static let barHeight: CGFloat = 64
        /// How far an arriving page slides.
        static let travel: CGFloat = 28
    }
}

/// Where the flow is: the current step is the long mark.
private struct StepIndicator: View {
    let page: OnboardingPage

    var body: some View {
        HStack(spacing: Theme.Space.xs + 2) {
            ForEach(OnboardingPage.shown, id: \.self) { step in
                Capsule(style: .continuous)
                    .fill(step == page ? Theme.Palette.textPrimary : Theme.Palette.textTertiary.opacity(0.5))
                    .frame(width: step == page ? 20 : 6, height: 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \((OnboardingPage.shown.firstIndex(of: page) ?? 0) + 1) of \(OnboardingPage.shown.count)")
    }
}

/// The one entrance: when the window opens, its parts fade up a moment apart.
private struct Entrance: ViewModifier {
    let shown: Bool
    let order: Int

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 8)
            .animation(Theme.Motion.gentle.delay(Double(order) * 0.07), value: shown)
    }
}

enum OnboardingMotion {
    /// True while the snapshot harness renders: everything must already be in its settled state.
    static var settled: Bool {
        #if DEBUG
        return Snapshot.isRendering
        #else
        return false
        #endif
    }

    /// No movement at all: reduced motion, or a snapshot.
    static var still: Bool { settled || Theme.Motion.reduced }
}

extension KnurlSettings {
    /// Edges that do something, in the order onboarding teaches them.
    var edgesInUse: [PadEdge] {
        enabled ? [.right, .left, .top, .bottom].filter { self[$0] != .off } : []
    }

    /// Corners that do something, in the order onboarding teaches them.
    var cornersInUse: [PadCorner] {
        enabled ? [.topRight, .topLeft, .bottomRight, .bottomLeft].filter { self[$0] != .none } : []
    }

    /// Taps on the case that do something: an action, or for three taps unlocking the Mac.
    var palmCountsInUse: [PalmCount] {
        listensForPalmTaps ? PalmCount.allCases.filter { self[$0] != .none || ($0 == .triple && palmUnlock) } : []
    }
}

#if DEBUG
extension OnboardingRootView {
    static var snapshots: [Snapshot.Spec] {
        /// `events` and touch `frames` go out once the view has subscribed, so a ticked item or a fitted hand
        /// in a snapshot has travelled the same path a real gesture takes. `check` then sees the settings.
        func scene(_ page: OnboardingPage, accessibility: Bool = false, feed: TouchFeed = .preview(),
                   events: [EngineEvent] = [], frames: [[RawTouch]] = [],
                   settings: KnurlSettings = KnurlSettings(), taps: PalmTapFeed = PalmTapFeed(), tries: [PalmTapFeed.Try] = [],
                   update: UpdateCheck.Standing = .upToDate,
                   then check: @escaping (KnurlSettings) -> Void = { _ in }) -> some View {
            let store = SettingsStore.preview(settings)
            DispatchQueue.main.async {
                events.forEach { feed.events.send($0) }
                frames.forEach { feed.ingest($0, geometry: feed.geometry) }
                tries.forEach { taps.tries.send($0) }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { check(store.settings) }
            return OnboardingRootView(store: store, feed: feed, taps: taps, permissions: .preview(accessibility: accessibility),
                                      updater: .preview(update), startAt: page) {}
        }
        /// Taps on the case switched on, with what two and three of them do.
        func tapping(_ double: CornerAction = .mute, _ triple: CornerAction = .lockScreen) -> KnurlSettings {
            var settings = KnurlSettings()
            (settings.palmTaps, settings.doublePalm, settings.triplePalm) = (true, double, triple)
            return settings
        }
        /// A double tap this hard, in g, as the feed reports it.
        func doubleTap(_ g: Double) -> PalmTapFeed.Try { .init(strengths: [g, g * 1.1], outcome: .tap(.double)) }
        /// A finger sliding up the right edge, this far in from it, then lifting.
        func slideUp(_ depthMM: Double) -> [[RawTouch]] {
            stride(from: 0.2, through: 0.8, by: 0.02).map { y in
                [RawTouch(id: 1, state: 4, x: 1 - depthMM / PadGeometry.fallback.widthMM, y: y, size: 1,
                          majorAxisMM: 10.4, minorAxisMM: 7)]
            } + [[]]
        }
        func sliding() -> TouchFeed {
            .preview(touches: [RawTouch(id: 1, state: 4, x: 0.96, y: 0.62, size: 1, majorAxisMM: 9, minorAxisMM: 7)],
                     slide: .init(edge: .right, target: .volume, level: 0.62))
        }
        return [
            Snapshot.Spec("onboarding-1-welcome", size: windowSize) { scene(.welcome) },
            Snapshot.Spec("onboarding-2-fit", size: windowSize) { scene(.fit) },
            // One slide measured and the next under way.
            Snapshot.Spec("onboarding-2-fit-one", size: windowSize) { scene(.fit, frames: slideUp(5.1) + [slideUp(4.4)[20]]) },
            Snapshot.Spec("onboarding-2-fit-measured", size: windowSize) {
                scene(.fit, frames: slideUp(5.1) + slideUp(4.4) + slideUp(4.7)) { settings in
                    assert(settings.edgeWidthMM == 7 && settings.palmLimitMM == 21,
                           "three slides fitted the edge to \(settings.edgeWidthMM) mm and the palm cut-off to \(settings.palmLimitMM) mm, expected 7 and 21")
                }
            },
            Snapshot.Spec("onboarding-3-edges", size: windowSize) { scene(.edges) },
            Snapshot.Spec("onboarding-3-edges-ticked", size: windowSize) {
                scene(.edges, feed: sliding(), events: [.slideBegan(.right, position: 0.4)])
            },
            Snapshot.Spec("onboarding-4-corners", size: windowSize) { scene(.corners) },
            Snapshot.Spec("onboarding-4-corners-granted", size: windowSize) {
                scene(.corners, accessibility: true, events: [.cornerTriggered(.topRight)])
            },
            // The first tap of a double tap, and a little after the second.
            Snapshot.Spec("onboarding-4-corners-armed", size: windowSize) {
                scene(.corners, accessibility: true, feed: .preview(corners: [.topRight: .armed(for: 0.45).held(after: 0.2)]))
            },
            Snapshot.Spec("onboarding-4-corners-fired", size: windowSize) {
                scene(.corners, accessibility: true, feed: .preview(corners: [.topRight: .fired(calm: false).held(after: 0.3)]),
                      events: [.cornerTriggered(.topRight)])
            },
            Snapshot.Spec("onboarding-5-taps", size: windowSize) { scene(.taps) },
            // One double tap heard: its row ticks, and two of the six knocks a fit needs are in.
            Snapshot.Spec("onboarding-5-taps-on", size: windowSize) {
                scene(.taps, settings: tapping(), taps: PalmTapFeed(knocks: [2.7, 3.0], outcome: .tap(.double)),
                      tries: [doubleTap(0.027)])
            },
            // Soft taps, half of them under the bar: the sensitivity goes up until they all clear it.
            Snapshot.Spec("onboarding-5-taps-fitted", size: windowSize) {
                scene(.taps, settings: tapping(), taps: PalmTapFeed(knocks: [1.4, 1.6, 1.5], outcome: .tap(.triple)),
                      tries: [.init(strengths: [0.009, 0.008], outcome: .tooSoft), doubleTap(0.012),
                              .init(strengths: [0.011, 0.012, 0.013], outcome: .tap(.triple))]) { settings in
                    assert(settings.palmSensitivity == 1.5,
                           "seven soft taps fitted the sensitivity to \(settings.palmSensitivity), expected 1.5")
                }
            },
            Snapshot.Spec("onboarding-6-finish", size: windowSize) { scene(.finish) },
            Snapshot.Spec("onboarding-6-finish-update", size: windowSize) {
                scene(.finish, update: ReleaseVersion("0.2.0").map(UpdateCheck.Standing.available) ?? .unknown)
            },
            Snapshot.Spec("onboarding-6-finish-unchecked", size: windowSize) { scene(.finish, update: .unknown) },
        ]
    }
}
#endif
