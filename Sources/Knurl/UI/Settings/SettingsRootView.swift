import KnurlCore
import SwiftUI

/// The settings window: the live trackpad on the left, three sections of system controls on the right.
/// The sections are picked in the window's toolbar.
struct SettingsRootView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case gestures, feel, general
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
    }

    // Not observed here: each part watches what it shows, so a touch frame redraws the trackpad and nothing else.
    let store: SettingsStore
    let feed: TouchFeed
    let permissions: Permissions
    @State private var tab: Tab
    /// The zone whose row is under the pointer. The drawing marks it.
    @State private var hovered: PadZone?
    /// A corner or a tap on the case whose new choice still needs its detail: its row in Gestures is asking for it.
    @State private var pending: PendingChoice?
    let shortcuts: ShortcutList
    let players: PlayerList
    let taps: PalmTapFeed
    let updater: Updater

    /// "Keyboard Shortcut" needs keys, "Run Shortcut" a name and "Open App" an app before any is an action.
    struct PendingChoice: Equatable {
        var slot: ActionSlot
        var kind: CornerAction.Kind
    }

    /// What a slot's picker shows: the choice that is waiting for its detail, else what the slot does.
    static func shownKind(of slot: ActionSlot, settings: KnurlSettings, pending: PendingChoice?) -> CornerAction.Kind {
        if let pending, pending.slot == slot { return pending.kind }
        return settings[slot].kind
    }

    static let windowSize = CGSize(width: 880, height: 560)

    init(store: SettingsStore, feed: TouchFeed, permissions: Permissions, shortcuts: ShortcutList = .shared,
         players: PlayerList = .shared, taps: PalmTapFeed = .shared, updater: Updater = .shared, tab: Tab = .gestures, pending: PendingChoice? = nil) {
        self.store = store
        self.feed = feed
        self.permissions = permissions
        self.shortcuts = shortcuts
        self.players = players
        self.taps = taps
        self.updater = updater
        _tab = State(initialValue: tab)
        _pending = State(initialValue: pending)
    }

    var body: some View {
        HStack(spacing: 0) {
            Stage(store: store, feed: feed, highlight: tab == .gestures ? hovered : nil, onPick: pick)
                .overlay(alignment: .bottom) { UpdatePill(updater: updater).padding(.bottom, UpdatePill.lift) }
                .frame(width: 340)
            Divider().ignoresSafeArea()
            Group {
                switch tab {
                case .gestures:
                    GesturesPane(store: store, permissions: permissions, shortcuts: shortcuts, hovered: $hovered,
                                 pending: $pending, choose: choose, taps: taps, players: players)
                case .feel: FeelPane(store: store)
                case .general: GeneralPane(store: store, permissions: permissions, updater: updater)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Section", selection: $tab) {
                    ForEach(Tab.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
    }

    /// A click on the drawing offers what that zone can do, in a menu where the pointer is.
    private func pick(_ zone: PadZone) {
        switch zone {
        case let .edge(edge):
            PopUpMenu.show(EdgeTarget.menuOrder.map { target in
                target.map { target in
                    .init(title: target.title, symbol: target.symbol, isOn: store.settings[edge] == target) {
                        store.settings[edge] = target
                    }
                }
            })
        case let .corner(corner):
            let current = Self.shownKind(of: .corner(corner), settings: store.settings, pending: pending)
            PopUpMenu.show(CornerAction.Kind.menuOrder.map { kind in
                kind.map { kind in
                    .init(title: kind.title, symbol: kind.symbol, isOn: current == kind) { choose(kind, .corner(corner)) }
                }
            })
        }
    }

    /// A choice that needs a detail changes nothing until it has one: the slot's row in Gestures asks for it.
    private func choose(_ kind: CornerAction.Kind, _ slot: ActionSlot) {
        if let action = kind.action(keeping: store.settings[slot]) {
            store.settings[slot] = action
            if pending?.slot == slot { pending = nil }
        } else {
            pending = PendingChoice(slot: slot, kind: kind)
            tab = .gestures
        }
    }
}

extension SettingsRootView {
    /// The mark for a newer version: a system button under the trackpad drawing on every tab, and not there when
    /// there is none. It opens the page the version is fetched from.
    struct UpdatePill: View {
        @ObservedObject var updater: Updater
        /// How far its lower edge sits above the window's.
        static let lift: CGFloat = 44

        var body: some View {
            if case let .available(version) = updater.standing {
                Button(action: updater.openDownloadPage) {
                    HStack(spacing: Theme.Space.s) {
                        Image(systemName: "arrow.down.circle.fill")
                            .fontWeight(.semibold)
                            .foregroundStyle(Theme.Palette.accent)
                        Text("Knurl \(version.description) is out")
                            .fontWeight(.medium)
                        Text("Update")
                            .fontWeight(.semibold)
                            .foregroundStyle(Theme.Palette.accent)
                            .padding(.leading, Theme.Space.xs)
                    }
                }
                .systemButton()
                .controlSize(.large)
                .help("Opens the download page in your browser")
            }
        }
    }

    /// The trackpad drawing, with one line under it that says what is happening on the real one.
    struct Stage: View {
        @ObservedObject var store: SettingsStore
        @ObservedObject var feed: TouchFeed
        var highlight: PadZone?
        var onPick: (PadZone) -> Void

        var body: some View {
            VStack(spacing: Theme.Space.xl) {
                pad
                status.frame(height: 16)
            }
            .padding(.horizontal, Theme.Space.xl)
            .frame(maxHeight: .infinity)
        }

        @ViewBuilder private var pad: some View {
            let pad = TrackpadView(settings: store.settings, geometry: feed.geometry, touches: feed.touches,
                                   slide: feed.slide, corners: feed.corners, onPick: onPick, highlight: highlight,
                                   showsInactiveZones: true)
            // Only the shared feed has a trackpad behind it; a preview feed shows what it was given.
            if feed === TouchFeed.shared { pad.watchingTouches() } else { pad }
        }

        @ViewBuilder private var status: some View {
            let contacts = feed.touches.filter(\.isContact)
            if let slide = feed.slide {
                HStack(spacing: 6) {
                    Image(systemName: slide.target.symbol).font(Theme.Typeface.eyebrow)
                    Text(slide.target.title)
                    // Padded to the width of a full one, so that the line does not shift as the finger moves.
                    value(slide.seconds == nil ? String(format: "%3d %%", Int((slide.level * 100).rounded())) : slide.figure)
                }
                .modifier(Hint())
            } else if contacts.count == 1, let nearest = nearestEdge(to: contacts[0]) {
                HStack(spacing: 6) {
                    value(String(format: "%4.1f mm", nearest.mm))
                    Text("from the \(nearest.edge.title.lowercased())")
                }
                .modifier(Hint())
            } else if contacts.count > 1 {
                Text("\(contacts.count) fingers on the trackpad").modifier(Hint())
            } else if !store.settings.enabled {
                Text("Knurl is off").modifier(Hint())
            } else {
                Text("Click an edge or a corner to change it").modifier(Hint())
            }
        }

        private func value(_ text: String) -> some View {
            Text(text).font(Theme.Typeface.smallReadout).foregroundStyle(Theme.Palette.textPrimary)
        }

        /// How deep into the pad a finger is, measured the way the recognizer measures an edge strip.
        private func nearestEdge(to touch: RawTouch) -> (edge: PadEdge, mm: Double)? {
            let config = store.settings.engineConfig(geometry: feed.geometry)
            return PadEdge.allCases
                .map { (edge: $0, mm: max(0, config.depthMM(of: $0, x: touch.x, y: touch.y))) }
                .min { $0.mm < $1.mm }
        }

        private struct Hint: ViewModifier {
            func body(content: Content) -> some View {
                content
                    .font(Theme.Typeface.caption)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .lineLimit(1)
            }
        }
    }
}

#if DEBUG
extension SettingsRootView {
    static var snapshots: [Snapshot.Spec] {
        ShortcutCapture.selfCheck()
        PopUpMenu.selfCheck()
        ShortcutsApp.selfCheck()
        func spec(_ name: String, tab: Tab = .gestures, accessibility: Bool = true,
                  touches: [RawTouch] = [], slide: TouchFeed.Slide? = nil, corners: [PadCorner: CornerLight] = [:],
                  pending: PendingChoice? = nil, height: CGFloat? = nil,
                  taps: @escaping @autoclosure () -> PalmTapFeed = PalmTapFeed(), players: [Players.Standing] = [], takingKeys: ArraySlice<SeekKeys> = [], update: UpdateCheck.Standing = .upToDate,
                  _ change: @escaping (inout KnurlSettings) -> Void = { _ in }) -> Snapshot.Spec {
            Snapshot.Spec(name, size: CGSize(width: windowSize.width, height: height ?? windowSize.height)) {
                var settings = KnurlSettings()
                change(&settings)
                return SettingsRootView(store: .preview(settings), feed: .preview(touches: touches, slide: slide, corners: corners),
                                        permissions: .preview(accessibility: accessibility),
                                        shortcuts: .preview(["Morning Routine", "Start Focus", "Toggle Dark Mode"]),
                                        players: PlayerList(zip(Player.all, players).map { .init($0, standing: $1) }, takingKeys: Array(takingKeys), isFixed: true),
                                        taps: taps(), updater: .preview(update), tab: tab, pending: pending)
            }
        }
        func finger(x: Double, y: Double) -> RawTouch {
            RawTouch(id: 1, state: 4, x: x, y: y, size: 1, majorAxisMM: 9, minorAxisMM: 7)
        }
        let newer = ReleaseVersion("0.2.0").map(UpdateCheck.Standing.available) ?? .unknown
        var keys = CornerAction.none
        if case let .capture(combo) = ShortcutCapture.outcome(keyCode: 40, flags: [.control, .option, .command], character: "k") {
            keys = .shortcut(combo)
        }
        return [
            spec("settings-gestures"),
            spec("settings-corner-shortcut") { $0.bottomRightCorner = keys },
            spec("settings-corner-locked", accessibility: false) { $0.bottomRightCorner = keys },
            spec("settings-corner-runshortcut") {
                $0.bottomLeftCorner = .micMute
                $0.bottomRightCorner = .runShortcut("Start Focus")
            },
            spec("settings-corner-runshortcut-choosing", pending: .init(slot: .corner(.bottomRight), kind: .runShortcut)),
            spec("settings-corner-openapp") { $0.bottomRightCorner = .openApp("com.apple.Safari") },
            spec("settings-corner-openapp-choosing", pending: .init(slot: .corner(.topLeft), kind: .openApp)),
            // An edge that scrubs. The standings are those of Music, Spotify, TV and QuickTime Player, in this order.
            spec("settings-scrub-new", players: [.notOpen, .notAsked, .notOpen, .notOpen]) { $0.bottomEdge = .playback },
            spec("settings-scrub-connected", players: [.notOpen, .allowed, .notOpen, .allowed]) { $0.bottomEdge = .playback },
            spec("settings-scrub-refused", players: [.allowed, .refused, .notOpen, .notAsked]) {
                $0.bottomEdge = .playback
                $0.playbackPlayer = "com.spotify.client"
            },
            spec("settings-scrub-none") { $0.bottomEdge = .playback },
            spec("settings-scrub-live", touches: [finger(x: 0.52, y: 0.03)], slide: .init(edge: .bottom, target: .playback, level: 0.37, seconds: 83),
                 players: [.notOpen, .allowed, .notOpen, .notOpen]) { $0.bottomEdge = .playback },
            // Taller than the window, to show the section the real one scrolls to. The apps are Safari, Chrome, Arc and Dia.
            spec("settings-seek-keys", height: 1000, players: [.notOpen, .allowed, .notOpen, .notOpen], takingKeys: SeekKeys.all.prefix(4)) {
                $0.bottomEdge = .playback
                $0.seekKeyApps = ["com.apple.Safari"]
            },
            spec("settings-seek-keys-locked", accessibility: false, height: 1000, players: [.notOpen, .allowed, .notOpen, .notOpen], takingKeys: SeekKeys.all.prefix(4)) {
                $0.bottomEdge = .playback
                $0.seekKeyApps = ["com.apple.Safari"]
            },
            spec("settings-seek-keys-pinned", height: 1000, players: [.notOpen, .allowed, .notOpen, .notOpen], takingKeys: SeekKeys.all.prefix(4)) {
                $0.bottomEdge = .playback
                $0.playbackPlayer = "com.spotify.client"
                $0.seekKeyApps = ["com.apple.Safari"]
            },
            spec("settings-palm-off", height: 900),
            spec("settings-palm-on", height: 1100, taps: PalmTapFeed(knocks: [2.6, 3.4, 2.9], outcome: .tap(.triple))) {
                $0.palmTaps = true
                $0.doublePalm = .openApp("com.apple.Notes")
                $0.triplePalm = .lockScreen
            },
            spec("settings-palm-soft", accessibility: false, height: 1100, taps: PalmTapFeed(knocks: [0.7, 1.9], outcome: .tooSoft)) {
                $0.palmTaps = true
                $0.palmUnlock = true
            },
            // The pane by itself, after Knurl has removed a password it could not read: see the caption under the switch.
            Snapshot.Spec("settings-palm-password-removed", size: CGSize(width: windowSize.width - 340, height: 1100)) {
                let settings = SettingsStore.preview(), marks = RememberedSettings()
                settings.settings.palmTaps = true
                marks.kept = ["unlockPasswordRemoved": true]
                return GesturesPane(store: settings, permissions: .preview(accessibility: true), shortcuts: .preview([]),
                                    hovered: .constant(nil), pending: .constant(nil), choose: { _, _ in }, taps: PalmTapFeed(),
                                    unlocker: Unlocker(defaults: marks))
            },
            // And while the keychain that holds the password is locked.
            Snapshot.Spec("settings-palm-keychain-locked", size: CGSize(width: windowSize.width - 340, height: 1100)) {
                let settings = SettingsStore.preview()
                (settings.settings.palmTaps, settings.settings.palmUnlock) = (true, true)
                return GesturesPane(store: settings, permissions: .preview(accessibility: true), shortcuts: .preview([]),
                                    hovered: .constant(nil), pending: .constant(nil), choose: { _, _ in }, taps: PalmTapFeed(),
                                    unlocker: Unlocker(defaults: RememberedSettings()), obstacle: .locked)
            },
            Snapshot.Spec("settings-unlock-sheet", size: CGSize(width: 440, height: 280)) {
                UnlockSheet(done: { _ in }, save: { _ in true }).background(Theme.Palette.background)
            },
            // The same sheet with a made-up word typed in: as dots, as letters, and refused by the Mac.
            Snapshot.Spec("settings-unlock-sheet-dots", size: CGSize(width: 440, height: 280)) {
                UnlockSheet(done: { _ in }, save: { _ in true }, typed: "correct horse 42").background(Theme.Palette.background)
            },
            Snapshot.Spec("settings-unlock-sheet-letters", size: CGSize(width: 440, height: 280)) {
                UnlockSheet(done: { _ in }, save: { _ in true }, typed: "correct horse 42", shown: true)
                    .background(Theme.Palette.background)
            },
            Snapshot.Spec("settings-unlock-sheet-wrong", size: CGSize(width: 440, height: 304)) {
                UnlockSheet(done: { _ in }, save: { _ in true }, typed: "correct horse 42", refusal: .wrong)
                    .background(Theme.Palette.background)
            },
            spec("settings-corner-runshortcut-gone") { $0.bottomRightCorner = .runShortcut("Old Routine") },
            spec("settings-feel", tab: .feel),
            spec("settings-feel-scrub", tab: .feel) { $0.bottomEdge = .playback },
            spec("settings-general", tab: .general, accessibility: false),
            spec("settings-general-granted", tab: .general),
            spec("settings-live-slide", touches: [finger(x: 0.97, y: 0.62)], slide: .init(edge: .right, target: .volume, level: 0.64)),
            // The first tap of a double tap, and a little after the second.
            spec("settings-live-corner-armed", corners: [.topRight: .armed(for: 0.45).held(after: 0.2)]),
            spec("settings-live-corner-fired", corners: [.topRight: .fired(calm: false).held(after: 0.3)]),
            spec("settings-live-touch", tab: .feel, touches: [finger(x: 0.955, y: 0.4)]),
            spec("settings-off", tab: .general) { $0.enabled = false },
            spec("settings-update", update: newer),
            spec("settings-general-update", tab: .general, update: newer),
            spec("settings-general-unchecked", tab: .general, update: .unknown) { $0.checksForUpdates = false },
        ]
    }
}
#endif
