#if DEBUG
import KnurlCore
import SwiftUI

/// Every output on a button: levels, corner actions, the HUD and haptics, with no gesture involved.
/// Whatever is fired here also leaves a line in the log, so the diagnostic report records the session.
struct ConsoleControlsView: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var permissions: Permissions

    private static let targets: [EdgeTarget] = [.volume, .brightness, .keyboard]
    private static let actions = CornerAction.Kind.allCases.filter { $0 != .none && $0.action() != nil }
    /// The actuation IDs the firmware is known to answer to.
    private static let knownIDs: [Int32] = [1, 2, 3, 4, 5, 6, 15, 16]
    /// Haptics play this long after the click, so the click's own tap is over and the finger is still resting on the pad.
    private static let hapticDelay = 0.5

    // Real values while the tab is on show; fixed samples in snapshots, which must not read or move anything.
    @State private var levels: [EdgeTarget: Double] = Snapshot.isRendering ? [.volume: 0.62, .brightness: 0.8, .keyboard: 0.35] : [:]
    @State private var muted: Bool? = Snapshot.isRendering ? false : nil
    @State private var backlightSuppressed = Snapshot.isRendering
    @State private var dragging: EdgeTarget?
    @State private var outcomes: [CornerAction.Kind: Actions.Outcome] =
        Snapshot.isRendering ? [.mute: .init(ok: true, label: "Muted", symbol: "speaker.slash.fill")] : [:]
    @State private var confirmingLock = false
    @State private var actuationIDs = Haptics.actuationIDs
    @State private var rawID: Int32 = 4
    @State private var lastFire: (id: Int32, accepted: Bool)? = Snapshot.isRendering ? (4, true) : nil

    var body: some View {
        ScrollView {
            HStack(alignment: .top, spacing: Theme.Space.l) {
                VStack(spacing: Theme.Space.l) {
                    levelsPanel
                    actionsPanel
                }
                VStack(spacing: Theme.Space.l) {
                    hudPanel
                    hapticsPanel
                }
            }
            .padding(Theme.Space.l)
        }
        .consolePolling(every: 0.5) { refresh() }
        .confirmationDialog("Lock the screen now?", isPresented: $confirmingLock) {
            Button("Lock Screen") { run(.lockScreen) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The screen locks at once and you sign in again to get back.")
        }
    }

    // MARK: Levels

    private var levelsPanel: some View {
        ConsolePanel("Levels") {
            levelRow(.volume)
            ConsoleRule()
            HStack(spacing: Theme.Space.s) {
                symbol("speaker.slash.fill")
                title("Muted")
                Spacer(minLength: Theme.Space.s)
                if let muted {
                    Toggle("Muted", isOn: Binding(get: { muted }, set: { setMuted($0) }))
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .labelsHidden()
                        .tint(Theme.Palette.accent)
                } else {
                    note("unavailable")
                }
            }
            .modifier(Row())
            ConsoleRule()
            levelRow(.brightness)
            ConsoleRule()
            levelRow(.keyboard)
            if backlightSuppressed {
                note("Backlight suppressed by ambient light: writes succeed but nothing lights up", tone: .warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 28)
                    .padding(.horizontal, Theme.Space.m)
                    .padding(.bottom, Theme.Space.s)
            }
        }
    }

    private func levelRow(_ target: EdgeTarget) -> some View {
        HStack(spacing: Theme.Space.s) {
            symbol(target.symbol)
            title(target.title)
                .frame(width: 128, alignment: .leading)
            if let level = levels[target] {
                Slider(value: Binding(get: { level }, set: { set(target, to: $0) }), in: 0...1) { editing in
                    dragging = editing ? target : nil
                    if !editing { Log.add(.system, "console: \(target.title) set to \(Console.percent(levels[target] ?? level))") }
                }
                .controlSize(.small)
                .tint(Theme.Palette.textSecondary)
                Text(Console.percent(level))
                    .font(Theme.Typeface.mono(11))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .frame(width: 44, alignment: .trailing)
            } else {
                Spacer(minLength: Theme.Space.s)
                note("unavailable")
            }
        }
        .modifier(Row())
    }

    private func refresh() {
        // The slider being dragged is ahead of the system; leave it alone until it is let go.
        for target in Self.targets where target != dragging {
            levels[target] = SystemLevels.get(target)
        }
        muted = Audio.isMuted
        backlightSuppressed = KeyboardLight.isSuppressedByAmbientLight
    }

    private func set(_ target: EdgeTarget, to level: Double) {
        // A drag reports far more positions than are worth writing to the system.
        let current = levels[target] ?? -1
        guard level != current, abs(level - current) >= 0.004 || level == 0 || level == 1 else { return }
        SystemLevels.set(target, level)
        levels[target] = level
    }

    private func setMuted(_ muted: Bool) {
        let ok = Audio.setMuted(muted)
        Log.add(.system, "console: mute \(muted ? "on" : "off")" + (ok ? "" : " (write failed)"))
        self.muted = Audio.isMuted
    }

    // MARK: Corner actions

    private var actionsPanel: some View {
        ConsolePanel("Corner actions") {
            ConsoleRows(items: Self.actions) { kind in
                HStack(spacing: Theme.Space.s) {
                    symbol(kind.symbol)
                    title(kind.title)
                    Spacer(minLength: Theme.Space.s)
                    if let outcome = outcomes[kind] {
                        note(outcome.label, tone: outcome.ok ? .good : .warning)
                    } else if kind.needsAccessibility, !permissions.accessibility {
                        note("needs Accessibility", tone: .warning)
                    } else if kind == .closeWindow {
                        note("closes the front window: this one")
                    }
                    Button("Run") {
                        if kind == .lockScreen { confirmingLock = true } else { run(kind) }
                    }
                    .buttonStyle(ConsoleButtonStyle())
                }
                .modifier(Row())
            }
        }
    }

    private func run(_ kind: CornerAction.Kind) {
        guard let action = kind.action() else { return }
        let outcome = Actions.perform(action)
        outcomes[kind] = outcome
        Log.add(.action, "console: \(kind.title): " + (outcome.ok ? "done" : outcome.label))
        if kind == .mute { muted = Audio.isMuted }
    }

    // MARK: HUD

    private var hudPanel: some View {
        ConsolePanel("HUD") {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack(spacing: Theme.Space.s) {
                    title("Meter")
                        .frame(width: 48, alignment: .leading)
                    ForEach(PadEdge.allCases, id: \.self) { edge in
                        Button(edge.rawValue.capitalized) { showMeter(on: edge) }
                            .buttonStyle(ConsoleButtonStyle())
                    }
                }
                HStack(alignment: .top, spacing: Theme.Space.s) {
                    title("Toast")
                        .frame(width: 48, height: 24, alignment: .leading)
                    // Laid out like the corners they light up.
                    Grid(alignment: .leading, horizontalSpacing: Theme.Space.s, verticalSpacing: Theme.Space.s) {
                        GridRow {
                            toastButton(.topLeft)
                            toastButton(.topRight)
                        }
                        GridRow {
                            toastButton(.bottomLeft)
                            toastButton(.bottomRight)
                        }
                    }
                }
                note("Sample values, on the screen the pointer is on. Nothing on the system changes")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Theme.Space.m)
        }
    }

    private func toastButton(_ corner: PadCorner) -> some View {
        Button(corner.title.replacingOccurrences(of: " corner", with: "")) {
            // The corner's own action if it has one, so the toast reads as it would after a real tap.
            let action = store.settings[corner]
            HUD.shared.toast(corner: corner, symbol: action == .none ? "hand.tap.fill" : action.symbol,
                             label: action == .none ? corner.title : action.title)
            Log.add(.action, "console: HUD toast, \(corner.title)")
        }
        .buttonStyle(ConsoleButtonStyle())
    }

    /// Begins at 30 %, climbs to 70 % over half a second, then ends, as a short slide would.
    private func showMeter(on edge: PadEdge) {
        let target = store.settings[edge] == .off ? EdgeTarget.volume : store.settings[edge]
        HUD.shared.beginMeter(target: target, edge: edge, level: 0.3, muted: false)
        for step in 1...10 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2 + Double(step) * 0.05) {
                HUD.shared.updateMeter(level: 0.3 + Double(step) * 0.04, overshoot: 0, muted: false)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { HUD.shared.endMeter() }
        Log.add(.action, "console: HUD meter, \(edge.title), \(target.title)")
    }

    // MARK: Haptics

    private var hapticsPanel: some View {
        ConsolePanel("Haptics") {
            if !store.settings.haptics {
                note("Haptics are off in Settings, so the four ticks stay silent. Fire still plays", tone: .warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Theme.Space.m)
                    .padding(.vertical, Theme.Space.s)
                ConsoleRule()
            }
            ConsoleRows(items: Haptics.Tick.allCases) { tick in
                HStack(spacing: Theme.Space.s) {
                    Text(tick.rawValue)
                        .font(Theme.Typeface.mono(12))
                        .foregroundStyle(Theme.Palette.textPrimary)
                        .frame(width: 52, alignment: .leading)
                    note(Self.meaning(of: tick))
                    Spacer(minLength: Theme.Space.s)
                    Stepper(value: Binding(get: { actuationIDs[tick] ?? 0 }, set: { setID($0, for: tick) }), in: 0...127) {
                        Text("ID \(actuationIDs[tick] ?? 0)")
                            .font(Theme.Typeface.mono(11))
                            .foregroundStyle(Theme.Palette.textPrimary)
                    }
                    .controlSize(.small)
                    Button("Play") { play(tick) }
                        .buttonStyle(ConsoleButtonStyle())
                }
                .modifier(Row())
            }
            ConsoleRule()
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack(spacing: Theme.Space.xs) {
                    title("Fire ID")
                        .frame(width: 56, alignment: .leading)
                    ForEach(Self.knownIDs, id: \.self) { id in
                        Button("\(id)") { fire(id) }
                            .buttonStyle(ConsoleButtonStyle())
                    }
                }
                HStack(spacing: Theme.Space.s) {
                    title("Any ID")
                        .frame(width: 56, alignment: .leading)
                    Stepper(value: $rawID, in: 0...127) {
                        TextField("ID", value: $rawID, format: .number)
                            .textFieldStyle(.plain)
                            .font(Theme.Typeface.mono(12))
                            .multilineTextAlignment(.trailing)
                            .padding(.horizontal, 6)
                            .frame(width: 44, height: 24)
                            .background(Theme.Palette.background, in: RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous).strokeBorder(Theme.Palette.hairline))
                    }
                    .controlSize(.small)
                    Button("Fire") { fire(rawID) }
                        .buttonStyle(ConsoleButtonStyle())
                    if let lastFire {
                        note("ID \(lastFire.id) " + (lastFire.accepted ? "accepted" : "refused, public haptic instead"),
                             tone: lastFire.accepted ? .good : .warning)
                    }
                }
                HStack(spacing: Theme.Space.s) {
                    Text(mapping)
                        .font(Theme.Typeface.mono(11))
                        .foregroundStyle(Theme.Palette.textPrimary)
                        .textSelection(.enabled)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    ConsoleConfirmingButton(title: "Copy") { Console.copy(mapping) }
                }
                note("Everything here plays half a second after the click, so the click's own tap does not mask it. Keep the finger resting")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Theme.Space.m)
        }
    }

    /// The tick-to-ID table as it would be written in `Haptics.actuationIDs`, ready to paste back.
    private var mapping: String {
        "[" + Haptics.Tick.allCases.map { ".\($0.rawValue): \(actuationIDs[$0] ?? 0)" }.joined(separator: ", ") + "]"
    }

    private static func meaning(of tick: Haptics.Tick) -> String {
        switch tick {
        case .begin: "slide took over"
        case .detent: "crossed 10 %"
        case .limit: "hit 0 or 100 %"
        case .action: "corner fired"
        }
    }

    private func setID(_ id: Int32, for tick: Haptics.Tick) {
        actuationIDs[tick] = id
        Haptics.actuationIDs[tick] = id
        Log.add(.action, "console: \(tick.rawValue) tick now plays actuation \(id)")
    }

    private func play(_ tick: Haptics.Tick) {
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.hapticDelay) {
            Haptics.tick(tick)
            Log.add(.action, "console: \(tick.rawValue) tick, actuation \(Haptics.actuationIDs[tick] ?? 0)"
                + (Haptics.enabled ? "" : " (haptics are off, nothing played)"))
        }
    }

    private func fire(_ id: Int32) {
        lastFire = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.hapticDelay) {
            let accepted = Haptics.fire(actuationID: id)
            lastFire = (id, accepted)
            Log.add(.action, "console: actuation \(id) " + (accepted ? "accepted" : "refused, public haptic played instead"))
        }
    }

    // MARK: Row parts

    private struct Row: ViewModifier {
        func body(content: Content) -> some View {
            content
                .padding(.horizontal, Theme.Space.m)
                .frame(height: 32)
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Theme.Palette.textSecondary)
            .frame(width: 20)
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(Theme.Typeface.body)
            .foregroundStyle(Theme.Palette.textPrimary)
            .lineLimit(1)
    }

    private func note(_ text: String, tone: ConsoleTone = .quiet) -> some View {
        Text(text)
            .font(Theme.Typeface.caption)
            .foregroundStyle(tone.color)
    }
}
#endif
