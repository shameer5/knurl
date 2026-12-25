import AppKit
import KnurlCore
import SwiftUI

// The few pieces of Settings that the system does not supply.

extension SettingsRootView {
    /// A tiny trackpad with one zone marked, drawn like the menu bar icon.
    struct ZoneGlyph: View {
        let zone: PadZone
        /// Whether the zone does anything; an idle zone is marked in grey.
        var isOn = true

        var body: some View {
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .strokeBorder(Theme.Palette.textTertiary, lineWidth: 1.25)
                .overlay(alignment: alignment) {
                    RoundedRectangle(cornerRadius: 1.25, style: .continuous)
                        .fill(isOn ? Theme.Palette.accent : Theme.Palette.textTertiary)
                        .frame(width: mark.width, height: mark.height)
                        .padding(3)
                }
                .frame(width: 22, height: 14)
                .accessibilityHidden(true)
        }

        private var mark: CGSize {
            switch zone {
            case let .edge(edge): edge.isVertical ? CGSize(width: 2.5, height: 8) : CGSize(width: 16, height: 2.5)
            case .corner: CGSize(width: 4.5, height: 4.5)
            }
        }

        private var alignment: Alignment {
            switch zone {
            case .edge(.left): .leading
            case .edge(.right): .trailing
            case .edge(.top): .top
            case .edge(.bottom): .bottom
            case .corner(.topLeft): .topLeading
            case .corner(.topRight): .topTrailing
            case .corner(.bottomLeft): .bottomLeading
            case .corner(.bottomRight): .bottomTrailing
            }
        }
    }
}

extension SettingsRootView {
    /// A tiny trackpad with two or three dots beside it: that many taps on the case.
    struct PalmGlyph: View {
        let count: PalmCount
        var isOn = true

        var body: some View {
            HStack(spacing: 2.5) {
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .strokeBorder(Theme.Palette.textTertiary, lineWidth: 1.25)
                    .frame(width: 11, height: 10)
                VStack(spacing: 1.5) {
                    ForEach(0..<count.rawValue, id: \.self) { _ in
                        Circle()
                            .fill(isOn ? Theme.Palette.accent : Theme.Palette.textTertiary)
                            .frame(width: 3, height: 3)
                    }
                }
            }
            .frame(width: 22, height: 14)
            .accessibilityHidden(true)
        }
    }

    /// A tiny password field with its three dots, drawn with the strokes of the glyphs beside a row. The dots are
    /// orange while the letters are showing.
    struct PasswordGlyph: View {
        var isOn = false

        var body: some View {
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .strokeBorder(Theme.Palette.textTertiary, lineWidth: 1.25)
                .overlay {
                    HStack(spacing: 2.5) {
                        ForEach(0..<3, id: \.self) { _ in
                            Circle()
                                .fill(isOn ? Theme.Palette.accent : Theme.Palette.textTertiary)
                                .frame(width: 3, height: 3)
                        }
                    }
                }
                .frame(width: 22, height: 14)
                .accessibilityHidden(true)
        }
    }

    /// The knocks of the latest try as bars, against a line that marks how hard a knock has to be.
    /// A bar that stays under the line was felt and was too soft to count.
    struct KnockBars: View {
        /// Each as many times as hard as a knock has to be.
        let knocks: [Double]
        private static let slots = 4
        private static let tall: CGFloat = 28
        /// How far up the line is that a knock has to reach.
        private static let lineAt = 0.3

        var body: some View {
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(0..<Self.slots, id: \.self) { index in
                    let strength = index < knocks.count ? knocks[index] : nil
                    Capsule()
                        .fill(strength.map { $0 >= 1 ? AnyShapeStyle(Theme.Palette.accent) : AnyShapeStyle(.secondary) } ?? AnyShapeStyle(.quaternary))
                        .frame(width: 6, height: Self.tall * (strength.map(Self.height) ?? 0.14))
                }
            }
            .frame(height: Self.tall, alignment: .bottom)
            .background(alignment: .bottom) {
                Rectangle().fill(.tertiary).frame(height: 1).padding(.horizontal, -4).padding(.bottom, Self.tall * Self.lineAt)
            }
            .animation(Theme.Motion.reduced ? nil : .snappy(duration: 0.18), value: knocks)
            .accessibilityHidden(true)
        }

