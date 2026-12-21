import KnurlCore
import SwiftUI

// The words for each page. Gesture names and targets come from the settings, so a tour taken after
// the user has changed them still tells the truth.

struct WelcomePage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            Text("Knurl")
                .font(Theme.Typeface.display(64))
                .tracking(-1.5)
                .foregroundStyle(Theme.Palette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Your trackpad's edges become sliders.\nIts corners become buttons.")
                .font(Theme.Typeface.lead)
                .lineSpacing(4)
                .foregroundStyle(Theme.Palette.textSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Hand fitting: the user slides an edge a few times and Knurl sizes its zones to where the finger rode.
struct FitPage: View {
    let settings: KnurlSettings
    @ObservedObject var model: HandFitModel
    /// False while the window is behind another one: nothing is measured there and the gestures are live.
    let isMeasuring: Bool
    var undo: () -> Void

    var body: some View {
        PageWords(title: "Fit it to your hand",
                  lead: "Slide a finger along any edge three times, the way you would to change the volume. Knurl measures where it rides and sizes the edges to match.") {
            ChecklistRow(title: "Slide along an edge", detail: progress, symbol: "ruler",
                         done: model.strokes.count >= HandFit.strokesNeeded)
            if let before = model.before {
                FitCard(before: before, settings: settings, undo: undo)
                    .padding(.top, Theme.Space.s)
            } else {
                Text(isMeasuring ? "Gestures are paused on this page, so no level moves while you slide."
                    : "Click this window to measure. Until then the gestures stay live.")
                    .font(Theme.Typeface.caption)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(OnboardingMotion.still ? nil : Theme.Motion.snappy, value: model.isFitted)
    }

    private var progress: String {
        guard let last = model.strokes.last else { return "None measured yet" }
        let count = model.strokes.count
        return (count < HandFit.strokesNeeded ? "\(count) of \(HandFit.strokesNeeded)" : "\(count) measured")
            + String(format: " · the last rode %.1f mm from the ", last.landingMM) + last.edge.title.lowercased()
    }
}

/// What fitting changed, with a way back.
private struct FitCard: View {
    let before: HandFit
    let settings: KnurlSettings
    var undo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.Palette.positive)
                    .frame(width: 18)
                Text("Fitted to your hand")
                    .foregroundStyle(Theme.Palette.textPrimary)
            }
            .font(Theme.Typeface.heading)

            VStack(spacing: Theme.Space.xs) {
                FitRow(name: "Edge width", value: String(format: "%.1f mm", settings.edgeWidthMM),
                       was: settings.edgeWidthMM == before.edgeWidthMM ? nil : String(format: "%.1f", before.edgeWidthMM))
                FitRow(name: "Palm cut-off", value: String(format: "%.0f mm", settings.palmLimitMM),
                       was: settings.palmLimitMM == before.palmLimitMM ? nil : String(format: "%.0f", before.palmLimitMM))
            }

            HStack(spacing: Theme.Space.m) {
                Button("Undo", action: undo)
                Text("More slides refine it. Both can be changed in Settings.")
                    .font(Theme.Typeface.caption)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, Theme.Space.xs)
        }
        .systemCard()
    }
}

/// One number that fitting set, beside what it was.
private struct FitRow: View {
    let name: String
    let value: String
    /// nil when fitting left it where it was.
    let was: String?
    /// Said in place of "was …" or "unchanged", for a number that is measured and not set.
    var note: String?

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            Text(name).foregroundStyle(Theme.Palette.textSecondary)
            Spacer(minLength: 0)
            Text(note ?? was.map { "was \($0)" } ?? "unchanged").foregroundStyle(Theme.Palette.textTertiary)
            Text(value).monospacedDigit().foregroundStyle(Theme.Palette.textPrimary)
                .frame(width: 64, alignment: .trailing)
        }
        .font(Theme.Typeface.body)
        .accessibilityElement(children: .combine)
    }
}

/// Counts slides along the edges and sets the edge width and the palm cut-off to match them. Main thread only.
final class HandFitModel: ObservableObject {
    @Published private(set) var strokes: [StrokeWatcher.Stroke] = []
    /// The two settings as they were before the first fit, for Undo. nil while fitting has changed nothing.
    @Published private(set) var before: HandFit?
    private var watcher = StrokeWatcher(geometry: .fallback)

    var isFitted: Bool { before != nil }

