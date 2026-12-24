import AppKit
import CoreAudio
import IOKit
import KnurlCore

/// Reads and writes the three levels an edge slide can control. Levels are 0…1; nil means "not available right now".
/// The playback position is not one of them: it belongs to a player, and `Players` asks for it and moves it.
enum SystemLevels {
    static func get(_ target: EdgeTarget) -> Double? {
        switch target {
        case .off, .playback: nil
        case .volume: Audio.volume
        case .brightness: Display.brightness
        case .keyboard: KeyboardLight.brightness
        }
    }

    @discardableResult
    static func set(_ target: EdgeTarget, _ level: Double) -> Bool {
        let level = level.clamped(to: 0...1)
        switch target {
        case .off, .playback: return false
        case .volume: return Audio.setVolume(level)
        case .brightness: return Display.setBrightness(level)
        case .keyboard: return KeyboardLight.setBrightness(level)
        }
    }
}

/// Volume and mute of the current output device, and mute of the current microphone, through public CoreAudio.
enum Audio {
    /// 'vmvc': the same virtual main volume the menu bar slider moves, whatever the device's channel layout.
    private static let virtualMainVolume: AudioObjectPropertySelector = 0x766D_7663

    private static func device(input: Bool) -> AudioDeviceID? {
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(mSelector: input ? kAudioHardwarePropertyDefaultInputDevice
                                                                  : kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return status == noErr && device != 0 ? device : nil
    }

    private static func address(_ selector: AudioObjectPropertySelector, input: Bool) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector,
                                   mScope: input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    private static func read<T>(_ selector: AudioObjectPropertySelector, _ initial: T, input: Bool = false) -> T? {
        guard let device = device(input: input) else { return nil }
        var address = address(selector, input: input)
        guard AudioObjectHasProperty(device, &address) else { return nil }
        var value = initial
        var size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutableBytes(of: &value) {
            AudioObjectGetPropertyData(device, &address, 0, nil, &size, $0.baseAddress!)
        }
        return status == noErr ? value : nil
    }

    private static func write<T>(_ selector: AudioObjectPropertySelector, _ value: T, input: Bool = false) -> Bool {
        guard let device = device(input: input) else { return false }
        var address = address(selector, input: input)
        guard AudioObjectHasProperty(device, &address) else { return false }
        return withUnsafeBytes(of: value) {
            AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<T>.size), $0.baseAddress!)
        } == noErr
    }

    /// nil for outputs with no software volume, such as most HDMI and DisplayPort monitors.
    static var volume: Double? { read(virtualMainVolume, Float32(0)).map(Double.init) }

    static func setVolume(_ level: Double) -> Bool { write(virtualMainVolume, Float32(level)) }

    static var isMuted: Bool? { read(kAudioDevicePropertyMute, UInt32(0)).map { $0 != 0 } }

    @discardableResult
    static func setMuted(_ muted: Bool) -> Bool { write(kAudioDevicePropertyMute, UInt32(muted ? 1 : 0)) }

    // ponytail: the microphone's own mute switch only. A microphone without one answers nil;
    // turning its input level to zero instead is the upgrade when someone has such a microphone.
    static var isMicMuted: Bool? { read(kAudioDevicePropertyMute, UInt32(0), input: true).map { $0 != 0 } }

    @discardableResult
    static func setMicMuted(_ muted: Bool) -> Bool { write(kAudioDevicePropertyMute, UInt32(muted ? 1 : 0), input: true) }
}

/// Screen brightness of the display the pointer is on. Apple's own displays, built in or external, answer to the
/// private DisplayServices framework (the public IOKit route does nothing on Apple silicon). Any other monitor
/// is asked over DDC/CI.
enum Display {
    private static let library = DynamicLibrary("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices")
    private static let getBrightness: (@convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32)? =
        library.symbol("DisplayServicesGetBrightness")
    private static let setBrightnessFn: (@convention(c) (CGDirectDisplayID, Float) -> Int32)? =
        library.symbol("DisplayServicesSetBrightness")

    private static let lock = NSLock()
    /// The display the last reading came from. Writes go to it, so a slide that began on one display
    /// stays with it even if the pointer wanders onto another.
    private static var current: (id: CGDirectDisplayID, overDDC: Bool)?

