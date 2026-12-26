import AppKit
import KnurlCore
import SwiftUI

/// What the overlay is showing. Main thread only.
final class HUDModel: ObservableObject {
    enum Content: Hashable {
        case meter(target: EdgeTarget, edge: PadEdge)
        /// `corner` nil is the middle of the bottom edge.
        case toast(corner: PadCorner?, symbol: String, label: String)
        /// A few words where the meter would have been: why a slide moves nothing, or what it has done to an app that
        /// does not say where its video is.
        case note(edge: PadEdge, symbol: String, label: String)

        /// Whatever a note says, it is the same note, and its words change where they stand.
        var id: Self {
            guard case let .note(edge, symbol, _) = self else { return self }
            return .note(edge: edge, symbol: symbol, label: "")
        }
    }

    @Published var content: Content?
    /// What may show in front of the lock screen, from when it was asked for there until it has gone. The panel there
    /// draws nothing else, whatever `content` is. Where it belongs is asked again as it goes on: a slide can begin on a
    /// dark display and light it.
    @Published var contentAtLockScreen: Content?
    @Published var visible = false
    @Published var level = 0.0
    /// How far past an end the finger has pushed; stretches the meter like a rubber band.
    @Published var overshoot = 0.0
    @Published var muted = false
    @Published var available = true
    /// Where in which length a player is, in seconds, for a meter of the playback position.
    @Published var track: MeterView.Track?
    /// The picture of the player that is moved, for the same meter. nil for a player whose app is not found.
    @Published var mark: NSImage?
    /// Menu bar and Dock, so the HUD never sits under them.
    @Published var insets = EdgeInsets()
}

/// The on-screen feedback: a meter that hugs the screen edge matching the trackpad edge under your finger,
/// and a small toast in the screen corner matching the trackpad corner you tapped. Main thread only.
final class HUD {
    static let shared = HUD()

    let model = HUDModel()
    private var panel: NSPanel?
    private var pendingHide: DispatchWorkItem?

    private let isLocked: () -> Bool
    private let isDark: () -> Bool
    private let timeAsleep: () -> Double
    private let makeSpace: (NSWindow) -> LockScreenSpace?
    /// In front of the lock screen the overlay has a second panel, in a space of its own, and the one on the desktop
    /// is left as it is. Made when one is first needed there, kept from then on, and nil if macOS would not have it.
    private lazy var lockScreen = makeSpace(makeLockScreenPanel())
    /// The same, for as long as an overlay is there.
    private var raised: LockScreenSpace?
    /// macOS has said that the display went dark, and not yet that it is lit. Its word is kept: at a lock screen of macOS
    /// 26.5.2, asked in the moment it said so, it still answered that the display was awake.
    private var saidDark = false
    /// How long the Mac had slept in all when the overlay that is up was asked for.
    private var asleepBefore = 0.0

    #if DEBUG
    /// For the self-test, which has to find these windows: the first to put it where it should not be.
    var window: NSWindow? { panel }
    var lockScreenSpace: LockScreenSpace? { lockScreen }
    #endif