        /// Each doubling of strength is the same step up; sixteen times the least knock fills the bar.
        static func height(_ strength: Double) -> Double {
            (lineAt + (1 - lineAt) * log2(max(strength, 0.01)) / 4).clamped(to: 0.14...1)
        }
    }

    /// Says what unlocking with a tap gives up, and takes the login password if the user still wants it.
    struct UnlockSheet: View {
        /// What kept a password from being saved.
        enum Refusal {
            case wrong, keychain

            /// What happened, then what to type: "login password" alone is taken for other passwords too.
            var words: String {
                self == .wrong ? "Wrong password. Type the one you unlock this Mac with." : "The keychain would not keep it."
            }

            /// The same for VoiceOver. After a wrong password the field takes the keyboard back at that very moment, and
            /// VoiceOver names it, which would cut an ordinary announcement short. By Apple's documentation one of high
            /// priority is said to its end.
            var spoken: AttributedString {
                var spoken = AttributedString(words)
                spoken.accessibilitySpeechAnnouncementPriority = .high
                return spoken
            }
        }

        /// True once the password is in the keychain.
        let done: (Bool) -> Void
        var save: (String) -> Bool
        /// What this Mac says about the password, asked before it is saved.
        var check: (String) -> LoginPassword.Verdict
        /// Has VoiceOver say something.
        var announce: (AttributedString) -> Void
        @State private var password: String
        /// Letters in place of dots. Every time the sheet opens it is dots.
        @State private var shown: Bool
        @State private var refusal: Refusal?
        @State private var checking = false
        /// Whether Cancel was pressed. The Mac's answer looks here before anything is saved, and it can come when
        /// the sheet has gone and its state with it, so this is held by reference.
        @State private var cancelled = Cancelled()
        private final class Cancelled { var isSet = false }
        /// Which of the two fields has the keyboard: the one for letters (true) or the one for dots (false). They
        /// take turns, and each has its own name here, so that asking for the keyboard always moves it. With one
        /// name for both, the dots did not get it back when the letters were hidden.
        @FocusState private var typing: Bool?
        /// The field that is owed the keyboard, from the press that swaps the fields until it has it.
        @State private var owed: Bool?

        /// `typed`, `shown` and `refusal` are what the sheet opens with, and only its pictures and checks set them.
        init(done: @escaping (Bool) -> Void, save: @escaping (String) -> Bool = { LoginPassword.save($0) },
             check: @escaping (String) -> LoginPassword.Verdict = { LoginPassword.check($0) },
             announce: @escaping (AttributedString) -> Void = { AccessibilityNotification.Announcement($0).post() },
             typed: String = "", shown: Bool = false, refusal: Refusal? = nil) {
            self.done = done
            self.save = save
            self.check = check
            self.announce = announce
            _password = State(initialValue: typed)
            _shown = State(initialValue: shown)
            _refusal = State(initialValue: refusal)
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                Label {
                    Text("Unlock this Mac with three taps?")
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor)
                }
                .font(.headline)
                Text("Three taps are not a secret. With this on, anyone who can touch this Mac can unlock it by tapping "
                     + "the case three times. Use it only where you would leave the Mac unlocked anyway.")
                    .fixedSize(horizontal: false, vertical: true)
                Text("Knurl keeps your login password in your keychain and types it at the lock screen. It stays on "
                     + "this Mac, and switching this off removes it.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                // 9, not 8: the field's border is drawn a point outside its frame, and this leaves the glyph the
                // 8 points off it that Cancel and Turn On stand apart.
                HStack(spacing: 9) {
                    Group {
                        if shown {
                            TextField("Login password", text: $password).autocorrectionDisabled()
                                .focused($typing, equals: true)
                        } else {
                            SecureField("Login password", text: $password).focused($typing, equals: false)
                        }
                    }
                    .textFieldStyle(.roundedBorder)
                    // The grey text inside is no name to VoiceOver, and goes once something is typed.
                    .accessibilityLabel("Login password")
                    .onSubmit(turnOn)
                    // Knurl's own glyph and no words: a third button beside Cancel and Turn On was one too many.
                    // It takes a press over the field's whole height, and says what it does to a pointer that
                    // rests on it and to VoiceOver.
                    Button { reveal(!shown) } label: {
                        PasswordGlyph(isOn: shown).frame(width: 22, height: 22).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(shown ? "Hide password" : "Show password")
                    .accessibilityLabel("Show password")
                    .accessibilityValue(shown ? "On" : "Off")
                    .accessibilityAddTraits(.isToggle)
                }
                .disabled(checking)
                if let refusal {
                    Text(refusal.words)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    if checking {
                        ProgressView().controlSize(.small)
                        Text("Checking…").foregroundStyle(.secondary)
                    }
                    Spacer()
                    // Also while the Mac is still being asked: its answer is then thrown away.
                    Button("Cancel", role: .cancel) {
                        cancelled.isSet = true
                        done(false)
                    }
                    .keyboardShortcut(.cancelAction)
                    Button("Turn On", action: turnOn)
                        .keyboardShortcut(.defaultAction)
                        .disabled(password.isEmpty || checking)
                }
            }
            .padding(20)
            .frame(width: 440)
            // Only Cancel closes the sheet, so that an answer still on its way always hears of it. Left to itself,
            // macOS also closes a sheet on Escape without pressing Cancel.
            .interactiveDismissDisabled()
            .onChange(of: password) { refusal = nil }
            // What only shows is not heard: the keyboard is in the field, or nowhere while the Mac is asked.
            .onChange(of: checking) { if checking { announce("Checking") } }
            .onChange(of: refusal) { if let refusal { announce(refusal.spoken) } }
            .onChange(of: typing) { was, now in
                if now == true { leaveAsTyped() }
                handOver(from: was, to: now)
            }
        }

        /// Asks the Mac about the password first, and saves only one it did not call wrong: a slip here would
        /// otherwise show only at the lock screen, as a wrong password typed there.
        private func turnOn() {
            guard !password.isEmpty, !checking else { return }
            let (typed, check, cancelled) = (password, check, cancelled)
            (checking, refusal) = (true, nil)
            // The Mac takes a moment over a password, and longer over a wrong one.
            DispatchQueue.global(qos: .userInitiated).async {
                let verdict = check(typed)
                DispatchQueue.main.async {
                    guard !cancelled.isSet else { return }
                    checking = false
                    switch LoginPassword.keep(typed, judged: verdict, savedBy: save) {
                    case .kept: done(true)
                    case .refused: refusal = .keychain
                    case .wrong:
                        refusal = .wrong
                        // The field was off while the Mac was asked. It takes the keyboard back to be corrected.
                        DispatchQueue.main.async { typing = shown }
                    }
                }
            }
        }

        /// Dots to letters, or back. Another kind of field takes the first one's place. If the first one had the
        /// keyboard, the new one is owed it. A field that did not have it is not given it: someone who reached the
        /// glyph with the Tab key stays on it.
        private func reveal(_ wanted: Bool) {
            if NSApp.keyWindow?.firstResponder is NSTextView { owed = wanted }
            shown = wanted
        }

        /// Keeps macOS from changing what is typed in the field for letters. That is an ordinary field, and in those
        /// macOS swaps in the user's text replacements: a password with one in it went to the check as another. It
        /// may also complete a word ahead of the cursor, and a space in the password would accept that.
        private func leaveAsTyped() {
            guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView else { return }
            editor.enabledTextCheckingTypes = 0
            editor.inlinePredictionType = .no
        }

        /// Hands the keyboard to the field that took another's place. The field that went lets go of the keyboard
        /// in its own time, which `typing` shows by turning nil, and only then can the new field be given it: asked
        /// for sooner, it was lost in 3 to 5 presses of 50. macOS hands a field the keyboard with everything
        /// selected, so that the next key would wipe the password. The cursor goes to the end instead.
        private func handOver(from was: Bool?, to now: Bool?) {
            guard let next = owed else { return }
            if now == nil, was == !next {
                typing = next
            } else {
                owed = nil
                guard now == next, let editor = NSApp.keyWindow?.firstResponder as? NSTextView else { return }
                editor.setSelectedRange(NSRange(location: editor.string.utf16.count, length: 0))
            }
        }
    }

    /// A slider that snaps to `step` and stays inside `range`, with its value read out beside it.
    struct LevelSlider: View {
        @ObservedObject var store: SettingsStore
        let title: String
        let caption: String
        let keyPath: WritableKeyPath<KnurlSettings, Double>
        let range: ClosedRange<Double>
        let step: Double
        let format: String

        var body: some View {
            let value = Binding(
                get: { store.settings[keyPath: keyPath].clamped(to: range) },
                set: { store.settings[keyPath: keyPath] = (($0 / step).rounded() * step).clamped(to: range) })
            let readout = String(format: format, value.wrappedValue)
            LabeledContent {
                Slider(value: value, in: range)
                    .frame(width: 168)
                    .accessibilityLabel(title)
                    .accessibilityValue(readout)
                Text(readout)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 60, alignment: .trailing)
            } label: {
                Text(title)
                Text(caption)
            }
        }
    }
}