    /// Feed every touch frame while the fitting page is up.
    func ingest(_ touches: [RawTouch], geometry: PadGeometry, into store: SettingsStore) {
        if watcher.geometry != geometry { watcher = StrokeWatcher(geometry: geometry) }
        guard let stroke = watcher.feed(touches) else { return }
        strokes.append(stroke)
        Haptics.tick(.detent)
        guard let fit = HandFit.from(strokes) else { return }
        var settings = store.settings
        if before == nil { before = HandFit(edgeWidthMM: settings.edgeWidthMM, palmLimitMM: settings.palmLimitMM) }
        settings.edgeWidthMM = fit.edgeWidthMM
        settings.palmLimitMM = fit.palmLimitMM
        store.settings = settings
    }

    /// Measuring stopped. A slide under way is dropped, so a later, unrelated touch cannot finish it.
    func rest() {
        watcher = StrokeWatcher(geometry: watcher.geometry)
    }

    /// Puts both settings back and starts counting again.
    func undo(in store: SettingsStore) {
        guard let before else { return }
        var settings = store.settings
        settings.edgeWidthMM = before.edgeWidthMM
        settings.palmLimitMM = before.palmLimitMM
        store.settings = settings
        self.before = nil
        strokes = []
    }
}

struct EdgesPage: View {
    let settings: KnurlSettings
    let tried: Set<PadZone>

    var body: some View {
        PageWords(title: "Slide the edges", lead: lead) {
            ForEach(settings.edgesInUse, id: \.self) { edge in
                ChecklistRow(title: (edge.isVertical ? "Slide up or down the " : "Slide along the ") + edge.title.lowercased(),
                             detail: settings[edge].title, symbol: settings[edge].symbol,
                             done: tried.contains(.edge(edge)))
            }
        }
    }

    private var lead: String {
        if !settings.enabled { return "Knurl is turned off. Turn it on from its menu bar icon to try the gestures." }
        if settings.edgesInUse.isEmpty { return "No edge is set up yet. Choose what each one does in Settings." }
        return "These are live. The levels really change"
            + (settings.showHUD ? ", and an indicator appears on screen." : ".")
    }
}

struct CornersPage: View {
    let settings: KnurlSettings
    @ObservedObject var permissions: Permissions
    let tried: Set<PadZone>

    var body: some View {
        PageWords(title: "Tap the corners", lead: lead) {
            ForEach(settings.cornersInUse, id: \.self) { corner in
                ChecklistRow(title: (settings.cornerTapsRequired > 1 ? "Double-tap the " : "Tap the ") + corner.title.lowercased(),
                             detail: detail(for: settings[corner]), symbol: settings[corner].symbol,
                             done: tried.contains(.corner(corner)))
            }
            AccessCard(permissions: permissions)
                .padding(.top, Theme.Space.s)
        }
        // The card changes height when access is granted, and the whole column re-centres with it.
        .animation(OnboardingMotion.still ? nil : Theme.Motion.snappy, value: permissions.accessibility)
    }

    private var lead: String? {
        if !settings.enabled { return "Knurl is turned off. Turn it on from its menu bar icon to try the gestures." }
        if settings.cornersInUse.isEmpty { return "No corner is set up yet. Choose what each one does in Settings." }
        return nil
    }

    /// Until access is granted, says which corners already work and which are waiting for it.
    private func detail(for action: CornerAction) -> String {
        if permissions.accessibility { return action.title }
        return action.title + (action.kind.needsAccessibility ? " · Needs Accessibility access" : " · Works right away")
    }
}

/// The Accessibility step: what the permission is for, that it is optional, and a way to grant it.
private struct AccessCard: View {
    @ObservedObject var permissions: Permissions
    @State private var asked = false

    var body: some View {
        let granted = permissions.accessibility
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: granted ? "checkmark.circle.fill" : "lock.fill")
                    .foregroundStyle(granted ? Theme.Palette.positive : Theme.Palette.textSecondary)
                    .frame(width: 18)
                Text(granted ? "Accessibility access granted" : "Accessibility access")
                    .foregroundStyle(Theme.Palette.textPrimary)
            }
            .font(Theme.Typeface.heading)

            Text(granted
                ? "Corner clicks no longer reach what is under the pointer, and Knurl can send media keys and shortcuts."
                : "macOS requires this for Knurl to keep a corner click from also clicking what is under the pointer, and to send media keys and shortcuts. Edges and mute work without it.")
                .font(Theme.Typeface.body)
                .lineSpacing(2)
                .foregroundStyle(Theme.Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if !granted {
                HStack(spacing: Theme.Space.m) {
                    Button("Grant access") {
                        permissions.requestAccessibility()
                        asked = true
                    }
                    Text(asked ? "Turn on Knurl under Accessibility in System Settings, then come back."
                               : "Optional. You can grant it later in Settings.")
                        .font(Theme.Typeface.caption)
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, Theme.Space.xs)
            }
        }
        .systemCard()
    }
}