    /// The self-test says that the Mac is locked and its display dark when they are not, that it has slept when it has
    /// not, that macOS refuses the space when it does not, and what macOS gives notice of, on a center of its own where
    /// nothing else hears it.
    init(isLocked: @escaping () -> Bool = { Session.isLocked }, isDark: @escaping () -> Bool = { Session.displayIsAsleep },
         timeAsleep: @escaping () -> Double = { Session.timeAsleep },
         makeSpace: @escaping (NSWindow) -> LockScreenSpace? = { LockScreenSpace(holding: $0) }, notices: NotificationCenter? = nil) {
        self.isLocked = isLocked
        self.isDark = isDark
        self.timeAsleep = timeAsleep
        self.makeSpace = makeSpace
        func watch(_ name: Notification.Name, in center: NotificationCenter = NSWorkspace.shared.notificationCenter,
                   _ change: @escaping (HUD) -> Void) {
            (notices ?? center).addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                if let self { change(self) }
            }
        }
        watch(.init("com.apple.screenIsUnlocked"), in: DistributedNotificationCenter.default()) { $0.leaveLockScreen(because: "the Mac was unlocked") }
        watch(NSWorkspace.sessionDidResignActiveNotification) { $0.leaveLockScreen(because: "another account has the screen") }
        watch(NSWorkspace.screensDidSleepNotification) { $0.displayChanged(toDark: true) }
        watch(NSWorkspace.screensDidWakeNotification) { $0.displayChanged(toDark: false) }
        // No timer runs while the Mac sleeps, and a finger that lifts is not heard. What was up would be back at the wake.
        watch(NSWorkspace.willSleepNotification) { $0.leaveLockScreen(because: "the Mac is going to sleep") }
    }

    /// `level` nil means the target cannot be controlled right now (no backlight, an HDMI audio output…).
    func beginMeter(target: EdgeTarget, edge: PadEdge, level: Double?, muted: Bool) {
        place(.meter(target: target, edge: edge), mayShowAtLockScreen: true)
        model.track = nil
        model.mark = nil
        model.level = level ?? 0
        model.overshoot = 0
        model.muted = muted
        model.available = level != nil
        present(.meter(target: target, edge: edge))
        if level == nil { hide(after: 1.2) }
    }

    func updateMeter(level: Double, overshoot: Double, muted: Bool) {
        model.level = level
        model.overshoot = overshoot
        model.muted = muted
        placeAgainAtLockScreen()
    }

    /// `mark` is the picture of the player that is moved. It stands where the edge's symbol would.
    func beginMeter(target: EdgeTarget, edge: PadEdge, playhead: Playhead, mark: NSImage?) {
        beginMeter(target: target, edge: edge, level: 0, muted: false)
        model.mark = mark
        updateMeter(playhead: playhead, overshoot: 0)
    }

    func updateMeter(playhead: Playhead, overshoot: Double) {
        let now = ProcessInfo.processInfo.systemUptime
        model.track = .init(place: playhead.place(at: now), length: playhead.length)
        updateMeter(level: playhead.share(at: now), overshoot: overshoot, muted: false)
    }

    /// The finger has gone and the video is still on its way. Its meter stays up and says where to, for as long as it
    /// is the one that is up: what has gone, or has made room for something else, is not brought back.
    func keepMeter(playhead: Playhead) {
        guard model.visible, case .meter(target: .playback, _) = model.content else { return }
        updateMeter(playhead: playhead, overshoot: 0)
        hide(after: 0.9)
    }

    /// Why a slide moves nothing, where its meter would have been.
    func note(_ label: String, symbol: String, edge: PadEdge, atLockScreen: Bool = false) {
        place(.note(edge: edge, symbol: symbol, label: label), mayShowAtLockScreen: atLockScreen)
        present(.note(edge: edge, symbol: symbol, label: label))
        hide(after: 1.2)
    }

    /// What a slide has done so far to an app that is moved with its own keys, where its meter would have been. Like
    /// one it stays until `endMeter`, unless the finger has gone already.
    func count(_ label: String, edge: PadEdge, fingerIsDown: Bool) {
        let content = HUDModel.Content.note(edge: edge, symbol: EdgeTarget.playback.symbol, label: label)
        if model.visible, model.content?.id == content.id {
            pendingHide?.cancel()
            withAnimation(Theme.Motion.reduced ? nil : Theme.Motion.snappy) { model.content = content }
        } else {
            place(content, mayShowAtLockScreen: false)
            present(content)
        }
        if !fingerIsDown { hide(after: 0.9) }
    }

    func endMeter() {
        if case .toast = model.content { return }
        guard model.visible else { return }
        withAnimation(Theme.Motion.snappy) { model.overshoot = 0 }
        hide(after: 0.9)
    }

    /// `atLockScreen` lets the label show in front of the lock screen too, for whoever stands there to read.
    func toast(corner: PadCorner?, symbol: String, label: String, atLockScreen: Bool = false) {
        place(.toast(corner: corner, symbol: symbol, label: label), mayShowAtLockScreen: atLockScreen)
        present(.toast(corner: corner, symbol: symbol, label: label))
        hide(after: 1.2)
    }

    private func present(_ content: HUDModel.Content) {
        pendingHide?.cancel()
        model.content = content
        asleepBefore = timeAsleep()
        confirmSeen()
        guard !model.visible else { return }
        let animation: Animation = Theme.Motion.reduced ? .easeOut(duration: 0.12) : .spring(response: 0.3, dampingFraction: 0.76)
        withAnimation(animation) { model.visible = true }
    }

    private func hide(after delay: TimeInterval) {
        pendingHide?.cancel()
        let fadeOut = DispatchWorkItem { [weak self] in
            guard let self else { return }
            withAnimation(.easeOut(duration: 0.2)) { self.model.visible = false }
            let takeDown = DispatchWorkItem { [weak self] in
                guard let self, !self.model.visible else { return }
                self.panel?.orderOut(nil)
                self.raised?.takeDown()
                self.raised = nil
                self.model.contentAtLockScreen = nil
            }
            self.pendingHide = takeDown
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: takeDown)
        }
        pendingHide = fadeOut
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: fadeOut)
    }

    /// In front of the lock screen, if there is one and it may carry this overlay, and on the desktop otherwise. At a
    /// lock screen the desktop is behind it, so one that may not show there, or that macOS will not have there, is
    /// not seen.
    private func place(_ content: HUDModel.Content, mayShowAtLockScreen fit: Bool) {
        model.contentAtLockScreen = fit && isLocked() ? content : nil
        if LockScreen.mayCarryOverlay(fit: fit, locked: model.contentAtLockScreen != nil, accountOnScreen: Session.isOnScreen,
                                      displayLit: isLit) {
            if raise(content) { return }
            model.contentAtLockScreen = nil
        }
        raised?.takeDown()
        raised = nil
        placeOnPointerScreen()
    }

    /// Not once the Mac has slept since the overlay was asked for. The notice of a sleep takes away what is up by then,
    /// but a touch can still ask for one after it, and that one would be back with the light at the wake.
    private func placeAgainAtLockScreen() {
        guard let content = model.contentAtLockScreen else { return }
        place(content, mayShowAtLockScreen: timeAsleep() - asleepBefore < 0.5)
    }

    /// False if macOS would not have the overlay in front of the lock screen.
    private func raise(_ content: HUDModel.Content) -> Bool {
        guard let screen = pointerScreen, let lockScreen else { return false }
        cover(screen, with: lockScreen.window)
        switch content {
        // The middle of the bottom edge is where macOS draws the account's picture and the password field.
        case .meter(_, .bottom), .note(.bottom, _, _), .toast(nil, _, _): model.insets.bottom = max(model.insets.bottom, Self.loginHeight)
        default: break
        }
        guard lockScreen.show() else { return false }
        guard raised == nil else { return true }
        raised = lockScreen
        Log.add(.app, "lock screen overlay: put in its own space, and macOS told to show that")
        // The touch that asks for an overlay can be the one that lights a dark lock screen. What is shown while it
        // lights up is dropped again a fraction of a second later: so say the notes of another project, nocta, on macOS
        // 26.6.2. At the one wake watched on 26.5.2 nothing was. It costs little to say it twice more, the second time
        // before a label begins to fade, at 1.2 s.
        for delay in [0.4, 0.8] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, model.visible, raised != nil else { return }
                noteAtLockScreen("\(delay) s later")
                placeAgainAtLockScreen()
            }
        }
        return true
    }

    /// How far the account's picture and the password field reach up from the bottom of the screen, in points. Not
    /// measured here: two other projects give 177, and at most 180, for macOS 26 on MacBook displays of 1710 by 1107
    /// and 1512 by 982 points.
    private static let loginHeight: CGFloat = 180

    /// What was in front of the lock screen goes with it at once. If the overlay is not over yet, the rest of it is on
    /// the desktop.
    private func leaveLockScreen(because why: String) {
        guard let content = model.contentAtLockScreen else { return }
        Log.add(.app, "lock screen overlay: taken away, \(why)")
        place(content, mayShowAtLockScreen: false)
    }

    /// It goes with the light too, and comes back with it if it is not over yet.
    private func displayChanged(toDark dark: Bool) {
        saidDark = dark
        guard model.contentAtLockScreen != nil else { return }
        placeAgainAtLockScreen()
        noteAtLockScreen(dark ? "the display went dark" : "the display lit up")
    }

    private var isLit: Bool { !saidDark && !isDark() }

    /// When a full-screen space closes while this panel is ordered out, which it nearly always is, macOS leaves
    /// the panel on the one space it lands on. It still puts the panel on spaces made afterwards, and never
    /// again on those that were there before. So the overlay stopped showing over the apps somebody keeps in
    /// full screen and went on showing on the desktop. Setting the panel's behaviour again does nothing for it.
    /// macOS says as soon as a panel is ordered in whether it is on the space in front, and one that is not is
    /// given up for a new one on the spot. Seen on macOS 26.5; `Knurl --selftest --overlay` goes through all of it.
    private func placeOnPointerScreen() {
        guard let screen = pointerScreen else { return }
        order(onto: screen)
        if let stranded = panel, !stranded.isOnActiveSpace, canBeSeenAtAll {
            note("overlay window was not on the space in front, made again")
            stranded.orderOut(nil)
            panel = nil
            order(onto: screen)
        }
    }

    private var pointerScreen: NSScreen? {
        let pointer = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main
    }

    private func order(onto screen: NSScreen) {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        cover(screen, with: panel)
        panel.orderFrontRegardless()
    }

    private func cover(_ screen: NSScreen, with panel: NSWindow) {
        if panel.frame != screen.frame { panel.setFrame(screen.frame, display: false) }
        let frame = screen.frame, visible = screen.visibleFrame
        model.insets = EdgeInsets(top: frame.maxY - visible.maxY, leading: visible.minX - frame.minX,
                                  bottom: visible.minY - frame.minY, trailing: frame.maxX - visible.maxX)
    }

    /// A second look, a moment after each showing: whether macOS says this one can be seen. Being on the space
    /// in front is not all there is to that, and the developer build keeps what it was told.
    private func confirmSeen(mayRemake: Bool = true) {
        noteAtLockScreen("asked for")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, model.visible, model.contentAtLockScreen == nil, let panel, panel.isVisible else { return }
            let (drawn, here) = (panel.occlusionState.contains(.visible), panel.isOnActiveSpace)
            note("overlay \(drawn && here ? "seen" : "not seen") (macOS: drawn \(drawn), on the space in front \(here))"
                + (mayRemake ? "" : ", made again"))
            guard !(drawn && here), mayRemake, canBeSeenAtAll else { return }
            panel.orderOut(nil)
            self.panel = nil
            placeOnPointerScreen()
            confirmSeen(mayRemake: false)
        }
    }

    /// Nothing on the desktop can be seen at the lock screen or with the display off, and there a new panel would
    /// change nothing.
    private var canBeSeenAtAll: Bool {
        !Session.isLocked && Session.isOnScreen && CGDisplayIsAsleep(CGMainDisplayID()) == 0
    }

    /// The developer build writes down what macOS said about each showing, with nothing about what was on the
    /// screen, so that an overlay that goes missing some other way leaves a record of when.
    private func note(_ line: @autoclosure () -> String) {
        #if DEBUG
        let line = line()
        Log.add(.app, line)
        Log.journal(line, in: "overlay-journal.txt")
        #endif
    }

    /// The same for an overlay asked for while the Mac is locked: where it went, and what macOS says of it there.
    private func noteAtLockScreen(_ moment: String) {
        #if DEBUG
        guard isLocked() else { return }
        Log.add(.app, "lock screen overlay: \(moment), the Mac is locked, display \(isLit ? "lit" : "dark"), "
            + "this account \(Session.isOnScreen ? "has" : "does not have") the screen, "
            + (raised.map { "in front of the lock screen: \($0.report)" }
                ?? (model.contentAtLockScreen != nil ? "not in front of the lock screen for now" : "left behind the lock screen")))
        #endif
    }

    /// One transparent, click-through panel covering the screen; the SwiftUI content positions itself inside it.
    private func makePanel(atLockScreen: Bool = false) -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        let host = NSHostingView(rootView: HUDRootView(model: model, isAtLockScreen: atLockScreen))
        host.sizingOptions = []
        panel.contentView = host
        return panel
    }

    /// The same panel for the space in front of the lock screen, and on no other. Several projects that do this also
    /// let it be seen before a login, which the second line does. Whether a lock screen asks for that was not tried.
    private func makeLockScreenPanel() -> NSPanel {
        let panel = makePanel(atLockScreen: true)
        panel.collectionBehavior.remove(.canJoinAllSpaces)
        panel.canBecomeVisibleWithoutLogin = true
        return panel
    }
}