    /// The displays to try: the one under the pointer, then the built-in one, then the rest.
    private static var candidates: [CGDirectDisplayID] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(8, &ids, &count) == .success else { return [] }
        var order = ids.prefix(Int(count)).sorted { CGDisplayIsBuiltin($0) > CGDisplayIsBuiltin($1) }
        var underPointer = CGDirectDisplayID(0)
        var found: UInt32 = 0
        if let point = CGEvent(source: nil)?.location,
           CGGetDisplaysWithPoint(point, 1, &underPointer, &found) == .success, found > 0,
           let index = order.firstIndex(of: underPointer) {
            order.insert(order.remove(at: index), at: 0)
        }
        return order
    }

    /// Apple's vendor number in the identification data a display reports ("APP").
    private static let appleVendor: UInt32 = 0x610

    private static func read() -> (id: CGDirectDisplayID, overDDC: Bool, level: Double)? {
        let displays = candidates
        func own(_ id: CGDirectDisplayID) -> Double? {
            var level: Float = 0
            guard let getBrightness, getBrightness(id, &level) == 0 else { return nil }
            return Double(level)
        }
        // First the displays known to obey: Apple's own way for Apple's displays, DDC for a monitor that answers it.
        // DisplayServices answering for another maker's monitor is no proof that the monitor obeys.
        for id in displays {
            if CGDisplayIsBuiltin(id) != 0 || CGDisplayVendorNumber(id) == appleVendor {
                if let level = own(id) { return (id, false, level) }
            } else if let level = DDC.brightness(of: id) {
                return (id, true, level)
            }
        }
        // Last, as it was before DDC: any display Apple's own way answers for.
        for id in displays {
            if let level = own(id) { return (id, false, level) }
        }
        return nil
    }

    static var brightness: Double? {
        let reading = read()
        lock.withLock { current = reading.map { ($0.id, $0.overDDC) } }
        return reading?.level
    }

    static func setBrightness(_ level: Double) -> Bool {
        if lock.withLock({ current }) == nil { _ = brightness }
        guard let target = lock.withLock({ current }) else { return false }
        if target.overDDC { return DDC.setBrightness(level, of: target.id) }
        return setBrightnessFn.map { $0(target.id, Float(level)) == 0 } ?? false
    }
}

/// Brightness of a monitor that is not Apple's, over DDC/CI: the control channel in the display cable.
/// On Apple silicon that channel is reached through IOAVService, a private part of IOKit.
/// Written from the protocol and from what the open-source MonitorControl sends. Not yet run against a real monitor.
enum DDC {
    private static let iokit = DynamicLibrary("/System/Library/Frameworks/IOKit.framework/IOKit")
    private typealias Transfer = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
    private static let create: (@convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?)? =
        iokit.symbol("IOAVServiceCreateWithService")
    private static let writeI2C: Transfer? = iokit.symbol("IOAVServiceWriteI2C")
    private static let readI2C: Transfer? = iokit.symbol("IOAVServiceReadI2C")

    /// Where every monitor listens for DDC/CI on the cable, and the address messages are sent from.
    private static let chip: UInt32 = 0x37, host: UInt32 = 0x51
    // Timings in seconds, the ones MonitorControl uses. Monitors differ: these are the knobs if one misbehaves.
    /// A monitor drops a message now and then, so each goes out this many times, this far apart.
    private static let sendCount = 2, sendPause = 0.01
    /// A monitor needs this long to prepare an answer, and gets this many chances to give a sound one.
    private static let answerPause = 0.05, askCount = 5, retryPause = 0.02
    /// The DDC/CI standard asks for this much quiet after a control is set.
    private static let setGap = 0.05
    /// How long a reading is trusted, and how long a monitor that did not answer is left alone.
    /// A monitor is asked on the slide's own queue, so each asking of a silent one delays that slide by up to half a second.
    private static let trust = 60.0, leftAlone = 300.0

    private static let lock = NSLock()
    private static var known: [CGDirectDisplayID: (value: UInt16, max: UInt16, at: Date)] = [:]
    private static var deaf: [CGDirectDisplayID: Date] = [:]
    private static var lastSet = Date.distantPast

    static var isAvailable: Bool { create != nil && writeI2C != nil && readI2C != nil }

    /// nil for a monitor that does not answer: many televisions, and screens behind some docks and adapters.
    static func brightness(of display: CGDirectDisplayID) -> Double? {
        lock.withLock {
            let now = Date()
            if let state = known[display], now.timeIntervalSince(state.at) < trust { return level(state) }
            if let failed = deaf[display], now.timeIntervalSince(failed) < leftAlone { return nil }
            guard let service = soleExternalService(), let answer = ask(service) else {
                // One that answered before is not given up on for a missed answer.
                guard let state = known[display] else {
                    deaf[display] = now
                    return nil
                }
                known[display]?.at = now
                return level(state)
            }
            known[display] = (answer.current, answer.max, now)
            deaf[display] = nil
            return level((answer.current, answer.max, now))
        }
    }

