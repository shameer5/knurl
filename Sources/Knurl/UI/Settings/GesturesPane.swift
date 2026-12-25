import KnurlCore
import SwiftUI

extension SavedPassword.Obstacle {
    /// What Settings says under the switch for unlocking.
    var words: String {
        switch self {
        case .missing: "No password is saved. Switch this off and on to enter it again."
        case .unreadable: "This copy of Knurl cannot read the saved password. Switch this off and on to enter it again."
        case .locked: "Knurl cannot read the saved password while the keychain is locked. Unlock it in Keychain Access and leave this on."
        }
    }
}

extension SettingsRootView {
    /// Every edge, corner and tap on the case with what it does, each in a pop-up menu.
    struct GesturesPane: View {
        @ObservedObject var store: SettingsStore
        @ObservedObject var permissions: Permissions
        @ObservedObject var shortcuts: ShortcutList
        @Binding var hovered: PadZone?
        /// A slot whose new choice has no keys, shortcut name or app yet.
        @Binding var pending: PendingChoice?
        let choose: (CornerAction.Kind, ActionSlot) -> Void
        @ObservedObject var taps: PalmTapFeed
        @ObservedObject var unlocker = Unlocker.shared
        @State private var askingForPassword = false
        /// What keeps this copy of the app from reading the saved password. Only its pictures open with something.
        @State var obstacle: SavedPassword.Obstacle?