struct HUDRootView: View {
    @ObservedObject var model: HUDModel
    var isAtLockScreen = false

    var body: some View {
        ZStack(alignment: alignment) {
            Color.clear
            if model.visible, let content = model.content, !isAtLockScreen || content == model.contentAtLockScreen {
                Group {
                    switch content {
                    case let .meter(target, edge):
                        // Whoever stands at a lock screen is not told which player it is: the edge's symbol stands there.
                        MeterView(target: target, vertical: edge.isVertical, level: model.level,
                                  overshoot: model.overshoot, muted: model.muted, available: model.available, track: model.track,
                                  mark: isAtLockScreen ? nil : model.mark)
                    case let .toast(_, symbol, label), let .note(_, symbol, label):
                        ToastView(symbol: symbol, label: label)
                    }
                }
                .padding(16)
                .transition(transition(for: content))
                .id(content.id)
            }
        }
        .padding(model.insets)
        .environment(\.colorScheme, .dark)
        .allowsHitTesting(false)
    }

    private var alignment: Alignment {
        switch model.content {
        case let .meter(_, edge), let .note(edge, _, _):
            switch edge {
            case .left: .leading
            case .right: .trailing
            case .top: .top
            case .bottom: .bottom
            }
        case let .toast(corner, _, _):
            switch corner {
            case .topLeft: .topLeading
            case .topRight: .topTrailing
            case .bottomLeft: .bottomLeading
            case .bottomRight: .bottomTrailing
            case nil: .bottom
            }
        case nil: .center
        }
    }

