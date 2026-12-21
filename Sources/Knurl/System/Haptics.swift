import AppKit

/// Clicks from the trackpad's Taptic Engine, so a slide feels like turning a knob with detents.
enum Haptics {
    enum Tick: String, CaseIterable {
        /// The slide took over.
        case begin
        /// Crossed another 10 %.
        case detent
        /// Hit 0 % or 100 %.
        case limit
        /// A corner fired.
        case action
    }

    // Ticks come from the router's queue and the main thread, and settings change under them,
    // so everything that can change sits behind one lock.
    private static let lock = NSLock()
    private static var state = (enabled: true,
                                ids: [Tick.begin: Int32(3), .detent: 1, .limit: 6, .action: 4],
                                deviceID: UInt64(0))

    static var enabled: Bool {
        get { lock.withLock { state.enabled } }
        set { lock.withLock { state.enabled = newValue } }
    }

    /// Which firmware actuation each tick plays. Known IDs are 1–6 (lightest to heaviest), 15 and 16.
    /// These defaults are a first guess; feel them in the debug console and change them there.
    static var actuationIDs: [Tick: Int32] {
        get { lock.withLock { state.ids } }
        set { lock.withLock { state.ids = newValue } }
    }

    /// Set by the touch bridge: the trackpad to actuate.
    static var deviceID: UInt64 {
        get { lock.withLock { state.deviceID } }
        set {
            let changed = lock.withLock {
                defer { state.deviceID = newValue }
                return state.deviceID != newValue
            }
            if changed { queue.async { closeActuator() } }
        }
    }

    static func tick(_ tick: Tick) {
        guard enabled, let id = actuationIDs[tick] else { return }
        queue.async { _ = actuate(id) }
    }

    /// Plays one actuation right now and reports whether the trackpad accepted it. For the debug console.
    static func fire(actuationID: Int32) -> Bool {
        queue.sync { actuate(actuationID) }
    }

    // MARK: Private MultitouchSupport actuator

    private static let create: (@convention(c) (UInt64) -> Unmanaged<CFTypeRef>?)? =
        DynamicLibrary.multitouch.symbol("MTActuatorCreateFromDeviceID")
    private static let open: (@convention(c) (CFTypeRef) -> Int32)? =
        DynamicLibrary.multitouch.symbol("MTActuatorOpen")
    private static let close: (@convention(c) (CFTypeRef) -> Int32)? =
        DynamicLibrary.multitouch.symbol("MTActuatorClose")
    private static let actuateFn: (@convention(c) (CFTypeRef, Int32, UInt32, Float, Float) -> Int32)? =
        DynamicLibrary.multitouch.symbol("MTActuatorActuate")

    private static let queue = DispatchQueue(label: "knurl.haptics")
    private static var actuator: CFTypeRef?

    private static func actuate(_ id: Int32) -> Bool {
        let deviceID = deviceID
        if actuator == nil, deviceID != 0, let made = create?(deviceID)?.takeRetainedValue(), open?(made) == 0 {
            actuator = made
        }
        if let actuator, let actuateFn, actuateFn(actuator, id, 0, 0, 2) == 0 { return true }
        // Public fallback. It is weaker and only fires while a finger is on the trackpad.
        DispatchQueue.main.async {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
        return false
    }

    private static func closeActuator() {
        if let actuator { _ = close?(actuator) }
        actuator = nil
    }
}