/// A system menu where the pointer is, for picking what a zone on the drawing does.
enum PopUpMenu {
    struct Entry {
        var title: String
        var symbol: String
        var isOn: Bool
        var pick: () -> Void
    }

    /// `nil` in the list is a separator.
    static func show(_ entries: [Entry?]) {
        let menu = make(entries)
        // On the next turn of the run loop, once the click that asked for the menu is over.
        DispatchQueue.main.async { menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil) }
    }

    private static func make(_ entries: [Entry?]) -> NSMenu {
        let menu = NSMenu()
        for entry in entries {
            guard let entry else {
                menu.addItem(.separator())
                continue
            }
            let item = NSMenuItem(title: entry.title, action: #selector(Runner.run(_:)), keyEquivalent: "")
            item.target = runner
            item.representedObject = entry.pick
            item.image = NSImage(systemSymbolName: entry.symbol, accessibilityDescription: nil)
            item.state = entry.isOn ? .on : .off
            menu.addItem(item)
        }
        return menu
    }

    #if DEBUG
    /// Choosing an item runs its closure, which has to survive the trip through the menu item.
    static func selfCheck() {
        var picked = ""
        let menu = make([Entry(title: "One", symbol: "circle", isOn: true) { picked += "1" }, nil,
                         Entry(title: "Two", symbol: "circle", isOn: false) { picked += "2" }])
        assert(menu.items.map(\.isSeparatorItem) == [false, true, false])
        assert(menu.items[0].state == .on && menu.items[2].state == .off)
        menu.performActionForItem(at: 2)
        menu.performActionForItem(at: 0)
        assert(picked == "21", "menu items ran \"\(picked)\", expected \"21\"")
    }
    #endif

    private static let runner = Runner()

    private final class Runner: NSObject {
        @objc func run(_ item: NSMenuItem) {
            (item.representedObject as? () -> Void)?()
        }
    }
}

extension EdgeTarget {
    /// The order a menu lists them in; `nil` is a separator before "Off".
    static var menuOrder: [EdgeTarget?] { allCases.filter { $0 != .off } + [nil, .off] }
}

extension CornerAction.Kind {
    /// The order a menu lists them in; `nil` is a separator. The two that ask for a detail sit together, "Nothing" last.
    static var menuOrder: [CornerAction.Kind?] {
        let needsDetail = allCases.filter { $0.action() == nil }
        return allCases.filter { $0 != .none && !needsDetail.contains($0) } + [nil] + needsDetail + [nil, CornerAction.Kind.none]
    }
}
