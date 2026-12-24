#if DEBUG
import AppKit
import KnurlCore
import SwiftUI

// Parts shared by the debug console's tabs. Developer builds only.

enum Console {
    /// "62 %", the way the log writes a level.
    static func percent(_ level: Double) -> String {
        "\(Int((level * 100).rounded())) %"
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

// MARK: Running only while someone is looking

private struct ConsoleIsVisibleKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// False while the console window is closed, minimized or completely covered. Repeating work pauses then.
    var consoleIsVisible: Bool {
        get { self[ConsoleIsVisibleKey.self] }
        set { self[ConsoleIsVisibleKey.self] = newValue }
    }
}

private struct ConsolePolling: ViewModifier {
    let interval: TimeInterval
    let action: () -> Void
    @Environment(\.consoleIsVisible) private var visible

    func body(content: Content) -> some View {
        content
            .onAppear { if !Snapshot.isRendering { action() } }
            .task(id: visible) {
                guard visible, !Snapshot.isRendering else { return }
                while true {
                    try? await Task.sleep(for: .seconds(interval))
                    if Task.isCancelled { return }
                    action()
                }
            }
    }
}

extension View {
    /// Runs `action` on the main thread when this view appears and then every `interval` seconds,
    /// for as long as the view is in its tab and the console window can be seen. Never while rendering snapshots.
    func consolePolling(every interval: TimeInterval, _ action: @escaping () -> Void) -> some View {
        modifier(ConsolePolling(interval: interval, action: action))
    }
}

/// The live trackpad drawing. Touches stream in only while the console window can be seen.
struct ConsoleTrackpad: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var feed: TouchFeed

    var body: some View {
        TrackpadView(settings: store.settings, geometry: feed.geometry, touches: feed.touches,
                     slide: feed.slide, corners: feed.corners, showsInactiveZones: true)
            .watchingTouches()
    }
}

// MARK: Surfaces

/// A hairline between rows.
struct ConsoleRule: View {
    var body: some View {
        Rectangle().fill(Theme.Palette.hairline).frame(height: 1)
    }
}

/// A titled group on a surface. `accessory` sits at the right of the title.
struct ConsolePanel<Accessory: View, Content: View>: View {
    private let title: String
    private let accessory: Accessory
    private let content: Content

    init(_ title: String, @ViewBuilder accessory: () -> Accessory, @ViewBuilder content: () -> Content) {
        self.title = title
        self.accessory = accessory()
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Theme.Space.s) {
                Text(title)
                    .font(Theme.Typeface.caption)
                    .foregroundStyle(Theme.Palette.textSecondary)
                Spacer(minLength: 0)
                accessory
            }
            .padding(.horizontal, Theme.Space.m)
            .frame(height: 28)
            ConsoleRule()
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Palette.surface, in: shape)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Theme.Palette.hairline))
    }
}

extension ConsolePanel where Accessory == EmptyView {
    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.init(title, accessory: { EmptyView() }, content: content)
    }
}

/// Rows with a hairline between each pair.
struct ConsoleRows<Item: Hashable, Row: View>: View {
    let items: [Item]
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element) { index, item in
                if index > 0 { ConsoleRule() }
                row(item)
            }
        }
    }
}

// MARK: Readouts

/// What a value is saying, as a colour.
enum ConsoleTone {
    case plain, quiet, good, warning, active

    var color: Color {
        switch self {
        case .plain: Theme.Palette.textPrimary
        case .quiet: Theme.Palette.textSecondary
        case .good: Theme.Palette.positive
        case .warning: Theme.Palette.warning
        case .active: Theme.Palette.accent
        }
    }
}

/// One line of a readout: a quiet label, then a monospaced value.
struct ConsoleReadout: View {
    let label: String
    let value: String
    var tone = ConsoleTone.plain
    var labelWidth: CGFloat = 88

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
            Text(label)
                .font(Theme.Typeface.caption)
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: labelWidth, alignment: .leading)
            Text(value)
                .font(Theme.Typeface.mono(11))
                .foregroundStyle(tone.color)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 3)
    }
}

// MARK: Controls

/// The console's compact button: 24 points tall where the app's own are 30. `active` marks a state that is on.
struct ConsoleButtonStyle: ButtonStyle {
    var active = false

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, active: active)
    }

    private struct Face: View {
        let configuration: Configuration
        let active: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous)
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .foregroundStyle(isEnabled ? Theme.Palette.textPrimary : Theme.Palette.textTertiary)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(shape.fill(Theme.Palette.surfaceRaised))
                .overlay(shape.fill(Theme.Palette.accent.opacity(active ? 0.16 : 0)))
                .overlay(shape.strokeBorder(active ? Theme.Palette.accent.opacity(0.8) : Theme.Palette.hairline))
                .contentShape(shape)
                .opacity(configuration.isPressed ? 0.7 : 1)
        }
    }
}

/// A button that says so for a moment once it has done its job.
struct ConsoleConfirmingButton: View {
    let title: String
    var done = "Copied"
    let action: () -> Void

    @State private var confirmed = false

    var body: some View {
        Button {
            action()
            confirmed = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { confirmed = false }
        } label: {
            // Both labels are laid out, so the button keeps one width.
            ZStack {
                Text(title).opacity(confirmed ? 0 : 1)
                Text(done).foregroundStyle(Theme.Palette.positive).opacity(confirmed ? 1 : 0)
            }
        }
        .buttonStyle(ConsoleButtonStyle())
    }
}

/// A one-line text field with a leading symbol, for filters and searches.
struct ConsoleField: View {
    let prompt: String
    let symbol: String
    @Binding var text: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous)
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.Palette.textSecondary)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(Theme.Typeface.body)
                .foregroundStyle(Theme.Palette.textPrimary)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.Palette.textSecondary)
                }
                .buttonStyle(.plain)
                .help("Clear")
            }
        }
        .padding(.horizontal, Theme.Space.s)
        .frame(height: 24)
        .background(shape.fill(Theme.Palette.surface))
        .overlay(shape.strokeBorder(Theme.Palette.hairline))
    }
}
#endif
