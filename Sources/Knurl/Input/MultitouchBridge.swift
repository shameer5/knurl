import AppKit
import IOKit
import KnurlCore

/// Apple's private MultitouchSupport framework: the only way to see where fingers are on the trackpad
/// (public APIs only report touches inside your own window).
private enum MT {
    typealias Device = UnsafeMutableRawPointer
    typealias FrameCallback = @convention(c) (Device?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32

    static let createList: (@convention(c) () -> Unmanaged<CFArray>?)? = DynamicLibrary.multitouch.symbol("MTDeviceCreateList")
    static let register: (@convention(c) (Device, FrameCallback) -> Void)? = DynamicLibrary.multitouch.symbol("MTRegisterContactFrameCallback")
    static let unregister: (@convention(c) (Device, FrameCallback) -> Void)? = DynamicLibrary.multitouch.symbol("MTUnregisterContactFrameCallback")
    static let start: (@convention(c) (Device, Int32) -> Int32)? = DynamicLibrary.multitouch.symbol("MTDeviceStart")
    static let stop: (@convention(c) (Device) -> Int32)? = DynamicLibrary.multitouch.symbol("MTDeviceStop")
    static let surfaceSize: (@convention(c) (Device, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32)? =
        DynamicLibrary.multitouch.symbol("MTDeviceGetSensorSurfaceDimensions")
    static let isBuiltIn: (@convention(c) (Device) -> Bool)? = DynamicLibrary.multitouch.symbol("MTDeviceIsBuiltIn")
    static let familyID: (@convention(c) (Device, UnsafeMutablePointer<Int32>) -> Int32)? = DynamicLibrary.multitouch.symbol("MTDeviceGetFamilyID")
    static let deviceID: (@convention(c) (Device, UnsafeMutablePointer<UInt64>) -> Int32)? = DynamicLibrary.multitouch.symbol("MTDeviceGetDeviceID")
}

private let frameCallback: MT.FrameCallback = { device, touches, count, _, _ in
    if let device { MultitouchBridge.shared.ingest(device: device, data: touches, count: Int(count)) }
    return 0
}

/// Owns the trackpads: starts them, turns their frames into engine input, and reports what the engine decides.
final class MultitouchBridge {
    static let shared = MultitouchBridge()

    struct PadInfo {
        let geometry: PadGeometry
        let builtIn: Bool
        let family: Int32
        let deviceID: UInt64
        let engineSummary: String
    }

    struct Status {
        var frameworkLoaded: Bool
        var pads: [PadInfo]
        var frameCount: Int
        /// Seconds since the last touch frame; nil if none has arrived yet.
        var lastFrameAge: Double?
        /// Frames whose numbers made no sense, which would mean the private frame layout changed.
        var malformedFrames: Int
    }

    private struct Pad {
        let ref: MT.Device
        let engine: GestureEngine
        let geometry: PadGeometry
        let builtIn: Bool
        let family: Int32
        let deviceID: UInt64
        let pointer = PointerHold()
    }

    /// Where the pointer was when a finger landed, and where it is being held during a slide.
    /// Only touched on its trackpad's frame thread.
    private final class PointerHold {
        var contactCount = 0
        var atTouchDown: (point: CGPoint, time: Double)?
        var held: CGPoint?
    }

    /// Engine decisions, called on whatever thread produced them and in the order the engines made them.
    /// Must return quickly and must not call back into the bridge.
    var onEvents: (([EngineEvent]) -> Void)?
    /// The corner that waits for its next tap, or nil once none does. With two trackpads it is the one that was hit
    /// last. Called when that changes, after the events of the same moment and on the same terms.
    var onArmed: ((ArmedCorner?) -> Void)?

    /// Held from asking an engine until its answer is handed over, so that a slide's end can never
    /// overtake its beginning when a frame, a click and a settings change arrive on different threads.
    private let delivery = NSLock()
    /// The armed corner that was last told of. Only touched while `delivery` is held.
    private var toldArmed: ArmedCorner?

    private func deliver(_ ask: () -> [EngineEvent]) {
        delivery.lock()
        defer { delivery.unlock() }
        let events = ask()
        if !events.isEmpty { onEvents?(events) }
        let now = ProcessInfo.processInfo.systemUptime
        // ponytail: one armed corner for every trackpad, the one hit last. With two, a corner that waits on the
        // other goes dark on the drawing, and its older wait can take the place of a bloom in the same corner.
        // Tell of every trackpad's corner, and let only a later wait relight one, if two trackpads come to matter.
        let armed = lock.withLock { pads }.compactMap { $0.engine.armed(at: now) }.max { $0.until < $1.until }
        if armed != toldArmed {
            toldArmed = armed
            onArmed?(armed)
        }
    }

    private let lock = NSLock()
    private var pads: [Pad] = []
    private var deviceList: CFArray?
    private var settings = KnurlSettings()
    private var feedEnabled = false
    private var holdRefused = false
    private var slidePad = PadGeometry.fallback
    private var frameCount = 0
    private var malformedFrames = 0
    private var lastFrameTime: Double?
    private var notifyPort: IONotificationPortRef?
    private var restartWork: DispatchWorkItem?

    // MARK: Lifecycle (main thread)

    func start() {
        guard let createList = MT.createList, let register = MT.register, let startDevice = MT.start else {
            Log.add(.touch, "MultitouchSupport is missing symbols; touch input unavailable")
            return
        }
        watchHotplug() // before anything can fail, so a trackpad that turns up later is still noticed
        guard lock.withLock({ pads.isEmpty }), let list = createList()?.takeRetainedValue() else { return }

        // A finger resting on the pad right now did not land in any zone: it counts for nothing until it lifts.
        let settled = ProcessInfo.processInfo.systemUptime + 0.1
        var found: [Pad] = []
        for index in 0..<CFArrayGetCount(list) {
            guard let raw = CFArrayGetValueAtIndex(list, index) else { continue }
            let ref = UnsafeMutableRawPointer(mutating: raw)
            var width: Int32 = 0, height: Int32 = 0, family: Int32 = -1
            var id: UInt64 = 0
            _ = MT.surfaceSize?(ref, &width, &height) // hundredths of a millimetre
            _ = MT.familyID?(ref, &family)
            _ = MT.deviceID?(ref, &id)
            // A Magic Mouse is also a multitouch device; its surface is taller than wide. Trackpads are the reverse.
            if width > 0, height > 0, width <= height {
                Log.add(.touch, "skipping multitouch device family \(family): not a trackpad (\(width)×\(height))")
                continue
            }
            let geometry = width > 0 && height > 0
                ? PadGeometry(widthMM: Double(width) / 100, heightMM: Double(height) / 100)
                : PadGeometry.fallback
            let builtIn = MT.isBuiltIn?(ref) ?? false
            let engine = GestureEngine(config: Self.config(settings, geometry: geometry, builtIn: builtIn),
                                       staleBefore: settled)
            engine.typingGuard = { Self.isTyping }
            engine.dragGuard = { Self.isButtonHeld }
            #if DEBUG
            engine.trace = { Log.add(.engine, $0) }
            #endif
            found.append(Pad(ref: ref, engine: engine, geometry: geometry,
                             builtIn: builtIn, family: family, deviceID: id))
        }

        lock.withLock {
            deviceList = list
            pads = found
        }
        for pad in found {
            register(pad.ref, frameCallback)
            let status = startDevice(pad.ref, 0)
            Log.add(.touch, String(format: "trackpad started (status %d): %.1f × %.1f mm, %@, family %d",
                                   status, pad.geometry.widthMM, pad.geometry.heightMM,
                                   pad.builtIn ? "built-in" : "external", pad.family))
        }
        Haptics.deviceID = (found.first(where: \.builtIn) ?? found.first)?.deviceID ?? 0
        if found.isEmpty { Log.add(.touch, "no trackpad found") }
    }

    func stop() {
        let old = lock.withLock {
            let old = pads
            pads = []
            return old
        }
        for pad in old {
            MT.unregister?(pad.ref, frameCallback)
            _ = MT.stop?(pad.ref)
        }
        // The list owns the devices: letting it go before they are stopped frees them under MTDeviceStop.
        lock.withLock { deviceList = nil }
        // A slide in progress will get no more frames, so it ends here.
        for pad in old { deliver { pad.engine.reset() } }
    }

    /// Trackpads stop sending frames across sleep and when a Bluetooth trackpad reconnects; starting over fixes both.
    func restart() {
        Log.add(.touch, "restarting trackpads")
        stop()
        start()
    }

    func apply(_ settings: KnurlSettings) {
        let current = lock.withLock {
            self.settings = settings
            return pads
        }
        for pad in current {
            deliver { pad.engine.update(Self.config(settings, geometry: pad.geometry, builtIn: pad.builtIn)) }
        }
    }

    private static func config(_ settings: KnurlSettings, geometry: PadGeometry, builtIn: Bool) -> EngineConfig {
        var config = settings.engineConfig(geometry: geometry)
        // Only with tap to click does macOS follow a corner tap with a click that has to be swallowed.
        // Unknown counts as on: losing one stray click beats clicking whatever is under the pointer on every tap.
        // ponytail: read when the trackpads start and when Knurl's settings change, not when the user
        // flips tap to click in System Settings. Watch the preference if that ever matters.
        let domain = (builtIn ? "com.apple.AppleMultitouchTrackpad" : "com.apple.driver.AppleBluetoothMultitouch.trackpad") as CFString
        var known: DarwinBoolean = false
        CFPreferencesAppSynchronize(domain)
        let tapToClick = CFPreferencesGetAppBooleanValue("Clicking" as CFString, domain, &known)
        if known.boolValue, !tapToClick { config.syntheticClickWindow = 0 }
        return config
    }

    /// When a finger last landed on a trackpad or left one, in seconds since startup.
    var contactsChanged: Double { lock.withLock { lastContactChange } }
    private var lastContactChange = 0.0

    private static var isTyping: Bool {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown) < 0.35
    }

    private static var isButtonHeld: Bool {
        CGEventSource.buttonState(.hidSystemState, button: .left) || CGEventSource.buttonState(.hidSystemState, button: .right)
    }

    /// The slide that just began has nothing to move, so the pointer goes back to the finger.
    func refusePointerHold() {
        lock.withLock { holdRefused = true }
    }

    /// Geometry of the trackpad that the last slide began on.
    var slideGeometry: PadGeometry { lock.withLock { slidePad } }

    func setFeedEnabled(_ enabled: Bool) {
        lock.withLock { feedEnabled = enabled }
    }

    var status: Status {
        let now = ProcessInfo.processInfo.systemUptime
        return lock.withLock {
            Status(frameworkLoaded: MT.createList != nil,
                   pads: pads.map {
                       PadInfo(geometry: $0.geometry, builtIn: $0.builtIn, family: $0.family,
                               deviceID: $0.deviceID, engineSummary: $0.engine.debugSummary)
                   },
                   frameCount: frameCount,
                   lastFrameAge: lastFrameTime.map { now - $0 },
                   malformedFrames: malformedFrames)
        }
    }

    /// Geometry of the trackpad the UI should draw.
    var primaryGeometry: PadGeometry {
        lock.withLock { (pads.first(where: \.builtIn) ?? pads.first)?.geometry ?? .fallback }
    }

    // MARK: Clicks (main thread, from the event tap)

    /// `button` is 0 for the left button and 1 for the right. Returns whether to swallow the press.
    func mouseDown(button: Int) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        #if DEBUG
        TouchRecorder.shared.mark(button == 0 ? "down" : "down\(button)", time: now)
        #endif
        for pad in lock.withLock({ pads }) {
            var swallow = false
            deliver {
                let result = pad.engine.mouseDown(time: now, button: button)
                swallow = result.swallow
                return result.events
            }
            if swallow { return true }
        }
        return false
    }

