#if DEBUG
import KnurlCore
import SwiftUI

/// Plays simulator scripts one at a time and keeps what each returned.
/// Owned by the console's root, so a script that is still playing survives a visit to another tab.
final class ConsoleSimulation: ObservableObject {
    @Published private(set) var playing: Simulator.Script?
    @Published private(set) var results: [Simulator.Script: [EngineEvent]] = [:]

    init() {
        guard Snapshot.isRendering else { return }
        // Sample results for snapshots: the recognizer alone with no router behind it, so nothing on the system moves.
        for script in [Simulator.Script.rightEdgeUp, .topEdgeLeft, .doubleTapTopRight, .palmDrift, .twoFingers] {
            let engine = GestureEngine(config: KnurlSettings().engineConfig(geometry: .fallback))
            results[script] = Simulator.frames(for: script).enumerated().flatMap { index, frame in
                engine.process(frame, time: Double(index) * 0.01)
            }
        }
    }

    func play(_ script: Simulator.Script, settings: KnurlSettings) {
        guard playing == nil else { return }
        playing = script
        Simulator.play(script, settings: settings) { [weak self] events in
            self?.results[script] = events
            self?.playing = nil
        }
    }

    /// Events as short lines. A run of slide changes on one edge becomes a single line with its count and sum.
    static func lines(for events: [EngineEvent]) -> [String] {
        var lines: [String] = []
        var run: (edge: PadEdge, count: Int, total: Double, position: Double)?
        func closeRun() {
            guard let finished = run else { return }
            lines.append(String(format: "slideChanged %@ × %d, delta %+.3f in all, position %.2f",
                                finished.edge.rawValue, finished.count, finished.total, finished.position))
            run = nil
        }
        for event in events {
            switch event {
            case let .slideChanged(edge, delta, position):
                if let current = run, current.edge != edge { closeRun() }
                run = (edge, (run?.count ?? 0) + 1, (run?.total ?? 0) + delta, position)
            case let .slideBegan(edge, position):
                closeRun()
                lines.append(String(format: "slideBegan %@, position %.2f", edge.rawValue, position))
            case let .slideEnded(edge):
                closeRun()
                lines.append("slideEnded \(edge.rawValue)")
            case let .cornerTriggered(corner):
                closeRun()
                lines.append("cornerTriggered \(corner.rawValue)")
            }
        }
        closeRun()
        return lines
    }
}

/// Scripted fingers, played through the real recognizer and router.
struct ConsoleSimulateView: View {
    @ObservedObject var store: SettingsStore
    let feed: TouchFeed
    @ObservedObject var simulation: ConsoleSimulation

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.l) {
            ConsolePanel("Scripts") {
                ScrollView {
                    ConsoleRows(items: Simulator.Script.allCases) { script in
                        row(script)
                    }
                }
            }
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                ConsoleTrackpad(store: store, feed: feed)
                ConsolePanel("Before you play") {
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        note("Scripts run at real speed through the real router. Fingers show on the trackpad above, and levels and corner actions really happen.")
                        note("A slide script moves its level by about half the range. A double tap runs that corner's action.")
                        note("The full automated check runs from a terminal:")
                        Text("Knurl --selftest")
                            .font(Theme.Typeface.mono(11))
                            .foregroundStyle(Theme.Palette.textPrimary)
                            .textSelection(.enabled)
                    }
                    .padding(Theme.Space.m)
                }
            }
            .frame(width: 300)
        }
        .padding(Theme.Space.l)
    }

    private func row(_ script: Simulator.Script) -> some View {
        let isPlaying = simulation.playing == script
        return HStack(alignment: .top, spacing: Theme.Space.m) {
            Button {
                simulation.play(script, settings: store.settings)
            } label: {
                ZStack {
                    Text("Play").opacity(isPlaying ? 0 : 1)
                    Text("Playing").opacity(isPlaying ? 1 : 0)
                }
            }
            .buttonStyle(ConsoleButtonStyle(active: isPlaying))
            .disabled(simulation.playing != nil)
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                    Text(script.rawValue)
                        .font(Theme.Typeface.body)
                        .foregroundStyle(Theme.Palette.textPrimary)
                    if script.shouldBeIgnored {
                        Text("should be ignored")
                            .font(Theme.Typeface.caption)
                            .foregroundStyle(Theme.Palette.textSecondary)
                    }
                }
                .frame(minHeight: 24)
                if let events = simulation.results[script] {
                    verdict(script, events)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Theme.Space.m)
        .padding(.vertical, Theme.Space.s)
    }

    @ViewBuilder private func verdict(_ script: Simulator.Script, _ events: [EngineEvent]) -> some View {
        Group {
            if script.shouldBeIgnored {
                Text(events.isEmpty ? "ignored, as expected" : "fired but should not have")
                    .foregroundStyle(events.isEmpty ? Theme.Palette.positive : Theme.Palette.warning)
            } else if events.isEmpty {
                Text("no events: nothing was recognized")
                    .foregroundStyle(Theme.Palette.warning)
            }
            ForEach(Array(ConsoleSimulation.lines(for: events).enumerated()), id: \.offset) { _, line in
                Text(line)
                    .foregroundStyle(Theme.Palette.textPrimary)
            }
        }
        .font(Theme.Typeface.mono(11))
        .textSelection(.enabled)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Theme.Typeface.caption)
            .foregroundStyle(Theme.Palette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
#endif
