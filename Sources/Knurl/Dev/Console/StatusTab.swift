#if DEBUG
import KnurlCore
import SwiftUI

/// Permissions, the saved settings, and the handful of things worth doing to the app as a whole.
struct ConsoleStatusView: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var permissions: Permissions

    @State private var confirmingReset = false

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.l) {
            VStack(spacing: Theme.Space.l) {
                permissionsPanel
                actionsPanel
            }
            .frame(width: 380)
            ConsolePanel("Settings as saved") {
                ScrollView {
                    Text(settingsJSON)
                        .font(Theme.Typeface.mono(11))
                        .foregroundStyle(Theme.Palette.textPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Theme.Space.m)
                }
            }
        }
        .padding(Theme.Space.l)
        .confirmationDialog("Reset every setting?", isPresented: $confirmingReset) {
            Button("Reset Settings", role: .destructive) {
                store.resetToDefaults()
                Log.add(.app, "console: settings reset")
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Edges, corners and feel go back to how Knurl ships. The welcome tour stays done.")
        }
    }

    // MARK: Permissions

    private var permissionsPanel: some View {
        // The tap is synced in the same turn as the change that calls for it, so reading it here stays current.
        let tapInstalled = Snapshot.isRendering ? permissions.accessibility : ClickTap.shared.isInstalled
        return ConsolePanel("Permissions") {
            item("Accessibility access", "Needed to swallow corner clicks and to send keys and media keys") {
                state(permissions.accessibility ? "granted" : "not granted", good: permissions.accessibility)
                Button("Open pane") { permissions.openAccessibilitySettings() }
                    .buttonStyle(ConsoleButtonStyle())
                    .help("Open Privacy & Security, Accessibility in System Settings")
            }
            ConsoleRule()
            item("Click tap", "Installed only while Knurl is enabled, a corner has an action and Accessibility access is granted") {
                state(tapInstalled ? "installed" : "not installed", good: tapInstalled)
            }
        }
    }

    // MARK: Actions

    private var actionsPanel: some View {
        ConsolePanel("App") {
            item("Copy diagnostic report", "System, trackpads, levels, settings and the last 200 log lines, as text. "
                + "Also saves the recent touches to a file that Knurl --replay can run") {
                ConsoleConfirmingButton(title: "Copy") { Diagnostics.copyReport() }
            }
            ConsoleRule()
            item("Restart touch bridge", "Stops and starts every trackpad, as after sleep") {
                ConsoleConfirmingButton(title: "Restart", done: "Done") { MultitouchBridge.shared.restart() }
            }
            ConsoleRule()
            item("Reset settings", "Back to how Knurl ships") {
                Button("Reset") { confirmingReset = true }
                    .buttonStyle(ConsoleButtonStyle())
            }
            ConsoleRule()
            item("Replay welcome tour", nil) {
                Button("Replay") { Windows.showOnboarding() }
                    .buttonStyle(ConsoleButtonStyle())
            }
            ConsoleRule()
            item("Open Settings", nil) {
                Button("Open") { Windows.showSettings() }
                    .buttonStyle(ConsoleButtonStyle())
            }
        }
    }

    // MARK: Parts

    private var settingsJSON: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? encoder.encode(store.settings)).flatMap { String(data: $0, encoding: .utf8) } ?? "unreadable"
    }

    private func item<Trailing: View>(_ title: String, _ detail: String?, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(alignment: .center, spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Theme.Typeface.body)
                    .foregroundStyle(Theme.Palette.textPrimary)
                if let detail {
                    Text(detail)
                        .font(Theme.Typeface.caption)
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .padding(.horizontal, Theme.Space.m)
        .padding(.vertical, Theme.Space.s)
        .frame(minHeight: 40)
    }

    private func state(_ text: String, good: Bool) -> some View {
        Text(text)
            .font(Theme.Typeface.mono(11))
            .foregroundStyle(good ? Theme.Palette.positive : Theme.Palette.warning)
    }
}
#endif
