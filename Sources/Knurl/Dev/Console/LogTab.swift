#if DEBUG
import SwiftUI

/// The running commentary: every decision the app logged, newest at the bottom.
struct ConsoleLogView: View {
    /// What the tab is showing. Kept by the console's root so it survives a visit to another tab.
    struct Filter {
        /// Empty means every category.
        var categories: Set<Log.Category> = []
        var text = ""
        /// The lines as they were when the view was paused; nil while it follows the live log.
        var frozen: [LogLine]?
    }

    @ObservedObject var log: LogStore
    @Binding var filter: Filter

    var body: some View {
        let lines = visibleLines
        VStack(spacing: 0) {
            toolbar(lines)
            ConsoleRule()
            list(lines)
            ConsoleRule()
            footer(lines)
        }
    }

    private var isPaused: Bool { filter.frozen != nil }

    private var visibleLines: [LogLine] {
        let source = filter.frozen ?? log.lines
        let text = filter.text.trimmingCharacters(in: .whitespaces)
        guard !filter.categories.isEmpty || !text.isEmpty else { return source }
        return source.filter { line in
            (filter.categories.isEmpty || filter.categories.contains(line.category))
                && (text.isEmpty || line.message.localizedCaseInsensitiveContains(text))
        }
    }

    // MARK: Toolbar

    private func toolbar(_ lines: [LogLine]) -> some View {
        HStack(spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.xs) {
                ForEach(Log.Category.allCases) { category in
                    let isOn = filter.categories.contains(category)
                    Button(category.rawValue) {
                        if isOn { filter.categories.remove(category) } else { filter.categories.insert(category) }
                    }
                    .buttonStyle(ConsoleButtonStyle(active: isOn))
                    .help("Show only the chosen categories. With none chosen, all are shown")
                }
            }
            ConsoleField(prompt: "Filter messages", symbol: "line.3.horizontal.decrease", text: $filter.text)
                .frame(minWidth: 120, maxWidth: 280)
            Spacer(minLength: 0)
            Button {
                filter.frozen = isPaused ? nil : log.lines
            } label: {
                ZStack {
                    Text("Pause").opacity(isPaused ? 0 : 1)
                    Text("Resume").opacity(isPaused ? 1 : 0)
                }
            }
            .buttonStyle(ConsoleButtonStyle(active: isPaused))
            .help("Pause holds the list still. Lines keep arriving and show again on Resume")
            ConsoleConfirmingButton(title: "Copy") {
                Console.copy(lines.map(\.text).joined(separator: "\n"))
            }
            .help("Copy the lines shown")
            Button("Clear") {
                log.clear()
                if isPaused { filter.frozen = [] }
            }
            .buttonStyle(ConsoleButtonStyle())
        }
        .padding(.horizontal, Theme.Space.l)
        .frame(height: 44)
    }

    // MARK: Lines

    private func list(_ lines: [LogLine]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(lines) { line in
                        ConsoleLogRow(line: line)
                    }
                }
                .padding(.vertical, Theme.Space.s)
            }
            .onAppear { follow(lines, with: proxy) }
            // Paused lines are frozen, so their last id stops changing and the list stays where it is.
            .onChange(of: lines.last?.id) { _, _ in follow(lines, with: proxy) }
            .overlay {
                if lines.isEmpty {
                    Text(log.lines.isEmpty ? "Nothing logged yet" : "No lines match")
                        .font(Theme.Typeface.body)
                        .foregroundStyle(Theme.Palette.textSecondary)
                }
            }
        }
    }

    private func follow(_ lines: [LogLine], with proxy: ScrollViewProxy) {
        if let last = lines.last { proxy.scrollTo(last.id, anchor: .bottom) }
    }

    private func footer(_ lines: [LogLine]) -> some View {
        let total = (filter.frozen ?? log.lines).count
        // Line ids count up by one, so the gap between the newest id and the last frozen one is what arrived since.
        var missed = 0
        if let frozen = filter.frozen, let newest = log.lines.last?.id {
            missed = frozen.last.map { newest - $0.id } ?? log.lines.count
        }
        return HStack(spacing: Theme.Space.s) {
            Text(lines.count == total ? "\(total.formatted()) lines" : "\(lines.count.formatted()) of \(total.formatted()) lines")
                .foregroundStyle(Theme.Palette.textSecondary)
            Spacer(minLength: 0)
            Text(isPaused ? "paused, \(missed.formatted()) new" : "following the newest line")
                .foregroundStyle(isPaused ? Theme.Palette.accent : Theme.Palette.textSecondary)
        }
        .font(Theme.Typeface.mono(11))
        .padding(.horizontal, Theme.Space.l)
        .frame(height: 24)
    }
}

private struct ConsoleLogRow: View {
    let line: LogLine

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
            Text(line.timestamp)
                .foregroundStyle(Theme.Palette.textSecondary)
            Text(line.category.rawValue)
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: 44, alignment: .leading)
            Text(line.message)
                .foregroundStyle(Theme.Palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(Theme.Typeface.mono(11))
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, 2)
    }
}
#endif