    /// Needs a reading first: that is where how far the control goes comes from.
    static func setBrightness(_ level: Double, of display: CGDirectDisplayID) -> Bool {
        lock.withLock {
            guard let state = known[display] else { return false }
            let value = UInt16((level.clamped(to: 0...1) * Double(state.max)).rounded())
            guard value != state.value else { return true }
            // Waiting, not skipping: the last value of a slide must arrive. The router adds up what the finger does meanwhile.
            let wait = setGap - Date().timeIntervalSince(lastSet)
            if wait > 0 { Thread.sleep(forTimeInterval: wait) }
            guard let service = soleExternalService(),
                  send(DDCMessage.set(DDCMessage.brightness, to: value), to: service) else { return false }
            lastSet = Date()
            known[display] = (value, state.max, lastSet)
            return true
        }
    }

    private static func level(_ state: (value: UInt16, max: UInt16, at: Date)) -> Double {
        Double(state.value) / Double(state.max)
    }

    /// Every display connection the Mac has, with where it leads: "Embedded" for the built-in screen, "External" for a monitor.
    private static func forEachDisplayService(_ body: (io_service_t, String) -> Void) {
        var iterator = io_iterator_t()
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator) == KERN_SUCCESS else { return }
        defer { IOObjectRelease(iterator) }
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            let location = IORegistryEntryCreateCFProperty(entry, "Location" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? String
            body(entry, location ?? "")
        }
    }

    static var serviceLocations: [String] {
        var locations: [String] = []
        forEachDisplayService { locations.append($1) }
        return locations
    }

    // ponytail: one monitor. With two or more external displays nothing here says which connection drives which
    // screen, so DDC stays off rather than dim the wrong one. Matching each by its EDID is the upgrade.
    private static func soleExternalService() -> CFTypeRef? {
        guard let create else { return nil }
        var services: [CFTypeRef] = []
        forEachDisplayService { entry, location in
            if location == "External", let service = create(kCFAllocatorDefault, entry)?.takeRetainedValue() {
                services.append(service)
            }
        }
        return services.count == 1 ? services[0] : nil
    }

    private static func send(_ message: [UInt8], to service: CFTypeRef) -> Bool {
        guard let writeI2C else { return false }
        var message = message
        var sent = false
        for _ in 0..<sendCount {
            Thread.sleep(forTimeInterval: sendPause)
            sent = writeI2C(service, chip, host, &message, UInt32(message.count)) == KERN_SUCCESS
        }
        return sent
    }

    private static func ask(_ service: CFTypeRef) -> (current: UInt16, max: UInt16)? {
        guard let readI2C else { return nil }
        for _ in 0..<askCount {
            if send(DDCMessage.ask(DDCMessage.brightness), to: service) {
                Thread.sleep(forTimeInterval: answerPause)
                var reply = [UInt8](repeating: 0, count: DDCMessage.answerLength)
                if readI2C(service, chip, 0, &reply, UInt32(reply.count)) == KERN_SUCCESS,
                   let answer = DDCMessage.answer(reply, for: DDCMessage.brightness) {
                    return answer
                }
            }
            Thread.sleep(forTimeInterval: retryPause)
        }
        return nil
    }
}

/// Keyboard backlight through the private CoreBrightness framework.
enum KeyboardLight {
    private typealias Getter = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias Setter = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool
    private typealias Flag = @convention(c) (AnyObject, Selector, UInt64) -> Bool

    /// The built-in keyboard answers to 1 (checked on a MacBook Air M4, macOS 26.5).
    private static let keyboardID: UInt64 = 1
    private static let getSelector = NSSelectorFromString("brightnessForKeyboard:")
    private static let setSelector = NSSelectorFromString("setBrightness:forKeyboard:")
    private static let suppressedSelector = NSSelectorFromString("isBacklightSuppressedOnKeyboard:")

    private static let client: NSObject? = {
        _ = DynamicLibrary("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness")
        guard let type = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return nil }
        let client = type.init()
        return client.responds(to: getSelector) && client.responds(to: setSelector) ? client : nil
    }()

    /// nil on Macs without a backlit keyboard.
    static var brightness: Double? {
        guard let client else { return nil }
        let level = unsafeBitCast(client.method(for: getSelector), to: Getter.self)(client, getSelector, keyboardID)
        return level >= 0 ? Double(level) : nil
    }

    static func setBrightness(_ level: Double) -> Bool {
        guard let client else { return false }
        return unsafeBitCast(client.method(for: setSelector), to: Setter.self)(client, setSelector, Float(level), keyboardID)
    }

    /// In a bright room macOS switches the backlight off: writes succeed but nothing lights up.
    static var isSuppressedByAmbientLight: Bool {
        guard let client, client.responds(to: suppressedSelector) else { return false }
        return unsafeBitCast(client.method(for: suppressedSelector), to: Flag.self)(client, suppressedSelector, keyboardID)
    }
}
