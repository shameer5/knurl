#if DEBUG
import KnurlCore
import SwiftUI

/// Exactly what the trackpad reports right now, and what the touch bridge makes of it.
struct ConsoleLiveView: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var feed: TouchFeed

    @State private var status = Snapshot.isRendering ? ConsoleLiveView.sampleStatus : ConsoleLiveView.emptyStatus
    /// Frames per second between the last two polls.
    @State private var frameRate = Snapshot.isRendering ? 118.0 : 0
    @State private var previous: (frames: Int, time: Double)?

    var body: some View {
        GeometryReader { proxy in
            let ratio = feed.geometry.widthMM / feed.geometry.heightMM
            // As wide as the bridge panel allows, but never so tall that the touch table is squeezed out.
            let padHeight = max(120, min((proxy.size.width - 280 - Theme.Space.l) / ratio, proxy.size.height * 0.48))
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                HStack(alignment: .top, spacing: Theme.Space.l) {
                    ConsoleTrackpad(store: store, feed: feed)
                        .frame(width: padHeight * ratio, height: padHeight)
                    bridgePanel
                        .frame(height: padHeight)
                }
                touchesPanel
                checksPanel
            }
        }
        .padding(Theme.Space.l)
        .consolePolling(every: 0.25) { poll() }
    }

    // MARK: Bridge

    private var bridgePanel: some View {
        ConsolePanel("Touch bridge") {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ConsoleReadout(label: "Framework", value: status.frameworkLoaded ? "loaded" : "not loaded",
                                   tone: status.frameworkLoaded ? .good : .warning)
                    ConsoleReadout(label: "Trackpads", value: status.pads.isEmpty ? "none found" : "\(status.pads.count) found",
                                   tone: status.pads.isEmpty ? .warning : .plain)
                    ForEach(Array(status.pads.enumerated()), id: \.offset) { index, pad in
                        ConsoleReadout(label: "Pad \(index + 1)",
                                       value: String(format: "%.1f × %.1f mm, %@, family %d", pad.geometry.widthMM, pad.geometry.heightMM,
                                                     pad.builtIn ? "built-in" : "external", pad.family))
                        ConsoleReadout(label: "Recognizer", value: pad.engineSummary, tone: pad.engineSummary == "idle" ? .quiet : .plain)
                    }
                    ConsoleReadout(label: "Frames", value: "\(status.frameCount.formatted())  (\(Int(frameRate.rounded()))/s)")
                    ConsoleReadout(label: "Last frame", value: status.lastFrameAge.map { String(format: "%.1f s ago", $0) } ?? "never",
                                   tone: status.lastFrameAge == nil ? .quiet : .plain)
                    ConsoleReadout(label: "Malformed", value: "\(status.malformedFrames.formatted()) frames",
                                   tone: status.malformedFrames > 0 ? .warning : .plain)
                    ConsoleReadout(label: "Slide", value: feed.slide.map { "\($0.edge.rawValue) edge → \($0.target.title) \(Console.percent($0.level))" } ?? "none",
                                   tone: feed.slide == nil ? .quiet : .active)
                }
                .padding(.horizontal, Theme.Space.m)
                .padding(.vertical, Theme.Space.s)
            }
        }
    }

    private func poll() {
        let now = ProcessInfo.processInfo.systemUptime
        let fresh = MultitouchBridge.shared.status
        if let previous, now > previous.time {
            frameRate = Double(fresh.frameCount - previous.frames) / (now - previous.time)
        }
        previous = (fresh.frameCount, now)
        status = fresh
    }

    // MARK: Touches

    private enum Column: CaseIterable {
        case id, state, x, y, size, major, minor, corner, edges

        var title: String {
            switch self {
            case .id: "id"
            case .state: "state"
            case .x: "x"
            case .y: "y"
            case .size: "size"
            case .major: "major mm"
            case .minor: "minor mm"
            case .corner: "corner"
            case .edges: "edges"
            }
        }

        /// The last column takes what is left.
        var width: CGFloat? {
            switch self {
            case .id: 32
            case .state: 112
            case .x, .y, .size: 52
            case .major, .minor: 64
            case .corner: 124
            case .edges: nil
            }
        }

        var alignment: Alignment {
            switch self {
            case .id, .x, .y, .size, .major, .minor: .trailing
            case .state, .corner, .edges: .leading
            }
        }
    }

    private var touchesPanel: some View {
        let touches = feed.touches.sorted { $0.id < $1.id }
        let config = store.settings.engineConfig(geometry: feed.geometry)
        return ConsolePanel("Touches") {
            Text("\(touches.count) reported, \(touches.filter(\.isContact).count) in contact")
                .font(Theme.Typeface.mono(11))
                .foregroundStyle(Theme.Palette.textSecondary)
        } content: {
            HStack(spacing: Theme.Space.m) {
                ForEach(Column.allCases, id: \.self) { column in
                    cell(Text(column.title), column)
                }
            }
            .font(Theme.Typeface.caption)
            .foregroundStyle(Theme.Palette.textSecondary)
            .padding(.horizontal, Theme.Space.m)
            .frame(height: 24)
            ConsoleRule()
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(touches) { touch in
                        row(touch, config: config)
                    }
                    if touches.isEmpty {
                        Text("Nothing on the trackpad")
                            .font(Theme.Typeface.mono(11))
                            .foregroundStyle(Theme.Palette.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Theme.Space.m)
                            .frame(height: 20)
                    }
                }
                .padding(.vertical, Theme.Space.xs)
            }
        }
    }

    private func row(_ touch: RawTouch, config: EngineConfig) -> some View {
        let corner = config.corner(atX: touch.x, y: touch.y)
        let edges = config.edges(atX: touch.x, y: touch.y)
        let isPalm = touch.majorAxisMM > config.maxFingerMajorAxisMM
        return HStack(spacing: Theme.Space.m) {
            cell(Text("\(touch.id)"), .id)
            cell(Text("\(touch.state) \(Self.stateName(touch.state))"), .state)
            cell(Text(String(format: "%.3f", touch.x)), .x)
            cell(Text(String(format: "%.3f", touch.y)), .y)
            cell(Text(String(format: "%.3f", touch.size)), .size)
            cell(Text(String(format: "%.1f", touch.majorAxisMM)).foregroundStyle(isPalm ? Theme.Palette.warning : Theme.Palette.textPrimary), .major)
            cell(Text(String(format: "%.1f", touch.minorAxisMM)), .minor)
            cell(Text(Self.zones(corner.map { [($0.rawValue, config.activeCorners.contains($0))] } ?? [])), .corner)
            cell(Text(Self.zones(edges.map { ($0.rawValue, config.activeEdges.contains($0)) })), .edges)
        }
        .font(Theme.Typeface.mono(11))
        // Hovering and lifting fingers are reported too; only contacts are drawn and recognized.
        .foregroundStyle(touch.isContact ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
        .padding(.horizontal, Theme.Space.m)
        .frame(height: 20)
    }

    private func cell(_ text: Text, _ column: Column) -> some View {
        text
            .lineLimit(1)
            .frame(width: column.width, alignment: column.alignment)
            .frame(maxWidth: column.width == nil ? .infinity : nil, alignment: column.alignment)
    }

    static func stateName(_ state: Int32) -> String {
        switch state {
        case 1, 2: "hovering"
        case 3: "touching down"
        case 4: "touching"
        case 5: "lifting"
        case 6, 7: "leaving"
        default: "not tracking"
        }
    }

    /// Zone names in the recognizer's own words; a zone that is switched off says so and is dimmed.
    private static func zones(_ zones: [(name: String, isOn: Bool)]) -> AttributedString {
        guard !zones.isEmpty else { return AttributedString("–") }
        var text = AttributedString()
        for (index, zone) in zones.enumerated() {
            if index > 0 { text += AttributedString(", ") }
            var part = AttributedString(zone.isOn ? zone.name : "\(zone.name) (off)")
            if !zone.isOn { part.foregroundColor = Theme.Palette.textTertiary }
            text += part
        }
        return text
    }

    // MARK: Checks

    private var checksPanel: some View {
        let palm = Int(store.settings.engineConfig(geometry: feed.geometry).maxFingerMajorAxisMM)
        return ConsolePanel("Check by hand") {
            HStack(alignment: .top, spacing: Theme.Space.xl) {
                check(1, "Touch the edge nearest the keyboard: y should read near 1")
                check(2, "Rest a palm: major axis should exceed about \(palm) mm, shown in amber")
                check(3, "Frame count should climb while a finger is down")
            }
            .padding(.horizontal, Theme.Space.m)
            .padding(.vertical, Theme.Space.s)
        }
    }

    private func check(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
            Text("\(number)")
                .font(Theme.Typeface.mono(11))
                .foregroundStyle(Theme.Palette.textSecondary)
            Text(text)
                .font(Theme.Typeface.body)
                .foregroundStyle(Theme.Palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Samples

    private static let emptyStatus = MultitouchBridge.Status(frameworkLoaded: false, pads: [], frameCount: 0,
                                                             lastFrameAge: nil, malformedFrames: 0)

    /// Shown in snapshots, where the real bridge is not running.
    private static let sampleStatus = MultitouchBridge.Status(
        frameworkLoaded: true,
        pads: [.init(geometry: .fallback, builtIn: true, family: 105, deviceID: 0, engineSummary: "sliding right")],
        frameCount: 18_244, lastFrameAge: 0, malformedFrames: 0)
}
#endif
