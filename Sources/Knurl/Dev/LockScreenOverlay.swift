#if DEBUG
import AppKit
import KnurlCore

extension LockScreenSpace {
    /// What macOS says of the window now, for the overlay journal. Nothing about what is drawn in it, or about the
    /// other windows but how many of them are in front.
    var report: String {
        let windows = SelfTest.windowsOnScreen()
        func place(_ index: Int?) -> String { index.map { "number \($0 + 1)" } ?? "not on the screen" }
        let lockScreen = Session.lockScreenProcess
        return "SLSSpaceAddWindowsAndRemoveFromSpaces returned \(returned.add), SLSShowSpaces returned \(returned.show), "
            + "in space \(spaces(of: window)) at level \(level), window level \(window.level.rawValue), "
            + "drawn \(window.occlusionState.contains(.visible)), on the space in front \(window.isOnActiveSpace); "
            + "from the front it is \(place(windows.firstIndex { $0.number == window.windowNumber })) of \(windows.count), "
            + "the lock screen's first window \(place(windows.firstIndex { $0.owner == lockScreen }))"
    }
}

extension SelfTest {
    /// The windows on the screen, from the front, as the window server stacks them.
    static func windowsOnScreen() -> [(number: Int, owner: pid_t, frame: CGRect)] {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.map {
            let frame = ($0[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } ?? .null
            return ($0[kCGWindowNumber as String] as? Int ?? 0, $0[kCGWindowOwnerPID as String] as? pid_t ?? 0, frame)
        }
    }

    /// The overlay in front of the lock screen, as far as that can be tried without one. Knurl is told that the Mac is
    /// locked, and a clear window in a space at the lock screen's level stands in for it, as macOS makes its own. Nothing
    /// is drawn, so nobody sees any of it. Whether it shows in front of the real one, only somebody there can say.
    static func lockScreenOverlayChecks(_ check: (String, Bool, String) -> Void) {
        NSApplication.shared.setActivationPolicy(.accessory)
        func clearWindow() -> NSWindow {
            let window = NSPanel(contentRect: NSRect(x: 40, y: 40, width: 60, height: 60), styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
            (window.isOpaque, window.backgroundColor, window.ignoresMouseEvents, window.isReleasedWhenClosed) = (false, .clear, true, false)
            return window
        }
        func place(_ window: NSWindow?) -> Int? { windowsOnScreen().firstIndex { $0.number == window?.windowNumber } }
        /// macOS brings a window in while events are handled, and takes up to a quarter of a second over it, or over
        /// taking one out. On a dark display it finishes neither: one that comes in stays at 98 % of its size, and one that
        /// is on every space stays listed after it was ordered out.
        func comes(_ wanted: () -> Bool) -> Bool {
            let end = Date().addingTimeInterval(1)
            while !wanted(), Date() < end { handleEvents(0.01) }
            return wanted()
        }
        func comesIn(_ window: NSWindow?) -> Bool { comes { place(window) != nil } }
        func goes(_ window: NSWindow?) -> Bool { comes { place(window) == nil } }
        var (locked, dark, asleep) = (true, false, 0.0)
        let notices = NotificationCenter()
        let hud = HUD(isLocked: { locked }, isDark: { dark }, timeAsleep: { asleep }, notices: notices)
        /// The overlay is placed as ever, and taken for over before anything of it is drawn.
        func unseen(_ ask: () -> Void) { ask(); hud.model.visible = false }
        let meter = { hud.beginMeter(target: .volume, edge: .right, level: 0.5, muted: false) }

        let name = "an overlay at the lock screen is in a space of its own, in front of one where the lock screen has its windows"
        let standIn = clearWindow()
        standIn.level = NSWindow.Level(2004) // what the lock screen's first window had, read at one
        guard let space = hud.lockScreenSpace, let lockScreen = LockScreenSpace(holding: standIn, level: 300), lockScreen.show() else {
            return check(name, false, "macOS would not have such a space")
        }
        let panel = space.window
        unseen(meter)
        let bothIn = comesIn(standIn) && comesIn(panel)
        _ = comes { panel.occlusionState.contains(.visible) } // for the report: on a dark display it never says so
        check(name, bothIn && place(panel)! < place(standIn)! && space.spaces(of: panel) == [space.id] && space.level == 400
                  && lockScreen.level == 300, space.report)
        func frame() -> CGRect? { windowsOnScreen().first { $0.number == panel.windowNumber }?.frame }
        let covers = panel.frame == panel.screen?.frame
            && (Session.displayIsAsleep || comes { frame()?.size == panel.screen?.frame.size })
        check("it covers the screen, takes neither the mouse nor the keyboard, and has made no panel on the desktop",
              covers && panel.ignoresMouseEvents && !panel.canBecomeKey && !panel.canBecomeMain && hud.window == nil,
              "at \(frame() ?? .null)")
        let beside = hud.model.insets.bottom
        unseen { hud.toast(corner: nil, symbol: "speaker.slash.fill", label: "Muted", atLockScreen: true) }
        check("a label at the middle of the bottom edge sits 180 points up there",
              hud.model.insets.bottom == max(180, beside), "\(hud.model.insets.bottom) points up, \(beside) for one at the side")

        unseen { hud.note("Nothing to scrub", symbol: EdgeTarget.playback.symbol, edge: .bottom, atLockScreen: true) }
        check("what a slide with nothing to scrub says shows there too, and sits 180 points up at the bottom edge",
              comesIn(panel) && hud.model.contentAtLockScreen == hud.model.content && hud.model.insets.bottom == max(180, beside),
              "\(hud.model.insets.bottom) points up")

        unseen { hud.toast(corner: .topRight, symbol: "bell.fill", label: "Overlay check") }
        check("a label that is not for the lock screen is left behind it",
              goes(panel) && comesIn(hud.window), "")
        let ordinary = hud.window.map(space.spaces) ?? []
        check("the panel on the desktop is on its spaces as ever, and not on Knurl's own",
              !ordinary.isEmpty && !ordinary.contains(space.id) && hud.window?.isOnActiveSpace == true && hud.window?.level == .screenSaver,
              "spaces \(ordinary), window level \(hud.window?.level.rawValue ?? 0)")

        hud.window?.orderOut(nil)
        unseen(meter)
        let raised = comesIn(panel) && hud.window?.isVisible == false
        locked = false
        hud.updateMeter(level: 0.6, overshoot: 0, muted: false)
        check("a meter there leaves with the lock screen, and is on the desktop from then on",
              raised && goes(panel) && hud.window?.isVisible == true && comesIn(hud.window), "")

        // Both panels show one model. With their views clear, this one can be asked what it draws: SwiftUI has layers in the
        // view for whatever it shows, and none otherwise. A cached picture would not do, because it leaves glass out.
        for window in [panel, hud.window] { window?.contentView?.alphaValue = 0 }
        func draws() -> Bool { panel.contentView?.layer?.sublayers?.isEmpty == false }
        locked = true
        unseen(meter)
        hud.model.visible = true
        let meterDrawn = comes(draws)
        hud.model.content = .toast(corner: .topRight, symbol: "bell.fill", label: "Overlay check")
        let labelLeftOut = comes { !draws() }
        hud.model.visible = false
        check("the panel in front of the lock screen draws the meter, and nothing that was not placed there",
              meterDrawn && labelLeftOut, "the meter drawn \(meterDrawn), a label from elsewhere left out \(labelLeftOut)")

        // From here on `locked` stays true, and `dark` false until a slide begins in the dark. It is the notice alone that
        // takes the overlay away: when macOS says that the display went dark it still answers that it is awake, as read
        // at a lock screen of macOS 26.5.2.
        func goes(on notice: Notification.Name) -> Bool {
            unseen(meter)
            let there = comesIn(panel)
            notices.post(name: notice, object: nil)
            return there && goes(panel)
        }
        let changeOfLevel = { hud.updateMeter(level: 0.6, overshoot: 0, muted: false) }
        func staysAway() -> Bool {
            changeOfLevel()
            handleEvents(0.2)
            return place(panel) == nil
        }
        check("it goes when macOS says that the Mac was unlocked, and stays away",
              goes(on: Notification.Name("com.apple.screenIsUnlocked")) && staysAway(), "")
        check("it goes when macOS says that another account has the screen, and stays away",
              goes(on: NSWorkspace.sessionDidResignActiveNotification) && staysAway(), "")
        let gone = goes(on: NSWorkspace.screensDidSleepNotification) && staysAway()
        notices.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
        check("it goes when macOS says that the display went dark, and comes back when macOS says that it is lit", gone && comesIn(panel), "")

        // As the Mac falls asleep and wakes. The finger may have lifted in between, and nobody told Knurl.
        let wentDark = goes(on: NSWorkspace.screensDidSleepNotification)
        notices.post(name: NSWorkspace.willSleepNotification, object: nil)
        notices.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
        check("one that was up when the Mac went to sleep does not come back when it wakes", wentDark && staysAway(), "")

        // A touch can still ask for one after macOS has said that the Mac is going to sleep. That one goes with the
        // light, and it is the sleep that keeps it from coming back with the light.
        notices.post(name: NSWorkspace.willSleepNotification, object: nil)
        unseen(meter)
        let askedLate = comesIn(panel)
        notices.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        let wentWithTheLight = goes(panel)
        asleep += 60
        notices.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
        check("nor does one that was asked for after macOS had said that the Mac was going to sleep",
              askedLate && wentWithTheLight && staysAway(), "asked for \(askedLate), gone with the light \(wentWithTheLight)")

        dark = true
        unseen(meter)
        let heldBack = goes(panel)
        dark = false
        changeOfLevel()
        check("a slide that begins on a dark display gets its meter there once the display is lit", heldBack && comesIn(panel), "")
        hud.window?.orderOut(nil)
        space.takeDown()

        // macOS refuses an app any level from 750 up. Everything else then has to go on as if there were no such space.
        let refused = HUD(isLocked: { true }, makeSpace: { LockScreenSpace(holding: $0, level: 750) })
        refused.beginMeter(target: .volume, edge: .right, level: 0.5, muted: false)
        refused.model.visible = false
        check("where macOS will not have the space, the overlay is on the desktop as before",
              refused.lockScreenSpace == nil && comesIn(refused.window), "")
        refused.window?.orderOut(nil)

        // The limit runs out while the main thread is busy, as if Knurl hung.
        if let forgotten = LockScreenSpace(holding: clearWindow(), limit: 0.5) {
            let shown = comes { forgotten.show() && place(forgotten.window) != nil }
            Thread.sleep(forTimeInterval: 0.6)
            check("one that nothing takes away goes by itself, even with Knurl's main thread stuck", shown && place(forgotten.window) == nil, "")
            forgotten.takeDown()
        }
        lockScreen.takeDown()
    }
}
#endif
