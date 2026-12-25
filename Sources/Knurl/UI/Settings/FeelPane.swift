import KnurlCore
import SwiftUI

extension SettingsRootView {
    /// How big the zones are and how a slide and a tap behave.
    struct FeelPane: View {
        @ObservedObject var store: SettingsStore

        private typealias Limits = KnurlSettings.Limits

        var body: some View {
            let absolute = store.settings.slideMode == .absolute
            Form {
                Section("Zones") {
                    slider("Edge width", "How far in from an edge a slide can start",
                           \.edgeWidthMM, in: Limits.edgeWidthMM, step: 0.5, format: "%.1f mm")
                    slider("Corner size", "The side of the square in each corner that takes taps",
                           \.cornerSizeMM, in: Limits.cornerSizeMM, step: 0.5, format: "%.1f mm")
                    slider("Palm cut-off", "A touch wider than this is taken for a palm and ignored",
                           \.palmLimitMM, in: Limits.palmLimitMM, step: 1, format: "%.0f mm")
                    LabeledContent {
                        Button("Measure…") { Windows.showOnboarding(startAt: .fit) }
                    } label: {
                        Text("Fit to my hand")
                        Text("Slide an edge three times and Knurl sets the edge width and the palm cut-off")
                    }
                }
                Section("Slides") {
                    Picker(selection: $store.settings.slideMode) {
                        ForEach(SlideMode.allCases, id: \.self) { Text($0.title).tag($0) }
                    } label: {
                        Text("Slide mode")
                        Text(store.settings.slideMode.blurb)
                    }
                    .pickerStyle(.segmented)
                    slider("Sensitivity",
                           absolute ? "Not used in absolute mode"
                               : store.settings.scrubs ? "At 1.00× the whole edge covers the whole range. Higher scrubs further."
                               : "At 1.00× a slide along the whole edge covers the whole range",
                           \.sensitivity, in: Limits.sensitivity, step: 0.05, format: "%.2f×")
                        .disabled(absolute)
                    slider("Activation distance", "How far a finger must travel before a slide takes over",
                           \.activationMM, in: Limits.activationMM, step: 0.5, format: "%.1f mm")
                    Toggle("Hold the pointer still while sliding", isOn: $store.settings.freezePointer)
                }
                Section("Taps and feedback") {
                    Picker(selection: taps) {
                        Text("Single tap").tag(1)
                        Text("Double tap").tag(2)
                    } label: {
                        Text("Corner trigger")
                        Text("How many taps a corner needs before it fires")
                    }
                    .pickerStyle(.segmented)
                    Toggle("Haptic feedback", isOn: $store.settings.haptics)
                }
            }
            .formStyle(.grouped)
            // The tint goes on each slider, switch and set of segments: on the whole form it would
            // also colour the label of the one button.
        }

        private var taps: Binding<Int> {
            Binding(get: { store.settings.cornerTapsRequired <= 1 ? 1 : 2 },
                    set: { store.settings.cornerTapsRequired = $0 })
        }

        private func slider(_ title: String, _ caption: String, _ keyPath: WritableKeyPath<KnurlSettings, Double>,
                            in range: ClosedRange<Double>, step: Double, format: String) -> some View {
            LevelSlider(store: store, title: title, caption: caption, keyPath: keyPath, range: range, step: step, format: format)
        }
    }
}