    func mouseUp(button: Int) -> Bool {
        #if DEBUG
        TouchRecorder.shared.mark(button == 0 ? "up" : "up\(button)")
        #endif
        return lock.withLock { pads }.contains { $0.engine.mouseUp(button: button) }
    }

    // MARK: Frames (multitouch thread)

    fileprivate func ingest(device: MT.Device, data: UnsafeMutableRawPointer?, count: Int) {
        let now = ProcessInfo.processInfo.systemUptime
        lock.lock()
        let pad = pads.first { $0.ref == device }
        let feed = feedEnabled
        frameCount += 1
        lastFrameTime = now
        lock.unlock()
        guard let pad else { return }

        guard let raw = TouchFrame.parse(data, count: count) else {
            lock.withLock { malformedFrames += 1 }
            return
        }
        let contacts = raw.filter(\.isContact).map {
            TouchSample(id: $0.id, x: $0.x, y: $0.y, majorAxisMM: $0.majorAxisMM)
        }

        // The finger has already nudged the pointer by the time a slide activates,
        // so remember where the pointer was when the finger landed and put it back there.
        let pointer = pad.pointer
        if contacts.count == 1, pointer.contactCount == 0, let point = CGEvent(source: nil)?.location {
            pointer.atTouchDown = (point, now)
        }
        if contacts.count != pointer.contactCount { lock.withLock { lastContactChange = now } }
        pointer.contactCount = contacts.count

        #if DEBUG
        TouchRecorder.shared.frame(contacts, time: now, geometry: pad.geometry, device: pad.deviceID,
                                   typing: Self.isTyping, held: Self.isButtonHeld)
        #endif
        var began = false
        deliver {
            let events = pad.engine.process(contacts, time: now)
            began = events.contains { if case .slideBegan = $0 { true } else { false } }
            // Cleared before the router hears of the slide, so its refusal cannot be wiped out afterwards.
            if began { lock.withLock { (holdRefused, slidePad) = (false, pad.geometry) } }
            return events
        }

        if began, lock.withLock({ settings.freezePointer }) {
            // A finger that rested before sliding may have moved the pointer since it landed; going back
            // that far would be a jump, so then the pointer is held where it is now.
            let landing = pointer.atTouchDown.flatMap { now - $0.time < 0.5 ? $0.point : nil }
            pointer.held = landing ?? CGEvent(source: nil)?.location
        }
        if let point = pointer.held {
            // After a warp macOS ignores pointer movement for a moment, so warping every frame holds it still.
            CGWarpMouseCursorPosition(point)
            if !pad.engine.isSliding || lock.withLock({ holdRefused }) {
                CGAssociateMouseAndMouseCursorPosition(1) // ends that pause so the pointer responds at once
                pointer.held = nil
            }
        }

        if feed {
            let geometry = pad.geometry
            DispatchQueue.main.async { TouchFeed.shared.ingest(raw, geometry: geometry) }
        }
    }

    // MARK: Hot-plug

    private func watchHotplug() {
        guard notifyPort == nil, let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        notifyPort = port
        IONotificationPortSetDispatchQueue(port, .main)
        let changed: IOServiceMatchingCallback = { _, iterator in
            MultitouchBridge.drain(iterator)
            MultitouchBridge.shared.scheduleRestart()
        }
        for kind in [kIOFirstMatchNotification, kIOTerminatedNotification] {
            var iterator: io_iterator_t = 0
            if IOServiceAddMatchingNotification(port, kind, IOServiceMatching("AppleMultitouchDevice"),
                                                changed, nil, &iterator) == KERN_SUCCESS {
                MultitouchBridge.drain(iterator) // arms the notification
            }
        }
    }

    private static func drain(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != 0 { IOObjectRelease(service) }
    }

    private func scheduleRestart() {
        restartWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.restart() }
        restartWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }
}
