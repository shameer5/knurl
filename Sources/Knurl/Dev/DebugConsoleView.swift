#if DEBUG
import KnurlCore
import SwiftUI

/// The developer console: what the trackpad reports, what the recognizer decided, and every output on a button.
/// It exists so each feature can be tried by hand and what it did copied out. Never in release builds.
struct DebugConsoleView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case live, log, controls, simulate, status, glossary

        var id: String { rawValue }
        var title: String { rawValue.capitalized }
    }

    // Plain references: each tab observes what it shows, so a touch frame or a log line redraws that tab alone.
    private let store: SettingsStore
    private let feed: TouchFeed
    private let permissions: Permissions
    private let log: LogStore

    @State private var tab: Tab
    @State private var hovered: Tab?
    @State private var windowIsVisible = true
    // Kept here, above the tabs, so they survive a visit to another tab.
    @State private var logFilter = ConsoleLogView.Filter()
    @State private var glossarySearch = ""
    @StateObject private var simulation = ConsoleSimulation()

    init(store: SettingsStore, feed: TouchFeed, permissions: Permissions, log: LogStore, tab: Tab = .live) {
        self.store = store
        self.feed = feed
        self.permissions = permissions
        self.log = log
        _tab = State(initialValue: tab)
    }

    var body: some View {
        VStack(spacing: 0) {
            tabStrip
            ConsoleRule()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(Theme.Palette.background)
        .environment(\.consoleIsVisible, windowIsVisible)
        .background(WindowVisibility { windowIsVisible = $0 }.frame(width: 0, height: 0))
    }

    private var tabStrip: some View {
        HStack(spacing: 0) {
            ForEach(Array(Tab.allCases.enumerated()), id: \.element) { index, item in
                Button {
                    tab = item
                } label: {
                    Text(item.title)
                        .font(Theme.Typeface.body.weight(.medium))
                        .foregroundStyle(item == tab || item == hovered ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
                        .padding(.horizontal, Theme.Space.m)
                        .frame(height: 36)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(item == tab ? Theme.Palette.accent : .clear).frame(height: 2)
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                .onHover { hovered = $0 ? item : (hovered == item ? nil : hovered) }
                .help("\(item.title), ⌘\(index + 1)")
            }
            Spacer(minLength: 0)
            Text("⌘1 to ⌘\(Tab.allCases.count)")
                .font(Theme.Typeface.mono(11))
                .foregroundStyle(Theme.Palette.textTertiary)
                .padding(.trailing, Theme.Space.s)
        }
        .padding(.horizontal, Theme.Space.s)
    }

    @ViewBuilder private var content: some View {
        switch tab {
        case .live: ConsoleLiveView(store: store, feed: feed)
        case .log: ConsoleLogView(log: log, filter: $logFilter)
        case .controls: ConsoleControlsView(store: store, permissions: permissions)
        case .simulate: ConsoleSimulateView(store: store, feed: feed, simulation: simulation)
        case .status: ConsoleStatusView(store: store, permissions: permissions)
        case .glossary: ConsoleGlossaryView(search: $glossarySearch)
        }
    }
}

// MARK: Snapshots

extension DebugConsoleView {
    static var snapshots: [Snapshot.Spec] {
        selfCheck()
        let window = CGSize(width: 1040, height: 720)
        func console(_ tab: Tab, accessibility: Bool = true) -> DebugConsoleView {
            DebugConsoleView(store: .preview(),
                             feed: .preview(touches: sampleTouches, slide: .init(edge: .right, target: .volume, level: 0.62)),
                             permissions: .preview(accessibility: accessibility), log: sampleLog(), tab: tab)
        }
        return [
            Snapshot.Spec("debug-live", size: window) { console(.live) },
            Snapshot.Spec("debug-live-min", size: CGSize(width: 860, height: 560)) { console(.live) },
            Snapshot.Spec("debug-log", size: window) { console(.log) },
            Snapshot.Spec("debug-controls", size: window) { console(.controls, accessibility: false) },
            Snapshot.Spec("debug-simulate", size: window) { console(.simulate) },
            Snapshot.Spec("debug-status", size: window) { console(.status) },
            Snapshot.Spec("debug-glossary", size: window) { console(.glossary) },
        ]
    }

    /// A finger sliding on the right edge, one hovering, a palm in the top-left corner, and one lifting off the bottom edge.
    private static let sampleTouches = [
        RawTouch(id: 3, state: 4, x: 0.968, y: 0.412, size: 1.203, majorAxisMM: 9.4, minorAxisMM: 7.8),
        RawTouch(id: 5, state: 2, x: 0.512, y: 0.633, size: 0.184, majorAxisMM: 6.1, minorAxisMM: 5.2),
        RawTouch(id: 8, state: 4, x: 0.071, y: 0.958, size: 2.914, majorAxisMM: 31.6, minorAxisMM: 19.8),
        RawTouch(id: 9, state: 5, x: 0.304, y: 0.041, size: 0.392, majorAxisMM: 7.2, minorAxisMM: 6.4),
    ]

    private static func sampleLog() -> LogStore {
        let lines: [(Log.Category, String)] = [
            (.app, "launched; Accessibility access: true"),
            (.touch, "trackpad started (status 0): 122.0 × 74.0 mm, built-in, family 105"),
            (.tap, "click tap installed"),
            (.engine, "touch 3 down in right edge"),
            (.engine, "touch 3: slide began on right edge"),
            (.action, "Right edge slide → Volume, starting at 48 %"),
            (.system, "Volume 49 %"),
            (.system, "Volume 55 %"),
            (.system, "Volume 62 %"),
            (.engine, "touch 3: slide ended on right edge"),
            (.action, "Right edge slide ended at 62 %"),
            (.engine, "touch 5 down in right edge, topRight corner"),
            (.engine, "topRight corner: hit 1 of 2"),
            (.engine, "click swallowed: echo of the topRight corner tap"),
            (.engine, "topRight corner: hit 2 of 2"),
            (.action, "Top-right corner → Mute Sound: done"),
            (.engine, "touch 8 down in top edge, topLeft corner"),
            (.engine, "touch 8: no slide, palm-sized contact"),
            (.engine, "topLeft corner: tap ignored, palm-sized contact"),
            (.touch, "simulating “Slow drift along the right edge”"),
            (.engine, "simulated: no gesture recognized"),
        ]
        let store = LogStore()
        let start = Date(timeIntervalSinceReferenceDate: 819_300_000)
        for (index, line) in lines.enumerated() {
            store.append(time: start.addingTimeInterval(Double(index) * 0.731), category: line.0, message: line.1)
        }
        return store
    }

    /// The console's two pieces of real logic, checked every time its snapshots are listed.
    private static func selfCheck() {
        assert(ConsoleGlossaryView.blocks(of: "one\ntwo\n\n- a\n- b\n\nthree")
            == [.paragraph("one two"), .bullet("a"), .bullet("b"), .paragraph("three")])
        assert(ConsoleSimulation.lines(for: [.slideBegan(.right, position: 0.2),
                                             .slideChanged(.right, delta: 0.1, position: 0.3),
                                             .slideChanged(.right, delta: 0.1, position: 0.4),
                                             .slideEnded(.right), .cornerTriggered(.topLeft)]).count == 4)
    }
}
#endif