    /// Arrives from the screen edge it belongs to; leaves by fading in place.
    private func transition(for content: HUDModel.Content) -> AnyTransition {
        guard !Theme.Motion.reduced else { return .opacity }
        let travel: CGFloat = 22
        let offset: CGSize
        switch content {
        case let .meter(_, edge), let .note(edge, _, _):
            switch edge {
            case .left: offset = CGSize(width: -travel, height: 0)
            case .right: offset = CGSize(width: travel, height: 0)
            case .top: offset = CGSize(width: 0, height: -travel)
            case .bottom: offset = CGSize(width: 0, height: travel)
            }
        case let .toast(corner, _, _):
            offset = CGSize(width: 0, height: corner == .topLeft || corner == .topRight ? -travel : travel)
        }
        return .asymmetric(insertion: .offset(offset).combined(with: .opacity).combined(with: .scale(scale: 0.92)),
                           removal: .opacity.combined(with: .scale(scale: 0.96)))
    }
}

/// A capsule of system glass that fills like a level gauge. The number and glyph are drawn twice, light on
/// the glass and dark on the fill, so they stay readable while the fill passes under them.
struct MeterView: View {
    let target: EdgeTarget
    let vertical: Bool
    let level: Double
    var overshoot = 0.0
    var muted = false
    var available = true
    var track: Track?
    /// Drawn in place of the symbol.
    var mark: NSImage?

