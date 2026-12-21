import KnurlCore
import SwiftUI

extension SettingsRootView {
    /// The app as a whole: on or off, permissions, and starting over.
    struct GeneralPane: View {
        @ObservedObject var store: SettingsStore
        @ObservedObject var permissions: Permissions
        @State private var launchAtLogin = LaunchAtLogin.isEnabled
        /// macOS turned the last change down.
        @State private var launchRefused = false
        @State private var confirmingReset = false

        var body: some View {
            Form {
                Section {
                    // The accent is kept for what is on: tinting the whole pane would colour every button's label too.
                    Group {
                        Toggle(isOn: $store.settings.enabled) {
                            Text("Enable Knurl")
                            Text("When off, edges and corners do nothing")
                        }
                        Toggle(isOn: launch) {
                            Text("Launch at login")
                            if launchRefused { Text("macOS did not allow the change. It only works from the installed app.") }
                        }
                        Toggle(isOn: $store.settings.showHUD) {
                            Text("Show the on-screen level indicator")
                            Text("A meter at the screen edge while you slide, and a note when a corner fires")
                        }
                    }
                }
                Section {
                    LabeledContent {
                        if permissions.accessibility {
                            Label {
                                Text("Granted").foregroundStyle(Theme.Palette.textSecondary)
                            } icon: {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.Palette.positive)
                            }
                        } else {
                            Button("Grant access…") { permissions.requestAccessibility() }
                        }
                    } label: {
                        Text("Accessibility access")
                        Text("Keeps corner clicks from reaching other apps, and sends media keys and shortcuts. "
                            + "Edges and mute work without it.")
                        if !permissions.accessibility {
                            Text("If System Settings already shows Knurl switched on, that was for an earlier copy of "
                                + "the app. Grant access clears it and asks again for this one.")
                        }
                    }
                }
                Section {
                    LabeledContent("Welcome tour") {
                        Button("Replay") { Windows.showOnboarding() }
                    }
                    LabeledContent {
                        Button("Reset…") { confirmingReset = true }
                    } label: {
                        Text("Reset to defaults")
                        Text("Puts every gesture and feel setting back to how Knurl shipped")
                    }
                } footer: {
                    Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")")
                        .monospacedDigit()
                }
            }
            .formStyle(.grouped)
            .onAppear { launchAtLogin = LaunchAtLogin.isEnabled }
            .confirmationDialog("Reset all settings to defaults?", isPresented: $confirmingReset) {
                Button("Reset", role: .destructive) { store.resetToDefaults() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Every gesture and feel setting goes back to how Knurl shipped.")
            }
        }

        /// The switch shows what macOS reports after each change, so a refused change flips straight back.
        private var launch: Binding<Bool> {
            Binding(get: { launchAtLogin },
                    set: { wanted in
                        launchRefused = !LaunchAtLogin.set(wanted)
                        launchAtLogin = LaunchAtLogin.isEnabled
                    })
        }
    }
}