        var body: some View {
            Form {
                Section {
                    ForEach(PadEdge.allCases, id: \.self) { edge in
                        Picker(selection: Binding(get: { store.settings[edge] }, set: { store.settings[edge] = $0 })) {
                            ForEach(Array(EdgeTarget.menuOrder.enumerated()), id: \.offset) { _, target in
                                if let target { Text(target.title).tag(target) } else { Divider() }
                            }
                        } label: {
                            label(.edge(edge), isOn: store.settings[edge] != .off)
                        }
                    }
                } header: {
                    Text("Edges")
                } footer: {
                    Text("Slide a finger along an edge to change its level.")
                }

                Section {
                    ForEach(PadCorner.allCases, id: \.self) { corner in
                        rows(for: .corner(corner)) { label(.corner(corner), isOn: store.settings[corner] != .none) }
                    }
                    if needsAccess {
                        LabeledContent {
                            Button("Grant access…") { permissions.requestAccessibility() }
                        } label: {
                            Label("Some of these need Accessibility access", systemImage: "lock.fill")
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Corners")
                } footer: {
                    Text(store.settings.cornerTapsRequired <= 1 ? "Tap a corner to run its action."
                                                                : "Double-tap a corner to run its action.")
                }

                if MotionSensor.isAvailable { palmRests }
            }
            .formStyle(.grouped)
            .sheet(isPresented: $askingForPassword) {
                UnlockSheet { saved in
                    askingForPassword = false
                    guard saved else { return }
                    obstacle = nil
                    unlocker.startOver()
                    store.settings.palmUnlock = true
                }
            }
            .onAppear(perform: lookForPassword)
            // Back from unlocking the keychain.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in lookForPassword() }
        }

        private func lookForPassword() {
            // Only the real settings have a keychain item behind them; a preview's are made up.
            if store === SettingsStore.shared, store.settings.palmUnlock { obstacle = LoginPassword.obstacle() }
        }

        // MARK: Palm rests

        private var palmRests: some View {
            Section {
                Toggle(isOn: $store.settings.palmTaps) {
                    Text("Tap beside the trackpad")
                    Text("Two taps or three, anywhere on the case left or right of the trackpad")
                }
                if store.settings.palmTaps {
                    ForEach(PalmCount.allCases, id: \.self) { count in
                        rows(for: .palm(count)) {
                            Label { Text(count.title) } icon: {
                                PalmGlyph(count: count, isOn: store.settings[count] != .none)
                            }
                        }
                    }
                    Toggle(isOn: unlock) {
                        Text("Unlock with a triple tap")
                        Text(unlockCaption)
                    }
                    LevelSlider(store: store, title: "Sensitivity", caption: "Higher takes a softer tap for one",
                                keyPath: \.palmSensitivity, range: KnurlSettings.Limits.palmSensitivity,
                                step: KnurlSettings.Limits.palmSensitivityStep, format: "%.2f×")
                    LabeledContent {
                        Button("Fit to My Taps…") { Windows.showOnboarding(startAt: .taps) }
                    } label: {
                        Text("Set it from your own taps")
                        Text("Tap a few times the way you normally would, and Knurl sets Sensitivity to match")
                    }
                    LabeledContent {
                        KnockBars(knocks: taps.knocks)
                    } label: {
                        Text("Try it")
                        Text(heard)
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text("Palm rests")
            } footer: {
                Text("The Mac's motion sensor feels the taps. It is on only while this is, and nothing it reads is kept "
                     + "or leaves this Mac. A key press or a touch on the trackpad at the same moment cancels a tap, "
                     + "so typing and corner taps are not taken for one.")
            }
        }

        /// What the latest try came to. A tap that was too soft is answered with the setting, never with "tap harder".
        private var heard: String {
            taps.outcome == .tooSoft ? "Too soft to count. Raise Sensitivity, or fit it to your taps." : taps.summary
        }

        /// Switching it on first asks for the password. Switching it off takes the password out of the keychain,
        /// which the app does wherever the setting changes.
        private var unlock: Binding<Bool> {
            Binding(get: { store.settings.palmUnlock },
                    set: { wanted in
                        if wanted { askingForPassword = true } else { store.settings.palmUnlock = false }
                    })
        }

        private var unlockCaption: String {
            if !store.settings.palmUnlock, unlocker.removedPassword {
                return "Knurl removed a saved password it could no longer read. Switch this on to enter it again."
            }
            if store.settings.palmUnlock, !permissions.accessibility {
                return "Typing the password needs Accessibility access. Grant it under General."
            }
            if store.settings.palmUnlock, let obstacle { return obstacle.words }
            if store.settings.palmUnlock, unlocker.lastFailed {
                return "The last try did not unlock this Mac. If the password has changed, switch this off and on to enter it again."
            }
            return "At the lock screen, three taps type your login password"
        }

        // MARK: Rows

        private func kind(of slot: ActionSlot) -> CornerAction.Kind {
            SettingsRootView.shownKind(of: slot, settings: store.settings, pending: pending)
        }

        /// The slots a tap can reach right now: the corners, and the taps on the case while they are listened for.
        private var liveSlots: [ActionSlot] {
            PadCorner.allCases.map(ActionSlot.corner) + (store.settings.listensForPalmTaps ? PalmCount.allCases.map(ActionSlot.palm) : [])
        }

        private var needsAccess: Bool {
            !permissions.accessibility && liveSlots.contains { kind(of: $0).needsAccessibility }
        }

        /// The zone's name beside a small drawing of where it is. Pointing at it marks the zone on the big drawing.
        private func label(_ zone: PadZone, isOn: Bool) -> some View {
            Label { Text(zone.title) } icon: { ZoneGlyph(zone: zone, isOn: isOn) }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onHover { inside in
                    if inside { hovered = zone } else if hovered == zone { hovered = nil }
                }
        }

        /// A slot's menu of actions and, under it, the detail its choice needs.
        @ViewBuilder private func rows(for slot: ActionSlot, @ViewBuilder label: () -> some View) -> some View {
            let kind = kind(of: slot)
            Picker(selection: Binding(get: { kind }, set: { choose($0, slot) })) {
                ForEach(Array(CornerAction.Kind.menuOrder.enumerated()), id: \.offset) { _, choice in
                    if let choice { Text(choice.title).tag(choice) } else { Divider() }
                }
            } label: {
                label()
            }
            switch kind {
            case .shortcut:
                LabeledContent {
                    ShortcutRecorder(combo: combo(of: slot), startsRecording: pending?.slot == slot) { outcome in
                        recorded(outcome, for: slot)
                    }
                } label: {
                    Text("Keys")
                    Text("Click it, then press the keys. Escape cancels, Delete clears.")
                }
            case .runShortcut:
                shortcutRow(for: slot)
                    .onAppear { shortcuts.refresh() }
                    // Back from making or renaming one in the Shortcuts app.
                    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                        shortcuts.refresh()
                    }
            case .openApp:
                appRow(for: slot)
            default:
                EmptyView()
            }
        }

        private func combo(of slot: ActionSlot) -> KeyCombo? {
            if case let .shortcut(combo) = store.settings[slot] { combo } else { nil }
        }

        /// Which app the slot opens, picked in the system's own open panel.
        private func appRow(for slot: ActionSlot) -> some View {
            let id: String? = if case let .openApp(id) = store.settings[slot] { id } else { nil }
            let isGone = id.map { Apps.url(of: $0) == nil } ?? false
            return LabeledContent {
                Button {
                    Apps.choose { picked in
                        store.settings[slot] = .openApp(picked)
                        if pending?.slot == slot { pending = nil }
                    }
                } label: {
                    if let id, !isGone {
                        Label {
                            Text(Apps.name(of: id) ?? id)
                        } icon: {
                            if let icon = Apps.icon(of: id) { Image(nsImage: icon).resizable().frame(width: 16, height: 16) }
                        }
                        .labelStyle(.titleAndIcon)
                    } else {
                        Text("Choose…")
                    }
                }
            } label: {
                Text("App")
                Text(isGone ? "The app it was set to is no longer on this Mac."
                            : "Opens it, or hides it when it is already in front.")
            }
        }

        /// Which shortcut the slot runs, picked from the ones in the Shortcuts app.
        @ViewBuilder private func shortcutRow(for slot: ActionSlot) -> some View {
            let current: String? = if case let .runShortcut(name) = store.settings[slot] { name } else { nil }
            let isGone = current.map { shortcuts.isLoaded && !shortcuts.names.contains($0) } ?? false
            if current == nil, shortcuts.isLoaded, shortcuts.names.isEmpty {
                LabeledContent {
                    Button("Open Shortcuts") { NSWorkspace.shared.open(ShortcutsApp.app) }
                } label: {
                    Text("Shortcut")
                    Text("There are none yet. Make one in the Shortcuts app.")
                }
            } else {
                Picker(selection: Binding(get: { current ?? "" }, set: { name in
                    guard !name.isEmpty else { return }
                    store.settings[slot] = .runShortcut(name)
                    if pending?.slot == slot { pending = nil }
                })) {
                    if current == nil { Text("Choose…").tag("") }
                    // One that was renamed or deleted stays in the list, so the row still says what the slot is set to.
                    ForEach(shortcuts.names + (isGone ? [current ?? ""] : []), id: \.self) { Text($0).tag($0) }
                } label: {
                    Text("Shortcut")
                    Text(isGone ? "This one is no longer in the Shortcuts app." : "From the Shortcuts app.")
                }
            }
        }

        private func recorded(_ outcome: ShortcutCapture.Outcome, for slot: ActionSlot) {
            switch outcome {
            case let .capture(combo): store.settings[slot] = .shortcut(combo)
            case .clear: if combo(of: slot) != nil { store.settings[slot] = .none }
            case .cancel, .ignore: break
            }
            if pending?.slot == slot { pending = nil }
        }
    }
}