/// Taps on the case beside the trackpad: switched on here if wanted, tried without anything running, and the
/// sensitivity set from the taps that were made.
struct TapsPage: View {
    let settings: KnurlSettings
    @ObservedObject var model: TapFitModel
    /// False while the window is behind another one: nothing is fitted there, and a tap runs what it is set to.
    let isListening: Bool
    var turnOn: () -> Void
    var undo: () -> Void

    var body: some View {
        PageWords(title: "Tap beside the trackpad", lead: lead) {
            if settings.enabled, !settings.palmTaps {
                TapsOffCard(turnOn: turnOn)
            } else if settings.enabled {
                ForEach(settings.palmCountsInUse, id: \.self) { count in
                    ChecklistRow(title: count == .double ? "Tap twice" : "Tap three times",
                                 detail: detail(for: count), symbol: settings[count] == .none ? "lock.open" : settings[count].symbol,
                                 done: model.heard.contains(count))
                }
                ChecklistRow(title: "Tap the way you normally would", detail: progress, symbol: "slider.horizontal.3",
                             done: model.isFitted)
                if let fit = model.fit, let before = model.before {
                    TapFitCard(fit: fit, before: before, undo: undo)
                        .padding(.top, Theme.Space.s)
                } else {
                    Text(isListening ? "Nothing runs while you try it on this page."
                        : "Click this window to try it here. Until then a tap runs what it is set to.")
                        .font(Theme.Typeface.caption)
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .animation(OnboardingMotion.still ? nil : Theme.Motion.snappy, value: model.isFitted)
        .animation(OnboardingMotion.still ? nil : Theme.Motion.snappy, value: settings.palmTaps)
    }

    private var lead: String {
        if !settings.enabled { return "Knurl is turned off. Turn it on from its menu bar icon to try the gestures." }
        if !settings.palmTaps {
            return "Two taps on the case beside the trackpad, or three, can each do something of their own, the way a tap on the back of a phone does."
        }
        return "Two taps or three, anywhere on the case left or right of the trackpad. Knurl sets how hard a tap has to be from yours."
            + (settings.palmCountsInUse.isEmpty ? " Neither does anything yet: choose what they do in Settings." : "")
    }

    private func detail(for count: PalmCount) -> String {
        settings[count] == .none ? "Unlocks this Mac at the lock screen" : settings[count].title
    }

    private var progress: String {
        let felt = model.knocks.count
        if felt == 0 { return "No taps felt yet" }
        if !model.isFitted { return "\(felt) of \(TapFit.knocksNeeded) taps felt" }
        return "Set from your latest \(min(felt, TapFit.knocksKept)) taps"
    }
}

/// Taps are off until somebody asks for them: they need the motion sensor.
private struct TapsOffCard: View {
    var turnOn: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "hand.tap")
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .frame(width: 18)
                Text("Taps are off")
                    .foregroundStyle(Theme.Palette.textPrimary)
            }
            .font(Theme.Typeface.heading)

            Text("The Mac's motion sensor feels the taps. It is on only while taps are, and nothing it reads is kept or leaves this Mac.")
                .font(Theme.Typeface.body)
                .lineSpacing(2)
                .foregroundStyle(Theme.Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: Theme.Space.m) {
                Button("Turn On Taps", action: turnOn)
                Text("Optional. You can turn them on later in Settings.")
                    .font(Theme.Typeface.caption)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, Theme.Space.xs)
        }
        .systemCard()
    }
}

/// What fitting to the taps changed, with a way back.
private struct TapFitCard: View {
    let fit: TapFit
    /// The sensitivity before the first fit.
    let before: Double
    var undo: () -> Void

    /// False when the softest tap is still close to the bar with the sensitivity as high as it goes.
    private var hasRoom: Bool { fit.softest >= fit.bar * 1.5 }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.Palette.positive)
                    .frame(width: 18)
                Text("Fitted to your taps")
                    .foregroundStyle(Theme.Palette.textPrimary)
            }
            .font(Theme.Typeface.heading)

            VStack(spacing: Theme.Space.xs) {
                FitRow(name: "Sensitivity", value: String(format: "%.2f×", fit.sensitivity),
                       was: fit.sensitivity == before ? nil : String(format: "%.2f", before))
                FitRow(name: "Your softest tap", value: String(format: "%.1f×", fit.softest / fit.bar), was: nil,
                       note: "of what a tap has to be")
            }

            HStack(spacing: Theme.Space.m) {
                Button("Undo", action: undo)
                Text(hasRoom ? "More taps refine it. Sensitivity can also be set by hand in Settings."
                    : "This is as sensitive as it goes, and your softest taps only just count. A very soft one can still be missed.")
                    .font(Theme.Typeface.caption)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, Theme.Space.xs)
        }
        .systemCard()
    }
}