    struct Track: Equatable {
        /// In seconds.
        var place: Double, length: Double
    }

    static let long: CGFloat = 188
    static let short: CGFloat = 44
    /// How wide a player's mark is drawn. A symbol of the meter is about as high.
    static let markSize: CGFloat = 20

    var body: some View {
        let shape = Capsule(style: .continuous)
        // A muted or unavailable level is shown faint, and nothing is drawn dark on a faint fill.
        let solid = available && !muted
        ZStack {
            labels.foregroundStyle(.white)
            filled(Color.white.opacity(solid ? 0.94 : 0.3))
            if solid {
                labels
                    .foregroundStyle(Color.black.opacity(0.8))
                    .mask { filled(.black) }
            }
        }
        .frame(width: vertical ? breadth : Self.long, height: vertical ? Self.long : Self.short)
        .clipShape(shape)
        .hudSurface(in: shape)
        .scaleEffect(x: vertical ? 1 : stretch, y: vertical ? stretch : 1, anchor: stretchAnchor)
        .accessibilityElement()
        .accessibilityLabel(spokenLabel)
    }

    /// What VoiceOver is told. Where a player's mark shows, the name that the mark carries comes with it.
    var spokenLabel: String {
        let state = !available ? "unavailable" : track.map(spoken) ?? "\(Int((level * 100).rounded())) percent"
        guard let player = mark?.accessibilityDescription, !player.isEmpty else { return "\(target.title) \(state)" }
        return "\(target.title) in \(player), \(state)"
    }

