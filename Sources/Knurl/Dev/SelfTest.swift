#if DEBUG
import AppKit
import KnurlCore
import SwiftUI

/// `Knurl --selftest [--quiet | --overlay | --tour]`: drives scripted gestures through the recognizer, the router and the real
/// system controls, and checks that volume, brightness and the keyboard backlight actually move. It also shows the
/// overlay, over a window of its own that it puts into full screen for a few seconds. Everything it changes is put back.
/// It cannot cover the one thing only a finger can: real touch frames arriving from the trackpad.
enum SelfTest {
    /// Shows the real overlay on the space that is in front and says what macOS reports about its window:
    /// whether any of it can be seen, whether it is on this space, and whether it is drawn in front of the
    /// window that fills the space. A toast shows in a corner for about a second; nothing takes the keyboard.
    static func overlayReport() -> (seen: Bool, detail: String) {
        NSApplication.shared.setActivationPolicy(.accessory)
        HUD.shared.toast(corner: .topRight, symbol: "hand.tap.fill", label: "Overlay check")
        handleEvents(0.8)
        guard let panel = HUD.shared.window else { return (false, "there is no overlay window") }
        let onScreen = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]) ?? []
        func layer(_ window: [String: Any]) -> Int { window[kCGWindowLayer as String] as? Int ?? 0 }
        let place = onScreen.firstIndex { ($0[kCGWindowNumber as String] as? Int) == panel.windowNumber }
        let front = onScreen.firstIndex { layer($0) == 0 && (($0[kCGWindowAlpha as String] as? Double) ?? 0) > 0 }
        // Finder's desktop window is on screen in an ordinary space and not in a full-screen one.
        let desktop = onScreen.contains { ($0[kCGWindowOwnerName as String] as? String) == "Finder" && layer($0) < 0 }
        let owner = front.flatMap { onScreen[$0][kCGWindowOwnerName as String] as? String } ?? "nothing"
        let inFront = place.map { mine in front.map { mine < $0 } ?? true } ?? false
        let seen = panel.occlusionState.contains(.visible) && panel.isOnActiveSpace && inFront
        return (seen, "\(owner) in front, in \(desktop ? "an ordinary" : "a full-screen") space; can be seen: \(panel.occlusionState.contains(.visible)), "
            + "on this space: \(panel.isOnActiveSpace), drawn in front: \(inFront); insets \(HUD.shared.model.insets); "
            + "screen \(panel.screen?.frame ?? .zero), usable \(panel.screen?.visibleFrame ?? .zero)")
    }

    /// A window only learns that it can be seen while the app is handling events, as a running app always is.
    static func handleEvents(_ seconds: Double) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if let event = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
        }
    }

    /// What made the overlay go missing over full-screen apps, done for real. When a full-screen space closes
    /// while the overlay's panel is ordered out, macOS leaves the panel on the one space it lands on. It is still
    /// put on spaces made later, and never again on the ones that were there before: the apps somebody keeps
    /// in full screen. So one window of this test's own goes into full screen and stays, a second goes in and
    /// comes out again, and the overlay is then shown over the first. About ten seconds, and the app that was
    /// in front is put back in front afterwards.
    private static func closedSpaceCheck(_ check: (String, Bool, String) -> Void) {
        let name = "the overlay still shows over a full-screen window after another full-screen space has closed"
        let before = NSWorkspace.shared.frontmostApplication
        func window(_ x: CGFloat) -> NSWindow {
            let window = NSWindow(contentRect: NSRect(x: x, y: 200, width: 560, height: 360),
                                  styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            window.title = "Knurl overlay test"
            window.isReleasedWhenClosed = false
            window.collectionBehavior = [.fullScreenPrimary]
            window.contentView = NSHostingView(rootView:
                Text("Knurl is checking that its overlay shows over a full-screen window.\nThis closes by itself in a few seconds.")
                    .font(.title2).multilineTextAlignment(.center).frame(maxWidth: .infinity, maxHeight: .infinity))
            window.orderFrontRegardless()
            return window
        }
        /// macOS takes about a second over it, and says nothing when it will not.
        func fullScreen(_ window: NSWindow, _ wanted: Bool) -> Bool {
            window.toggleFullScreen(nil)
            let end = Date().addingTimeInterval(6)
            while window.styleMask.contains(.fullScreen) != wanted, Date() < end { handleEvents(0.2) }
            handleEvents(1.0)
            return window.styleMask.contains(.fullScreen) == wanted
        }
        let (stays, comesAndGoes) = (window(160), window(760))
        defer {
            [comesAndGoes, stays].forEach { $0.close() }
            handleEvents(1.5)
            before?.activate()
            handleEvents(0.5)
        }
        guard fullScreen(stays, true), fullScreen(comesAndGoes, true), fullScreen(comesAndGoes, false) else {
            return print("SKIP  \(name)  (the test's windows would not go into full screen and back)")
        }
        NSApp.activate(ignoringOtherApps: true)
        stays.makeKeyAndOrderFront(nil)
        let end = Date().addingTimeInterval(4)
        while !stays.isOnActiveSpace, Date() < end { handleEvents(0.2) }
        handleEvents(0.8)
        guard stays.isOnActiveSpace else { return print("SKIP  \(name)  (could not get back to the first full-screen window)") }

        let old = HUD.shared.window
        HUD.shared.toast(corner: .topRight, symbol: "hand.tap.fill", label: "Overlay check")
        // Looked at before any event is handled: the overlay must not come late.
        let shown = HUD.shared.window
        let atOnce = shown?.isOnActiveSpace == true
        handleEvents(0.6)
        let seen = shown?.occlusionState.contains(.visible) == true
        check(name, atOnce && seen, (shown === old ? "the same window" : "a new window")
            + ", on the space in front at once: \(atOnce), can be seen: \(seen)")
        handleEvents(1.4)
    }

    /// `Knurl --selftest --overlay` runs only these. A toast shows in a corner three times, for about a second
    /// each, and a window of the test's own goes into full screen for a few seconds.
    static func overlayChecks(_ check: (String, Bool, String) -> Void) {
        let report = overlayReport()
        check("the overlay can be seen on the space in front", report.seen, report.detail)
        handleEvents(1.6) // until that toast has gone

        // macOS not showing the window is played by pushing it off the screen behind the overlay's back.
        HUD.shared.toast(corner: .topRight, symbol: "hand.tap.fill", label: "Overlay check")
        let first = HUD.shared.window
        first?.setFrameOrigin(NSPoint(x: -30_000, y: -30_000))
        handleEvents(1.0)
        let now = HUD.shared.window
        let remade = first != nil && now != nil && now !== first
        check("an overlay that macOS is not showing is made again, where it can be seen",
              remade && now?.occlusionState.contains(.visible) == true && now?.frame == now?.screen?.frame,
              remade ? "a new window at \(now?.frame.origin ?? .zero)" : "the same window, still at \(now?.frame.origin ?? .zero)")
        handleEvents(1.0)
        closedSpaceCheck(check)
    }

    /// `Knurl --selftest --tour` runs only these. The welcome tour opens on its page for taps and takes the keyboard
    /// for a few seconds; the app that was in front gets it back. Nothing is listened for: three double taps are
    /// handed to the page as if they had been heard, and the settings they change are put back.
    static func tourChecks(_ check: (String, Bool, String) -> Void) {
        let name = "taps tried on the tour's page run nothing while its window is in front"
        NSApplication.shared.setActivationPolicy(.accessory)
        let before = NSWorkspace.shared.frontmostApplication
        let kept = SettingsStore.shared.settings
        SettingsStore.shared.settings.palmSensitivity = 1
        Windows.showOnboarding(startAt: .taps)
        guard let tour = NSApp.windows.first(where: { $0.title == "Welcome to Knurl" }) else {
            SettingsStore.shared.settings = kept
            return check(name, false, "the tour did not open")
        }
        defer {
            tour.close() // which marks the tour as taken, so the settings go back afterwards
            SettingsStore.shared.settings = kept
            before?.activate()
            handleEvents(0.5)
        }
        func isInFront(_ wanted: Bool) -> Bool {
            let end = Date().addingTimeInterval(4)
            while tour.isKeyWindow != wanted, Date() < end { handleEvents(0.1) }
            handleEvents(0.4) // the page hears of it a moment after the window does
            return tour.isKeyWindow == wanted
        }
        guard isInFront(true) else { return print("SKIP  \(name)  (macOS would not put the tour's window in front)") }
        check(name, PalmTaps.shared.isRehearsing, "")

        // 1.2 times the bar: taps as soft as they come, which the fit answers with the most sensitive setting.
        let bar = KnockConfig().threshold
        for _ in 1...3 { PalmTapFeed.shared.settle([1.2, 1.2], .tap(.double), bar: bar) }
        handleEvents(0.3)
        let (fitted, wanted) = (SettingsStore.shared.settings.palmSensitivity, TapFit.from(Array(repeating: 1.2 * bar, count: 6))?.sensitivity)
        check("and three double taps tried there set the sensitivity", fitted == wanted && fitted != 1,
              "sensitivity \(fitted), the fit asks for \(wanted.map { "\($0)" } ?? "nothing")")

        before?.activate()
        guard !tour.isKeyWindow || isInFront(false) else {
            return print("SKIP  and taps run again once another window is in front  (the tour's window stayed in front)")
        }
        handleEvents(0.4)
        check("and taps run again once another window is in front", !PalmTaps.shared.isRehearsing, "")
    }

    /// The icons of the trackpad drawing against the band they sit beside, in the styles that have one. An icon is as
    /// large as its symbol is drawn, and some symbols are half as wide again as others.
    static func iconChecks(_ check: (String, Bool, String) -> Void) {
        let geometry = PadGeometry.fallback
        // The drawing as wide as Settings shows it.
        let scale = 292 / geometry.widthMM
        let size = CGSize(width: geometry.widthMM * scale, height: geometry.heightMM * scale)
        // A quarter of an icon's height, less a hair for the arithmetic.
        let room = (0.9 - 0.02) * scale
        func keepsClear(_ symbol: String, _ piece: PadShapes.Piece) -> Bool {
            let box = piece.glyphFrame(SymbolInk.size(of: symbol, at: piece.glyphSize))
            let around = CGPath(roundedRect: box.insetBy(dx: -room, dy: -room), cornerWidth: room, cornerHeight: room,
                                transform: nil)
            return piece.outline.cgPath.intersection(around).isEmpty
        }
        var tooNear: Set<String> = []
        for style in [PadStyle.bezel, .bezelKnurl, .glowKnurl] {
            for (edge, corner) in [(4.0, 8.0), (8, 13), (20, 25)] {
                var settings = KnurlSettings()
                settings.edgeWidthMM = edge
                settings.cornerSizeMM = corner
                let shapes = PadShapes.shapes(style: style, size: size, scale: scale, settings: settings)
                for piece in shapes.corners.values {
                    for kind in CornerAction.Kind.allCases where kind != .none && !keepsClear(kind.symbol, piece) {
                        tooNear.insert("\(kind.symbol) in a corner of \(style.rawValue)")
                    }
                }
                for piece in shapes.strips.values {
                    for target in EdgeTarget.allCases where target != .off && !keepsClear(target.symbol, piece) {
                        tooNear.insert("\(target.symbol) on an edge of \(style.rawValue)")
                    }
                }
            }
        }
        check("no icon of the trackpad drawing comes nearer its band than a quarter of its own height", tooNear.isEmpty,
              tooNear.sorted().joined(separator: ", "))

        // A symbol that came after the oldest macOS Knurl runs on is drawn as nothing there. macOS keeps a list of the
        // year each one came in, and of the macOS each year stands for: several a year, 14.2 among them.
        let list = NSDictionary(contentsOfFile: "/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/name_availability.plist")
        let years = list?["symbols"] as? [String: String] ?? [:]
        let releases = list?["year_to_release"] as? [String: [String: String]] ?? [:]
        let named = CornerAction.Kind.allCases.filter { $0 != .none }.map(\.symbol) + EdgeTarget.allCases.map(\.symbol)
        let tooNew = named.filter { symbol in
            guard let came = years[symbol].flatMap({ releases[$0]?["macOS"] }) else { return true }
            return came.compare("14.0", options: .numeric) == .orderedDescending
        }
        check("every symbol of an edge or a corner is one that macOS 14.0 has", !years.isEmpty && tooNew.isEmpty,
              years.isEmpty ? "the list of symbols was not found" : tooNew.joined(separator: ", "))
    }

    /// The light on a corner of the trackpad drawing, from the router to the feed that the drawing watches. How the
    /// drawing looks with it is for the pictures to show, all but one thing, which is measured in a picture here: that
    /// no light falls past the trackpad's outline. No corner has an action for the router, so one that fires does
    /// nothing but light up.
    private static func cornerLightChecks(_ check: (String, Bool, String) -> Void) {
        let router = GestureRouter.shared
        var settings = KnurlSettings()
        settings.haptics = false
        PadCorner.allCases.forEach { settings[$0] = .none }
        router.apply(settings)
        func lit(after seconds: Double) -> [PadCorner: CornerLight] {
            router.flush()
            RunLoop.main.run(until: Date().addingTimeInterval(seconds))
            return TouchFeed.shared.corners
        }
        func said(_ lit: [PadCorner: CornerLight]) -> String {
            lit.map { "\($0.key.rawValue): \($0.value.isArmed ? "armed" : "fired or let go"), \($0.value.look())" }.joined(separator: "; ")
        }
        // Worked out from the time it is asked at, a look is a hair off its round numbers.
        func isNear(_ look: CornerLight.Look?, _ wanted: CornerLight.Look) -> Bool {
            look.map { [$0.strength - wanted.strength, $0.size - wanted.size, $0.flare - wanted.flare, $0.icon - wanted.icon].allSatisfy { abs($0) < 0.001 } } ?? false
        }

        TouchFeed.shared.watch() // as if a window showed the drawing
        let now = ProcessInfo.processInfo.systemUptime
        router.arm(ArmedCorner(corner: .topLeft, until: now + 5))
        let waiting = lit(after: 0.2)
        check("a corner that waits for its next tap is lit faintly, and no other corner is",
              waiting.count == 1 && waiting[.topLeft]?.isArmed == true && isNear(waiting[.topLeft]?.look(), .init(strength: 0.6)), said(waiting))

        // What a double tap in the other corner tells it, with a wait so short that the faint light is over before the bloom.
        router.arm(ArmedCorner(corner: .topRight, until: now))
        router.handle([.cornerTriggered(.topRight)])
        router.arm(nil)
        let fired = lit(after: 0.6)
        check("one that fires blooms for longer than it waited, and one that waits no longer goes dark",
              // Known by how long it lasts, since on a busy Mac there is no telling how far it has faded by now.
              fired.count == 1 && (fired[.topRight]?.duration ?? 0) > 1, said(fired))

        // The bloom is not over yet.
        TouchFeed.shared.unwatch()
        router.arm(ArmedCorner(corner: .topLeft, until: now + 5))
        let unseen = lit(after: 0.1)
        check("no corner is lit while no window shows the trackpad drawing", unseen.isEmpty, said(unseen))

        let moments = Array(stride(from: 0, through: 1.75, by: 0.05))
        let usual = moments.map(CornerLight.fired(calm: false).look(after:)), calm = moments.map(CornerLight.fired(calm: true).look(after:))
        check("a bloom swells and ends dark, and with Reduce Motion it only fades",
              usual.contains { $0.size > 1.05 } && calm.allSatisfy { abs($0.size - 1) < 0.001 } && isNear(usual.last, .init()) && isNear(calm.last, .init()),
              "ends at \(usual.last ?? .init()) and \(calm.last ?? .init())")

        // What the drawing makes of it: every corner at the widest moment of its bloom, beside the same drawing with
        // no light. Whatever differs between the two has to lie inside the trackpad's outline.
        let pad = CGSize(width: 260, height: 260 * PadGeometry.fallback.heightMM / PadGeometry.fallback.widthMM), margin = 40.0
        var drawn = KnurlSettings()
        PadCorner.allCases.forEach { drawn[$0] = .mute }
        func drawing(_ corners: [PadCorner: CornerLight]) -> NSBitmapImageRep? {
            Snapshot.bitmap(of: TrackpadView(settings: drawn, corners: corners, style: .glow)
                                .frame(width: pad.width, height: pad.height).padding(margin),
                            size: CGSize(width: pad.width + 2 * margin, height: pad.height + 2 * margin), dark: true)
        }
        let bloom = CornerLight.fired(calm: false).held(after: 0.18)
        // A point's width of slack, for the hairline on the outline.
        let lit = pixelsLit(in: drawing(Dictionary(uniqueKeysWithValues: PadCorner.allCases.map { ($0, bloom) })), beside: drawing([:]),
                            within: CGRect(origin: CGPoint(x: margin, y: margin), size: pad).insetBy(dx: -1, dy: -1))
        check("the light of a corner that fires stays inside the trackpad's outline", lit.inside > 100 && lit.outside == 0,
              "\(lit.inside) pixels lit inside the outline, \(lit.outside) past it")
    }

    /// How many pixels differ between two pictures of one size, inside a rectangle given in points and outside it.
    /// Nothing inside and one outside if the pictures cannot be compared.
    private static func pixelsLit(in one: NSBitmapImageRep?, beside other: NSBitmapImageRep?, within inner: CGRect) -> (inside: Int, outside: Int) {
        guard let one, let other, one.pixelsWide == other.pixelsWide, one.pixelsHigh == other.pixelsHigh,
              one.bytesPerRow == other.bytesPerRow, one.bitsPerPixel == other.bitsPerPixel,
              let a = one.bitmapData, let b = other.bitmapData else { return (0, 1) }
        let scale = CGFloat(one.pixelsWide) / one.size.width, bytes = one.bitsPerPixel / 8
        var (inside, outside) = (0, 0)
        for y in 0..<one.pixelsHigh {
            for x in 0..<one.pixelsWide {
                let at = y * one.bytesPerRow + x * bytes
                // Two levels of slack: the same thing drawn twice can differ by one.
                guard (0..<bytes).contains(where: { abs(Int(a[at + $0]) - Int(b[at + $0])) > 2 }) else { continue }
                if inner.contains(CGPoint(x: (CGFloat(x) + 0.5) / scale, y: (CGFloat(y) + 0.5) / scale)) { inside += 1 } else { outside += 1 }
            }
        }
        return (inside, outside)
    }

    /// The update check, with made-up answers standing in for GitHub. Nothing here uses the network, and nothing
    /// is saved: each `Updater` keeps what it hears in memory and goes by a clock that is moved by hand.
    private static func updateChecks(_ check: (String, Bool, String) -> Void) {
        var asked = 0
        var clock = Date(timeIntervalSinceReferenceDate: 800_000_000)
        func updater(hearing tag: String?, running: String = "0.1.0") -> Updater {
            Updater(defaults: nil, running: running, now: { clock }) { done in
                asked += 1
                Updater.canned(tag)(done)
            }
        }
        /// The row as the menu would show it, on a menu item of its own.
        func shown(_ updater: Updater, highlighted: Bool = false) -> (row: UpdateRow, item: NSMenuItem) {
            let row = UpdateRow(updater.standing, isAsking: updater.isAsking, running: updater.running)
            let item = NSMenuItem()
            row.show(on: item, highlighted: highlighted)
            return (row, item)
        }
        func reads(_ item: NSMenuItem) -> String { "\"\(item.title)\" \(item.badge?.stringValue ?? "no badge")" }

        let newer = updater(hearing: "v0.2.0")
        var heard: Bool?
        newer.check { heard = $0 }
        var menu = shown(newer)
        check("a newer release shows in the menu as Update Available with its number, and marks the icon",
              heard == true && newer.standing == ReleaseVersion("0.2.0").map(UpdateCheck.Standing.available)
                  && menu.item.title == "Update Available" && menu.item.badge?.stringValue == "0.2.0"
                  && menu.item.state == .on && menu.item.isEnabled && menu.row.marksIcon, reads(menu.item))
        check("its arrow is a picture in colour, and under the highlight a symbol in the text's colour",
              menu.item.onStateImage?.isTemplate == false && shown(newer, highlighted: true).item.onStateImage?.isTemplate == true, "")

        let current = updater(hearing: "v0.1.0")
        current.check()
        menu = shown(current)
        check("the release that is running shows as Up to Date with its own number, and leaves the icon alone",
              current.standing == .upToDate && menu.item.title == "Up to Date" && menu.item.badge?.stringValue == "0.1.0"
                  && menu.item.state == .on && menu.item.onStateImage?.isTemplate == true && !menu.row.marksIcon, reads(menu.item))
        clock += 2 * UpdateCheck.interval + 1
        current.checkIfDue()
        check("which it stops saying once the answer is two days old, and it has not been told to ask again",
              current.standing == .unknown && shown(current).item.title == "Check for Updates", "\(current.standing)")

        let silent = updater(hearing: nil)
        heard = nil
        silent.check { heard = $0 }
        menu = shown(silent)
        check("no answer claims nothing: the row offers to check, and Settings can say GitHub was not reached",
              heard == false && silent.standing == .unknown && silent.cameBackEmpty && menu.item.title == "Check for Updates"
                  && menu.item.state == .off && menu.item.isEnabled && !menu.row.marksIcon, reads(menu.item))
        let odd = updater(hearing: "<script>alert(1)</script>")
        odd.check()
        let early = updater(hearing: "v0.2.0-beta.1")
        early.check()
        check("an answer that is not a version, or names a pre-release, offers nothing",
              odd.standing == .unknown && odd.cameBackEmpty && early.standing == .upToDate, "\(odd.standing), \(early.standing)")

        asked = 0
        let bare = updater(hearing: "v0.2.0", running: "dev")
        bare.check()
        check("a build that cannot read its own version does not ask", asked == 0 && bare.standing == .unknown, "asked \(asked)")

        var isOn = false
        let daily = updater(hearing: "v0.1.0")
        daily.watch { isOn }
        daily.checkIfDue()
        check("with the switch off Knurl asks nothing by itself", asked == 0, "asked \(asked)")
        isOn = true
        daily.checkIfDue()
        daily.checkIfDue()
        clock += UpdateCheck.interval - 1
        daily.checkIfDue()
        let first = asked
        clock += 1
        daily.checkIfDue()
        check("with it on it asks once, and again only when a day has gone by", first == 1 && asked == 2, "\(first), then \(asked)")
        let waiting = Updater(defaults: nil, running: "0.1.0", now: { clock }) { _ in asked += 1 }
        waiting.check()
        check("while it waits for an answer the row is switched off and reads Checking",
              waiting.isAsking && !shown(waiting).item.isEnabled && shown(waiting).item.title == "Checking for Updates…", "")

        // Settings that live in memory stand in for the saved ones, so that nothing is written anywhere; each new
        // `Updater` is Knurl opened again.
        let own = RememberedSettings()
        asked = 0
        var opened: [UpdateCheck.Standing] = []
        for _ in 1...10 {
            let again = Updater(defaults: own, running: "0.1.0", now: { clock }) { errand in
                asked += 1
                Updater.canned("v0.1.0")(errand)
            }
            again.watch { true }
            opened.append(again.standing)
            clock += UpdateCheck.interval / 10 - 1
        }
        check("opened ten times in a day Knurl asks once, and knows the answer each time",
              asked == 1 && opened.allSatisfy { $0 == .upToDate },
              "asked \(asked), knew it \(opened.filter { $0 == .upToDate }.count) of 10")

        var choice = KnurlSettings()
        (choice.checksForUpdates, choice.edgeWidthMM) = (false, 12)
        let store = SettingsStore.preview(choice)
        store.resetToDefaults()
        check("resetting the settings leaves the daily check switched off, if it was",
              !store.settings.checksForUpdates && store.settings.edgeWidthMM == KnurlSettings().edgeWidthMM, "")

        let question = Updater.question
        check("the question goes to GitHub's latest release of Knurl and carries three fixed lines, none about this Mac",
              question.url?.absoluteString == "https://api.github.com/repos/shameer5/knurl/releases/latest"
                  && question.httpMethod == "GET" && question.httpBody == nil
                  && question.allHTTPHeaderFields == ["User-Agent": "Knurl", "Accept": "application/vnd.github+json", "Accept-Language": "en"],
              "\(question.allHTTPHeaderFields ?? [:])")
        check("a newer version is fetched from one fixed page, whatever GitHub answered",
              Updater.downloadPage.absoluteString == "https://github.com/shameer5/knurl/releases/latest", "")
        func sentOn(to address: String) -> String? {
            Updater.sentOn(question, to: URLRequest(url: URL(string: address)!))?.url?.absoluteString
        }
        let moved = "https://api.github.com/repositories/1/releases/latest"
        check("a reply that sends the question on is followed on GitHub's own host and to nobody else",
              sentOn(to: moved) == moved && sentOn(to: "https://example.com/releases/latest") == nil
                  && sentOn(to: "http://api.github.com/repositories/1/releases/latest") == nil
                  && Updater.sentOn(nil, to: URLRequest(url: URL(string: moved)!)) == nil, "")

        /// How solid the menu bar icon is at one point of its picture, measured from the bottom left.
        func ink(_ icon: NSImage, at point: NSPoint) -> CGFloat {
            guard let pixels = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(icon.size.width) * 4, pixelsHigh: Int(icon.size.height) * 4,
                                                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return -1 }
            pixels.size = icon.size
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: pixels)
            icon.draw(in: NSRect(origin: .zero, size: icon.size))
            NSGraphicsContext.restoreGraphicsState()
            return pixels.colorAt(x: Int(point.x * 4), y: pixels.pixelsHigh - 1 - Int(point.y * 4))?.alphaComponent ?? -1
        }
        let dotted = StatusMenu.icon(dot: true), plain = StatusMenu.icon(dot: false)
        let dot = NSPoint(x: StatusMenu.dotFrame.midX, y: StatusMenu.dotFrame.midY), margin = StatusMenu.dotMargin
        // A point of the outline's top edge that lies within the ring round the dot: the ring cuts the outline there.
        let cut = NSPoint(x: 13.2, y: 14.5)
        let ring = ink(dotted, at: NSPoint(x: cut.x + margin.width, y: cut.y + margin.height))
        check("the menu bar icon carries a solid dot for a newer version, and none without",
              ink(dotted, at: dot) > 0.95 && ink(plain, at: NSPoint(x: dot.x - margin.width, y: dot.y - margin.height)) < 0.05
                  && dotted.isTemplate && plain.isTemplate, String(format: "dot %.2f", ink(dotted, at: dot)))
        check("a clear ring keeps the dot apart from the outline it sits on", ring < 0.05 && ink(plain, at: cut) > 0.9,
              String(format: "outline %.2f, with the dot %.2f", ink(plain, at: cut), ring))
        // The outline is in the middle of both pictures, so the icon does not move when the dot comes.
        let edge = NSPoint(x: 9, y: 3.5)
        check("and the trackpad outline sits where it sat", ink(plain, at: edge) > 0.9
                  && ink(dotted, at: NSPoint(x: edge.x + margin.width, y: edge.y + margin.height)) > 0.9, "")
        unansweredChecks(check)
    }

    /// The update check on a Mac with no network. The question goes all the way but for the last step: it is handed
    /// to a network that never answers, so nothing leaves the Mac. Its time runs twenty times as fast as for a real one.
    private static func unansweredChecks(_ check: (String, Bool, String) -> Void) {
        let hurry = 20.0
        var patience: [Bool: TimeInterval] = [:]
        func updater() -> Updater {
            Updater(defaults: nil, running: "0.1.0", ask: { errand in
                patience[errand.byHand] = errand.patience
                errand.patience /= hurry
                Updater.send(URLRequest(url: URL(string: "https://knurl.invalid/")!), for: errand, over: NeverAnswers.network)
            })
        }
        /// Waits for two seconds at most, which stand for forty.
        func wait(until done: () -> Bool) -> Bool {
            let end = Date().addingTimeInterval(2)
            while !done(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
            return done()
        }

        var isOn = true
        let daily = updater(), byHand = updater()
        daily.watch { isOn }
        var heard: Bool?
        byHand.check { heard = $0 }
        let gaveUp = wait { !byHand.isAsking }
        check("with no network a check asked for by hand gives up within a few seconds and says so",
              gaveUp && heard == false && byHand.cameBackEmpty && (patience[true] ?? .infinity) <= 10,
              "\(patience[true] ?? 0) s in all" + (gaveUp ? "" : ", still asking after 40"))
        check("and the daily one goes on waiting for the network to come back", daily.isAsking,
              "\(patience[false] ?? 0) s in all")

        _ = wait { NeverAnswers.letGo == 1 }
        isOn = false
        daily.checkIfDue()
        let calledOff = !daily.isAsking && wait { NeverAnswers.letGo == 2 }
        RunLoop.main.run(until: Date().addingTimeInterval(0.1)) // for an answer that must not be heard any more
        check("switching the daily check off calls off its question that is still waiting, and claims no failure",
              calledOff && !daily.cameBackEmpty, "")
        let mine = updater()
        mine.check()
        mine.checkIfDue()
        check("but not one that was asked for by hand", mine.isAsking, "")
    }

    /// What the sheet that takes the login password tells VoiceOver. It is written down here and not said. The sheet
    /// is in a window that is never shown, and made-up answers stand in for the Mac's and the keychain's.
    private static func unlockSheetChecks(_ check: (String, Bool, String) -> Void) {
        /// The sheet with a made-up word in its field.
        func sheet(_ verdict: LoginPassword.Verdict = .wrong, keeps: Bool = true, shown: Bool = false,
                   asked: @escaping () -> Void = {}, announce: @escaping (AttributedString) -> Void = { _ in }) -> NSWindow {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 340), styleMask: [.borderless],
                                  backing: .buffered, defer: false)
            window.contentView = NSHostingView(rootView: SettingsRootView.UnlockSheet(
                done: { _ in }, save: { _ in keeps }, check: { _ in asked(); return verdict }, announce: announce,
                typed: "a made-up word", shown: shown))
            window.contentView?.layoutSubtreeIfNeeded()
            return window
        }
        func field(in view: NSView?) -> NSTextField? {
            (view as? NSTextField).flatMap { $0.isEditable ? $0 : nil } ?? view?.subviews.lazy.compactMap { field(in: $0) }.first
        }
        /// Presses Return in the field, and gives each announcement that followed, with a mark before one that
        /// nothing VoiceOver says next may cut short. nil if a press did not get the password to the Mac.
        func said(to verdict: LoginPassword.Verdict, keeps: Bool = true, presses: Int = 1) -> [String]? {
            var said: [String] = [], asked = 0
            let window = sheet(verdict, keeps: keeps, asked: { asked += 1 }) {
                said.append(($0.accessibilitySpeechAnnouncementPriority == .high ? "! " : "") + String($0.characters))
            }
            for _ in 0..<presses {
                window.makeFirstResponder(field(in: window.contentView))
                (window.firstResponder as? NSTextView)?.insertNewline(nil)
                RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            }
            return asked == presses ? said : nil
        }
        func told(_ said: [String]?) -> String { said.map { "\($0)" } ?? "Return did not reach the sheet" }
        _ = NSApplication.shared
        let wrong = said(to: .wrong, presses: 2)
        let once = ["Checking", "! Wrong password. Type the one you unlock this Mac with."]
        check("a password this Mac refuses is told to VoiceOver as it is shown, and again when it is refused again",
              wrong == once + once, told(wrong))
        let unkept = said(to: .right, keeps: false)
        check("so is a keychain that will not keep one", unkept == ["Checking", "! The keychain would not keep it."], told(unkept))
        let kept = said(to: .right)
        check("one that is kept is not told to have been refused", kept == ["Checking"], told(kept))

        // SwiftUI names nothing until an app like VoiceOver has said that it is there. This says so in its place.
        NSApp.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true as NSNumber, with: "AXEnhancedUserInterface")
        /// What VoiceOver is given as the name of the field.
        func name(in element: Any) -> String? {
            let element = element as AnyObject
            if element.accessibilityRole?() == .textField { return element.accessibilityLabel?() ?? "" }
            return (element.accessibilityChildren?() ?? []).lazy.compactMap { name(in: $0) }.first
        }
        let names = [false, true].map { shown in sheet(shown: shown).contentView.flatMap { name(in: $0) } ?? "not found" }
        check("the field for the password keeps its name for VoiceOver with something in it, as dots and as letters",
              names == ["Login password", "Login password"], "\(names)")
    }

    static func run() -> Int32 {
        var failures = 0
        func check(_ name: String, _ passed: Bool, _ detail: String = "") {
            print((passed ? "PASS  " : "FAIL  ") + name + (detail.isEmpty ? "" : "  (\(detail))"))
            if !passed { failures += 1 }
        }
        func pump(_ seconds: Double) {
            RunLoop.main.run(until: Date().addingTimeInterval(seconds))
        }
        func percent(_ level: Double) -> String { "\(Int((level * 100).rounded())) %" }

        /// The checks that move no level, open no app and leave the motion sensor alone. `--selftest --quiet` runs
        /// only these, for when somebody is using the Mac.
        func checksThatTouchNothing() {
            iconChecks(check)
            cornerLightChecks(check)
            updateChecks(check)
            playerChecks(check)
            seekKeyChecks(check)
            seekKeySlideChecks(check)
            seekBarChecks(check)
            seekBarSlideChecks(check)
            markChecks(check)
            // One Knurl at a time: which running apps a newly opened copy asks to quit.
            let running: [(id: String?, pid: pid_t)] = [("com.shameer.knurl", 10), ("com.shameer.knurl.dev", 11), ("com.apple.finder", 12),
                                                        (nil, 13), ("com.shameer.knurl.dev", 14)]
            check("a newly opened Knurl asks every other copy to quit, and nothing else",
                  AppDelegate.others(among: running, besides: 14) == [10, 11]
                      && AppDelegate.others(among: running, besides: 14, sparing: 10) == [11]
                      && AppDelegate.others(among: [("com.apple.finder", 12)], besides: 14).isEmpty)

            // A report is pasted into a public issue, and a path from the root starts with the account's name.
            let recording = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Knurl/touches.json")
            check("the diagnostic report names its recording from the home folder, not by the account's name",
                  Diagnostics.place(of: recording) == "~/Library/Logs/Knurl/touches.json"
                      && Diagnostics.place(of: URL(fileURLWithPath: "/tmp/touches.json")) == "/tmp/touches.json")

            lockScreenOverlayChecks(check)

            // Unlocking with a tap. Nothing here locks the screen or types: only what can be checked without doing either.
            check("the lock screen is not up, and the Mac knows it", !Session.isLocked)
            check("this user has the screen, and the Mac knows that too", Session.isOnScreen)
            // It runs whether the Mac is locked or not. Found by where macOS keeps it, not by its name alone.
            check("the lock screen's own process is found, and an app in front that is not it is not taken for it",
                  Session.lockScreenProcess != nil && !Session.lockScreenIsInFront, "pid \(Session.lockScreenProcess ?? 0)")
            // What a failed try leaves behind. Settings that live in memory stand in for the saved ones, so that
            // nothing is written anywhere; each new Unlocker is Knurl opened again.
            let own = RememberedSettings()
            Unlocker(defaults: own).leftLocked(typed: true)
            check("a try that left the Mac locked still holds after Knurl is opened again", Unlocker(defaults: own).isSpent)
            Unlocker(defaults: own).seenUnlocked()
            check("and no longer once the Mac has been seen unlocked", !Unlocker(defaults: own).isSpent)
            Unlocker(defaults: own).leftLocked(typed: false)
            check("a try that typed nothing spends nothing", !Unlocker(defaults: own).isSpent)
            // A try is not carried over a sleep of the Mac. What tells of one is two clocks, of which one stands
            // still in a sleep: over a moment spent awake they must not drift apart.
            let asleep = Session.timeAsleep
            Thread.sleep(forTimeInterval: 0.05)
            check("no sleep of the Mac is counted over a moment spent awake", asleep > -0.01 && abs(Session.timeAsleep - asleep) < 0.01,
                  String(format: "%.3f s", Session.timeAsleep - asleep))
            check("only media actions may run at the lock screen",
                  CornerAction.Kind.allCases.filter(\.worksWhileLocked) == [.mute, .playPause, .nextTrack, .previousTrack])
            // The keychain round trip, with a made-up word under a name of its own. The real item is not touched.
            let service = "com.shameer.knurl.selftest", word = "selftest-\(UInt32.random(in: 0...UInt32.max))"
            LoginPassword.forget(in: service)
            let saved = LoginPassword.save(word, in: service)
            check("a password goes into the keychain and comes back without a question", saved && LoginPassword.isSaved(in: service)
                      && LoginPassword.read(from: service) == word, saved ? "" : "the keychain would not take it")
            LoginPassword.forget(in: service)
            check("and is gone once it is forgotten", !LoginPassword.isSaved(in: service) && LoginPassword.read(from: service) == nil)

            // What a rebuilt Knurl finds: a password that another program saved. Apple's `security` tool stands in
            // for the earlier build, with the made-up word. The keychain must refuse to hand it over without
            // putting up a question, and it must still be possible to remove it and to replace it.
            func savedByAnotherProgram() -> Bool {
                let tool = Process()
                tool.executableURL = URL(fileURLWithPath: "/usr/bin/security")
                tool.arguments = ["add-generic-password", "-s", service, "-a", NSUserName(), "-w", word]
                tool.standardOutput = FileHandle.nullDevice
                tool.standardError = FileHandle.nullDevice
                guard (try? tool.run()) != nil else { return false }
                tool.waitUntilExit()
                return tool.terminationStatus == 0
            }
            if savedByAnotherProgram() {
                check("a password that another build saved is refused, without a question",
                      LoginPassword.isSaved(in: service) && LoginPassword.read(from: service) == nil)
                LoginPassword.forget(in: service)
                check("and it can still be removed", !LoginPassword.isSaved(in: service))
                let replaced = savedByAnotherProgram() && LoginPassword.save(word + "-2", in: service)
                check("or replaced by one typed in now", replaced && LoginPassword.read(from: service) == word + "-2")
                LoginPassword.forget(in: service)
                check("which is gone again afterwards", !LoginPassword.isSaved(in: service))
            } else {
                print("SKIP  a password another build saved: the security tool would not make one")
            }

            // What Knurl does about such a password when it opens and when it hears three taps. The same made-up word
            // under the same name, with settings that are written nowhere.
            var on = KnurlSettings()
            (on.palmTaps, on.palmUnlock) = (true, true)
            let unlocking = SettingsStore.preview(on), marks = RememberedSettings()
            func look() { Unlocker(defaults: marks).removeUnreadable(in: service, of: unlocking) }
            /// Whether Settings says that a password was removed. A new Unlocker is Knurl opened again.
            func isTold() -> Bool { Unlocker(defaults: marks).removedPassword }
            look()
            check("with no password saved, unlocking is left as it is", unlocking.settings.palmUnlock && !isTold())
            LoginPassword.save(word, in: service)
            look()
            check("a password that this copy saved is left alone, and unlocking stays on",
                  LoginPassword.read(from: service) == word && unlocking.settings.palmUnlock && !isTold())
            LoginPassword.forget(in: service)
            if savedByAnotherProgram() {
                look()
                check("one that another build saved is removed, and unlocking is switched off",
                      !LoginPassword.isSaved(in: service) && !unlocking.settings.palmUnlock)
                // As every start with unlocking off does.
                Unlocker(defaults: marks).startOver()
                check("Settings says so, and still does after Knurl is opened again", isTold())
                Unlocker(defaults: marks).switchedOn()
                check("until unlocking is switched on again", !isTold())
                // With unlocking off the app removes whatever is left behind by itself, and there is nothing to say.
                let leftBehind = savedByAnotherProgram()
                look()
                check("with unlocking off this path leaves one alone and says nothing",
                      leftBehind && LoginPassword.isSaved(in: service) && !isTold())
                LoginPassword.forget(in: service)
            } else {
                print("SKIP  removing a password another build saved: the security tool would not make one")
            }

            // What Settings finds in the way of the password. No check locks a keychain, so what it finds then is left
            // to the unit tests, and here is only what it says of it.
            LoginPassword.save(word, in: service)
            let nothing = LoginPassword.obstacle(in: service)
            LoginPassword.forget(in: service)
            let gone = LoginPassword.obstacle(in: service)
            check("Settings finds nothing in the way of a password that this copy saved", nothing == nil, "\(nothing.map { "\($0)" } ?? "")")
            check("where none is saved it says that, and not that one cannot be read", gone == .missing, "\(gone.map { "\($0)" } ?? "nothing in the way")")
            if savedByAnotherProgram() {
                let theirs = LoginPassword.obstacle(in: service)
                LoginPassword.forget(in: service)
                check("of one that another build saved it says that this copy cannot read it", theirs == .unreadable, "\(theirs.map { "\($0)" } ?? "nothing in the way")")
            } else {
                print("SKIP  what Settings says of a password another build saved: the security tool would not make one")
            }
            check("only of a password in a locked keychain it does not say to enter it again",
                  [.missing, .unreadable, .locked].map { (obstacle: SavedPassword.Obstacle) in obstacle.words.contains("enter it again") } == [true, true, false])

            // The password is checked when it is typed into Settings. Nothing here asks this Mac about anybody's
            // real password: a user this Mac does not have stands in for a record that is missing, and made-up
            // answers stand in for the Mac's own.
            check("a password for a user this Mac does not have cannot be checked",
                  LoginPassword.check(word, for: "knurl-selftest-\(UInt32.random(in: 0...UInt32.max))") == .unchecked)
            let known = LoginPassword.canCheck()
            check("this Mac has this user's record to check a password against", known, known ? "" : "passwords are saved unchecked here")
            var kept: [String] = []
            let keeps: (String) -> Bool = { kept.append($0); return true }
            check("a password this Mac refuses is never saved",
                  LoginPassword.keep(word, judged: .wrong, savedBy: keeps) == .wrong && kept.isEmpty)
            check("one it accepts is saved", LoginPassword.keep(word, judged: .right, savedBy: keeps) == .kept && kept == [word])
            check("one it cannot check is saved as typed",
                  LoginPassword.keep(word, judged: .unchecked, savedBy: keeps) == .kept && kept == [word, word])
            check("and a keychain that will not keep one is said to have refused it",
                  LoginPassword.keep(word, judged: .right, savedBy: { _ in false }) == .refused)
            unlockSheetChecks(check)
        }
        if CommandLine.arguments.contains("--overlay") {
            overlayChecks(check)
            return failures == 0 ? 0 : 1
        }
        if CommandLine.arguments.contains("--tour") {
            tourChecks(check)
            return failures == 0 ? 0 : 1
        }
        if CommandLine.arguments.contains("--quiet") {
            checksThatTouchNothing()
            print(failures == 0 ? "\nAll quiet checks passed. The rest of the self-test was not run." : "\n\(failures) check(s) failed.")
            return failures == 0 ? 0 : 1
        }

        // Quiet and gentle: no HUD, no haptics, and a quarter of normal sensitivity so levels move about 12 %.
        var settings = KnurlSettings()
        settings.showHUD = false
        settings.haptics = false
        settings.sensitivity = 0.25
        GestureRouter.shared.apply(settings)

        let cases: [(EdgeTarget, String, Simulator.Script, Simulator.Script)] = [
            (.volume, "right", .rightEdgeUp, .rightEdgeDown),
            (.brightness, "left", .leftEdgeUp, .leftEdgeDown),
            (.keyboard, "top", .topEdgeRight, .topEdgeLeft),
        ]
        // With the display asleep or locked the keyboard backlight is off and ignores writes (seen: 0 % → 0 %).
        let displayAsleep = CGDisplayIsAsleep(CGMainDisplayID()) != 0
        for (target, edge, up, down) in cases {
            if target == .keyboard, displayAsleep {
                print("SKIP  \(edge)-edge slide moves \(target.title)  (the display is asleep or locked, so the backlight is off)")
                continue
            }
            guard let before = SystemLevels.get(target) else {
                check("\(target.title) is readable", false, "not available on this Mac right now")
                continue
            }
            check("\(target.title) is readable", true, percent(before))
            // Prefer moving down, so a self-test never makes anything louder or brighter than it was.
            let goUp = before < 0.2
            Simulator.run(goUp ? up : down, settings: settings)
            pump(0.05)
            let after = SystemLevels.get(target) ?? before
            check("\(edge)-edge slide moves \(target.title)", goUp ? after > before + 0.05 : after < before - 0.05,
                  "\(percent(before)) → \(percent(after))")
            SystemLevels.set(target, before)
            let restored = SystemLevels.get(target) ?? -1
            check("\(target.title) restored", abs(restored - before) < 0.02, percent(restored))
        }

        for script in Simulator.Script.allCases where script.shouldBeIgnored {
            check("ignored: \(script.rawValue)", Simulator.run(script, settings: settings).isEmpty)
        }

        if let muted = Audio.isMuted {
            let events = Simulator.run(.doubleTapTopRight, settings: settings)
            pump(0.2) // the action itself runs on the main queue
            check("double tap top-right fires once", events == [.cornerTriggered(.topRight)])
            check("double tap top-right toggles mute", Audio.isMuted == !muted)
            Audio.setMuted(muted)
            check("mute restored", Audio.isMuted == muted)
        } else {
            check("mute is readable", false, "this output has no mute control")
        }

        // Written back as it is, so a call or dictation in progress hears no difference.
        if let micMuted = Audio.isMicMuted {
            check("microphone mute can be written", Audio.setMicMuted(micMuted) && Audio.isMicMuted == micMuted,
                  micMuted ? "muted, left muted" : "on, left on")
        } else {
            print("SKIP  microphone mute can be written  (this microphone has no mute switch)")
        }

        // No monitor is needed to see that the way to one is there.
        check("monitor control entry points found", DDC.isAvailable)
        let displayServices = DDC.serviceLocations
        check("display connections are listed", !displayServices.isEmpty, displayServices.joined(separator: ", "))

        // A touch recording must survive being written out and read back, and replay to the same decisions.
        var recording = TouchRecorder.Recording(geometry: MultitouchBridge.shared.primaryGeometry, settings: settings)
        // Frames are 10.3 ms apart so that none lands exactly on one of the recognizer's time limits,
        // where the digits a text file drops could tip a decision the other way.
        var time = 50.0
        for script in [Simulator.Script.rightEdgeUp, .doubleTapTopRight, .palmDrift] {
            for frame in Simulator.frames(for: script) {
                recording.entries.append(.frame(time: time, touches: frame))
                time += 0.0103
            }
        }
        // Numbers lose their last digits in the text file, so compare what happened, not the exact fractions.
        func shape(_ events: [EngineEvent]) -> [String] {
            events.map {
                switch $0 {
                case let .slideBegan(edge, _): "began \(edge.rawValue)"
                case let .slideChanged(edge, _, _): "changed \(edge.rawValue)"
                case let .slideEnded(edge): "ended \(edge.rawValue)"
                case let .cornerTriggered(corner): "corner \(corner.rawValue)"
                }
            }
        }
        let replayed = TouchRecorder.Recording(text: recording.text)?.run() ?? []
        check("touch recording replays to the same events",
              !replayed.isEmpty && shape(replayed) == shape(recording.run()), "\(replayed.count) events")
        let beganRight = replayed.contains { if case .slideBegan(.right, _) = $0 { true } else { false } }
        check("replay sees the slide and the double tap", beganRight && replayed.last == .cornerTriggered(.topRight))

        // SwiftUI does not say when a window closes, so the live touch stream has to notice on its own.
        // A small window shows at the bottom left of the screen for under a second.
        NSApplication.shared.setActivationPolicy(.accessory)
        let window = NSWindow(contentRect: NSRect(x: 40, y: 40, width: 120, height: 60),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Color.clear.watchingTouches())
        window.orderFrontRegardless()
        // A window only learns that it can be seen while the app is handling events, as a running app always is.
        func handleEvents(_ seconds: Double) {
            let end = Date().addingTimeInterval(seconds)
            while let event = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) {
                NSApp.sendEvent(event)
            }
        }
        handleEvents(0.6)
        // Nothing can be seen while the display is asleep or locked, so there the test announces the window itself.
        let seen = window.occlusionState.contains(.visible)
        if !seen { NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window) }
        let whileOpen = TouchFeed.shared.isWatched
        window.close()
        handleEvents(0.2)
        check("touch stream runs only while its window is open", whileOpen && !TouchFeed.shared.isWatched,
              "open: \(whileOpen), closed: \(TouchFeed.shared.isWatched)"
                  + (seen ? "" : "; the window could not be seen (display asleep or locked), so the test announced it"))
        overlayChecks(check)
        tourChecks(check)

        MultitouchBridge.shared.start()
        let status = MultitouchBridge.shared.status
        check("MultitouchSupport loaded", status.frameworkLoaded)
        check("trackpad found", !status.pads.isEmpty,
              status.pads.map { String(format: "%.1f × %.1f mm", $0.geometry.widthMM, $0.geometry.heightMM) }.joined(separator: ", "))
        check("haptic actuator accepts a tick", Haptics.fire(actuationID: 1))
        // Stopping once freed the trackpads while still using them. Under MallocScribble=1 that crashes here.
        MultitouchBridge.shared.restart()
        check("trackpads come back after a restart", MultitouchBridge.shared.status.pads.count == status.pads.count)
        MultitouchBridge.shared.stop()

        // Open App, for real: Calculator comes to the front, the same gesture hides it, and it is quit again.
        // Skipped if Calculator is already open, so that nobody's own window is hidden or closed.
        let calculator = "com.apple.calculator"
        func running() -> NSRunningApplication? { NSRunningApplication.runningApplications(withBundleIdentifier: calculator).first }
        if running() == nil, Apps.url(of: calculator) != nil {
            let before = NSWorkspace.shared.frontmostApplication
            func wait(_ seconds: Double, until done: () -> Bool) -> Bool {
                let end = Date().addingTimeInterval(seconds)
                while !done(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
                return done()
            }
            let opened = Actions.perform(.openApp(calculator))
            let inFront = wait(5) { NSWorkspace.shared.frontmostApplication?.bundleIdentifier == calculator }
            check("Open App brings the app to the front", opened.ok && inFront, opened.label)
            let hidden = Actions.perform(.openApp(calculator))
            check("the same gesture hides it when it is in front", inFront && hidden.ok && wait(3) { running()?.isHidden == true }, hidden.label)
            _ = Actions.perform(.openApp(calculator))
            check("and brings it back when it is hidden",
                  wait(3) { running()?.isHidden == false && NSWorkspace.shared.frontmostApplication?.bundleIdentifier == calculator })
            running()?.terminate()
            let closed = wait(3) { running() == nil }
            // Asked back half a second after Calculator has gone. macOS picks the next app itself when the one in
            // front quits (measured: not always the one that was in front before), and that choice lands a moment
            // after the app is gone: asked at once, the first app came forward and lost the front again 0.3 s later.
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
            before?.activate()
            func isBack() -> Bool { NSWorkspace.shared.frontmostApplication?.processIdentifier == before?.processIdentifier }
            let back = wait(3, until: isBack)
            RunLoop.main.run(until: Date().addingTimeInterval(1))
            check("Calculator is closed again and the app that was in front stays in front", closed && back && isBack(),
                  NSWorkspace.shared.frontmostApplication?.localizedName ?? "nothing")
        } else {
            print("SKIP  Open App: Calculator is already open")
        }
        check("an app that is not on this Mac is reported, not opened", !Actions.perform(.openApp("com.example.not-installed")).ok)

        // The motion sensor behind the taps beside the trackpad: it opens without a password, both halves
        // report, their samples pair up, and it goes quiet when told to.
        if MotionSensor.isAvailable {
            let lock = NSLock()
            var counts = [0, 0], pairs = 0
            var pairer = MotionPairer()
            var second: [MotionPairer.Pair] = []
            MotionSensor.shared.listen { stream, report in
                lock.withLock {
                    counts[stream.rawValue] += 1
                    let new = pairer.feed(stream, report)
                    pairs += new.count
                    if second.count < 800 { second += new }
                }
            }
            check("motion sensor opens", MotionSensor.shared.start())
            RunLoop.main.run(until: Date().addingTimeInterval(1.5))
            MotionSensor.shared.stop()
            let heard = lock.withLock { (counts, pairs) }
            check("accelerometer and gyroscope report 800 times a second", heard.0.allSatisfy { (1000...1400).contains($0) },
                  "\(heard.0[0]) and \(heard.0[1]) in a second and a half")
            check("their samples pair up", heard.1 > 900, "\(heard.1) pairs")
            // Whether it is off: listen again without switching it on. A sensor left on would still be heard.
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            lock.withLock { counts = [0, 0] }
            let listening = MotionSensor.shared.start(switchingOn: false)
            RunLoop.main.run(until: Date().addingTimeInterval(0.7))
            MotionSensor.shared.stop()
            check("motion sensor is off after stopping", listening && lock.withLock { counts[0] + counts[1] } == 0,
                  "\(lock.withLock { counts[0] + counts[1] }) reports heard in 0.7 s of only listening")
            MotionSensor.shared.listen(nil)
        } else {
            print("SKIP  motion sensor: this Mac has none")
        }

        checksThatTouchNothing()

        print(failures == 0 ? "\nAll checks passed." : "\n\(failures) check(s) failed.")
        return failures == 0 ? 0 : 1
    }
}
/// Settings kept in memory only, for checks and snapshots that must leave nothing behind.
final class RememberedSettings: UserDefaults {
    var kept: [String: Bool] = [:]
    override func bool(forKey name: String) -> Bool { kept[name] ?? false }
    override func set(_ value: Bool, forKey name: String) { kept[name] = value }
    /// Whatever is kept that is not a flag.
    var others: [String: Any] = [:]
    override func object(forKey name: String) -> Any? { others[name] }
    override func string(forKey name: String) -> String? { others[name] as? String }
    override func set(_ value: Any?, forKey name: String) { others[name] = value }
}
/// A network that takes every question and never answers. Nothing leaves the Mac.
private final class NeverAnswers: URLProtocol {
    /// How many questions were let go: given up on, or called off.
    static var letGo = 0
    static var network: URLSessionConfiguration {
        let network = URLSessionConfiguration.ephemeral
        network.protocolClasses = [NeverAnswers.self]
        return network
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {}
    override func stopLoading() { DispatchQueue.main.async { Self.letGo += 1 } }
}
#endif