/// Keeps the knocks of the taps tried on the tour's page and sets the sensitivity to match them. Main thread only.
final class TapFitModel: ObservableObject {
    /// The knocks of the tries that were taps, in g, oldest first.
    @Published private(set) var knocks: [Double] = []
    @Published private(set) var fit: TapFit?
    /// The sensitivity as it was before the first fit, for Undo. nil while fitting has changed nothing.
    @Published private(set) var before: Double?
    /// Which taps have been heard on the page.
    @Published private(set) var heard: Set<PalmCount> = []

    var isFitted: Bool { before != nil }

    func ingest(_ attempt: PalmTapFeed.Try, into store: SettingsStore) {
        // Somebody's taps are two knocks or more that came to a tap, or that were only too soft to. What was
        // ignored for another reason (a bump on the desk, the Mac being carried) says nothing about their hand.
        switch attempt.outcome {
        case let .tap(count): heard.insert(count)
        case .tooSoft: break
        case .ignored: return
        }
        guard attempt.strengths.count >= 2 else { return }
        knocks.append(contentsOf: attempt.strengths)
        guard let fit = TapFit.from(knocks) else { return }
        if before == nil { before = store.settings.palmSensitivity }
        self.fit = fit
        if store.settings.palmSensitivity != fit.sensitivity { store.settings.palmSensitivity = fit.sensitivity }
    }

    /// Puts the sensitivity back and starts counting again.
    func undo(in store: SettingsStore) {
        guard let before else { return }
        store.settings.palmSensitivity = before
        (self.before, fit, knocks) = (nil, nil, [])
    }
}

struct FinishPage: View {
    @State private var launchAtLogin = false
    /// macOS turned down the last change, or left the switch where it was.
    @State private var refused = false

    var body: some View {
        PageWords(title: "Knurl lives in the menu bar",
                  lead: "Its settings are there too. Change what each edge and corner does at any time.") {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Toggle(isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin)) {
                    Text("Launch at login")
                        .font(Theme.Typeface.heading)
                        .foregroundStyle(Theme.Palette.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .toggleStyle(.switch)

                if refused {
                    Text("macOS did not allow this. Check Login Items in System Settings.")
                        .font(Theme.Typeface.caption)
                        .foregroundStyle(Theme.Palette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                }
            }
            .systemCard()
        }
        .animation(OnboardingMotion.still ? nil : Theme.Motion.snappy, value: refused)
        .onAppear { launchAtLogin = LaunchAtLogin.isEnabled }
    }

    private func setLaunchAtLogin(_ wanted: Bool) {
        let accepted = LaunchAtLogin.set(wanted)
        launchAtLogin = LaunchAtLogin.isEnabled
        refused = !accepted || launchAtLogin != wanted
    }
}

// MARK: Shared pieces

/// One page's words: a large title, a lead line, then whatever the page needs.
private struct PageWords<Content: View>: View {
    let title: String
    let lead: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text(title)
                    .font(Theme.Typeface.display(34))
                    .tracking(-0.6)
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if let lead {
                    Text(lead)
                        .font(Theme.Typeface.sublead)
                        .lineSpacing(3)
                        .foregroundStyle(Theme.Palette.textSecondary)
                }
            }
            .padding(.bottom, Theme.Space.s)
            content
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Something to try. Ticks when Knurl sees the gesture.
private struct ChecklistRow: View {
    let title: String
    let detail: String
    let symbol: String
    let done: Bool

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(done ? Theme.Palette.positive : Theme.Palette.textTertiary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 18, height: 18)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Theme.Typeface.heading)
                    .foregroundStyle(Theme.Palette.textPrimary)
                HStack(spacing: Theme.Space.xs) {
                    Image(systemName: symbol).frame(width: 18)
                    Text(detail)
                }
                .font(Theme.Typeface.caption)
                .foregroundStyle(Theme.Palette.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? "Done" : "Not tried yet")
    }
}

extension Theme.Typeface {
    /// Calm running text under the tour's name and under a page title: larger than `body`, regular weight.
    static let lead = Font.title2
    static let sublead = Font.title3
}