    private func spoken(_ track: Track) -> String {
        func time(_ seconds: Double) -> String {
            Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide, fractionalPart: .hide(rounded: .down)))
        }
        return "\(time(track.place)) of \(time(track.length))"
    }

    /// `fill` over the part of the capsule that the level has reached.
    private func filled(_ fill: Color) -> some View {
        GeometryReader { proxy in
            fill
                .frame(width: vertical ? proxy.size.width : proxy.size.width * level,
                       height: vertical ? proxy.size.height * level : proxy.size.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: vertical ? .bottom : .leading)
        }
    }

    private var stretch: CGFloat { 1 + 0.06 * CGFloat(tanh(abs(overshoot) * 8)) }

    /// Stretch away from the end being pushed against.
    private var stretchAnchor: UnitPoint {
        if vertical { return overshoot >= 0 ? .bottom : .top }
        return overshoot >= 0 ? .leading : .trailing
    }

    private var symbol: String {
        switch target {
        case .volume: muted || level == 0 ? "speaker.slash.fill" : "speaker.wave.3.fill"
        case .brightness: "sun.max.fill"
        case .keyboard: "light.max"
        case .playback, .off: target.symbol
        }
    }

    @ViewBuilder private var labels: some View {
        let number = figures.monospacedDigit()
        if vertical {
            VStack(spacing: 0) {
                number
                Spacer(minLength: 0)
                glyph
            }
            .padding(.top, 16)
            .padding(.bottom, glyphInset)
        } else {
            HStack(spacing: 0) {
                glyph
                Spacer(minLength: 0)
                number
            }
            .padding(.leading, glyphInset)
            .padding(.trailing, 16)
        }
    }

    @ViewBuilder private var glyph: some View {
        if let mark {
            Image(nsImage: mark).resizable().interpolation(.high).frame(width: Self.markSize, height: Self.markSize)
        } else {
            // The waveform is bars and nothing else, and macOS fades the bars of a symbol that the level has not reached:
            // at the start of a track none of it would be left to see. So the playback position's is drawn whole.
            Image(systemName: symbol, variableValue: target == .playback ? nil : level).font(.title3.weight(.semibold))
        }
    }

    /// A symbol stands as far in as the figures do. A mark is round like the meter's end and stands in the middle of
    /// that, with the same room around it on three sides.
    private var glyphInset: CGFloat { mark == nil ? 16 : (breadth - Self.markSize) / 2 }

    /// A time with hours in it does not fit across an upright meter, so that one is drawn wider and its figures smaller.
    private var hasHours: Bool { track.map { $0.length >= 3600 } ?? false }

    /// How far it is across the meter.
    private var breadth: CGFloat { vertical && hasHours ? 56 : Self.short }

    /// The level, or the time gone with the whole time under it.
    @ViewBuilder private var figures: some View {
        if let track {
            VStack(alignment: vertical ? .center : .trailing, spacing: 0) {
                Text(Playhead.text(track.place))
                    .font(.system(vertical && hasHours ? .caption : .callout, design: .rounded).weight(.semibold))
                Text(Playhead.text(track.length)).font(.system(.caption, design: .rounded).weight(.medium)).opacity(0.65)
            }
        } else {
            Text(available ? "\(Int((level * 100).rounded()))" : "–").font(.system(.callout, design: .rounded).weight(.semibold))
        }
    }
}

struct ToastView: View {
    let symbol: String
    let label: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.body.weight(.semibold))
            // A shortcut's name can be any length.
            Text(label).font(.body.weight(.medium)).contentTransition(.numericText())
                .lineLimit(1).truncationMode(.middle).frame(maxWidth: 240).fixedSize()
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .frame(height: 36)
        .hudSurface(in: Capsule(style: .continuous))
    }
}

#if DEBUG
extension HUD {
    static var snapshots: [Snapshot.Spec] {
        func scene(_ content: HUDModel.Content, level: Double = 0.64, muted: Bool = false, available: Bool = true, track: MeterView.Track? = nil,
                   mark: NSImage? = nil) -> some View {
            let model = HUDModel()
            model.content = content
            model.visible = true
            model.level = level
            model.muted = muted
            model.available = available
            model.track = track
            model.mark = mark
            return HUDRootView(model: model)
                .background(LinearGradient(colors: [Color(red: 0.14, green: 0.2, blue: 0.33), Color(red: 0.6, green: 0.38, blue: 0.3)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        func scrub(_ edge: PadEdge, at place: Double, of length: Double, mark: NSImage? = nil) -> some View {
            scene(.meter(target: .playback, edge: edge), level: place / length, track: .init(place: place, length: length), mark: mark)
        }
        func note(_ edge: PadEdge, _ label: String) -> some View {
            scene(.note(edge: edge, symbol: EdgeTarget.playback.symbol, label: label))
        }
        let size = CGSize(width: 480, height: 300)
        // The mark of every player that is on this Mac, and of every browser in which a page's seek bar is stepped: on
        // the glass where a track begins, on what is filled further in, and upright. For a developer to look at. The
        // marks are the apps' own, and none of these pictures is Knurl's to publish, so a run draws them only when it
        // names them.
        let marks = (Player.all.map(\.id) + SeekKeys.all.filter { $0.place == .page }.map(\.id)).flatMap { id -> [Snapshot.Spec] in
            guard let mark = Apps.mark(of: id) else { return [] }
            let name = "hud-mark-" + (Apps.name(of: id) ?? id).lowercased().replacingOccurrences(of: " ", with: "-")
            return [
                Snapshot.Spec(name + "-start", size: size, onlyWhenNamed: true) { scrub(.bottom, at: 4, of: 225, mark: mark) },
                Snapshot.Spec(name, size: size, onlyWhenNamed: true) { scrub(.bottom, at: 83, of: 225, mark: mark) },
                Snapshot.Spec(name + "-upright", size: size, onlyWhenNamed: true) { scrub(.right, at: 83, of: 225, mark: mark) },
                Snapshot.Spec(name + "-upright-film", size: size, onlyWhenNamed: true) { scrub(.right, at: 5025, of: 7384, mark: mark) },
            ]
        }
        return marks + [
            Snapshot.Spec("hud-scrub-song", size: size) { scrub(.bottom, at: 83, of: 225) },
            Snapshot.Spec("hud-scrub-song-start", size: size) { scrub(.bottom, at: 4, of: 225) },
            Snapshot.Spec("hud-scrub-film", size: size) { scrub(.bottom, at: 5025, of: 7384) },
            Snapshot.Spec("hud-scrub-upright", size: size) { scrub(.right, at: 83, of: 225) },
            Snapshot.Spec("hud-scrub-upright-film", size: size) { scrub(.right, at: 5025, of: 7384) },
            Snapshot.Spec("hud-scrub-nothing", size: size) {
                scene(.note(edge: .bottom, symbol: EdgeTarget.playback.symbol, label: "Nothing to scrub"))
            },
            Snapshot.Spec("hud-scrub-connect", size: size) {
                scene(.note(edge: .right, symbol: EdgeTarget.playback.symbol, label: "Connect Spotify in Settings"))
            },
            // What a slide says that presses an app's own keys, or why it presses none.
            Snapshot.Spec("hud-seek-steps", size: size) { note(.bottom, SeekKeys.all[0].told(4)) },
            Snapshot.Spec("hud-seek-seconds", size: size) { note(.right, SeekKeys.all[7].told(-2)) },
            Snapshot.Spec("hud-seek-text", size: size) { note(.bottom, KeyScene.Refusal.text.note(in: "Safari")) },
            Snapshot.Spec("hud-seek-elsewhere", size: size) { note(.right, KeyScene.Refusal.elsewhere.note(in: "Safari")) },
            Snapshot.Spec("hud-seek-no-video", size: size) { note(.bottom, "No playing video found") },
            Snapshot.Spec("hud-volume", size: size) { scene(.meter(target: .volume, edge: .right)) },
            Snapshot.Spec("hud-volume-low", size: size) { scene(.meter(target: .volume, edge: .right), level: 0.08) },
            Snapshot.Spec("hud-brightness", size: size) { scene(.meter(target: .brightness, edge: .left), level: 0.82) },
            Snapshot.Spec("hud-keyboard", size: size) { scene(.meter(target: .keyboard, edge: .top), level: 0.4) },
            Snapshot.Spec("hud-unavailable", size: size) { scene(.meter(target: .keyboard, edge: .top), level: 0, available: false) },
            Snapshot.Spec("hud-toast", size: size) { scene(.toast(corner: .topRight, symbol: "speaker.slash.fill", label: "Muted")) },
            Snapshot.Spec("hud-toast-palm", size: size) { scene(.toast(corner: nil, symbol: "rectangle.3.group", label: "Mission Control")) },
            Snapshot.Spec("hud-toast-long", size: size) {
                scene(.toast(corner: .topRight, symbol: "square.2.layers.3d",
                             label: "Start the Friday afternoon focus session and close everything else"))
            },
        ]
    }
}
#endif
