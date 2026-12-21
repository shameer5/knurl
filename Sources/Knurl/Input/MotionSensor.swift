import Foundation
import IOKit
import IOKit.hid
import KnurlCore

/// The Mac's own accelerometer and gyroscope. Apple-silicon laptops carry both, and macOS has no public way to
/// read them, but each is a plain HID device that reports 800 times a second once its driver is given a report
/// interval. Reading them needs no permission and no administrator rights.
///
/// `start` and `stop` on the main thread; reports arrive on the sensor's own queue.
final class MotionSensor {
    typealias Stream = MotionPairer.Stream

    static let shared = MotionSensor()

    /// Microseconds between samples. 1250 is 800 a second, the fastest the sensor gives.
    static let reportInterval = 1250
    private static let usagePage = 0xFF00
    /// The HID usage of each sensor on Apple's vendor page.
    private static func usage(_ stream: Stream) -> Int { stream == .accelerometer ? 3 : 9 }

    private let queue = DispatchQueue(label: "knurl.motion", qos: .userInteractive)
    private var taps: [Tap] = []
    private var watchdog: DispatchSourceTimer?
    private(set) var isRunning = false
    private var switchedOn = false
    // Queue only.
    private var handler: ((Stream, MotionReport) -> Void)?
    private var lastReport = 0.0

    /// Whether this Mac has the sensor at all.
    static var isAvailable: Bool {
        Stream.allCases.allSatisfy { stream in
            guard let found = service("AppleSPUHIDDevice", stream) else { return false }
            IOObjectRelease(found)
            return true
        }
    }

    /// Runs `work` on the sensor's queue, in step with the reports. For changing what `handler` reads.
    func perform(_ work: @escaping () -> Void) {
        queue.async(execute: work)
    }

    /// `handler` gets every report, on the sensor's queue.
    func listen(_ handler: ((Stream, MotionReport) -> Void)?) {
        queue.async { self.handler = handler }
    }

    /// `switchingOn: false` only listens. It hears a sensor that something else has switched on and leaves it
    /// as it is, which is how to tell whether the sensor is on: the system registry reads 0 either way.
    @discardableResult
    func start(switchingOn: Bool = true) -> Bool {
        guard !isRunning else { return true }
        var opened: [Tap] = []
        for stream in Stream.allCases {
            guard let found = Self.service("AppleSPUHIDDevice", stream) else { continue }
            defer { IOObjectRelease(found) }
            guard let device = IOHIDDeviceCreate(kCFAllocatorDefault, found),
                  IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else { continue }
            let tap = Tap(sensor: self, stream: stream, device: device)
            IOHIDDeviceRegisterInputReportCallback(device, tap.buffer, Tap.capacity, { context, _, _, _, _, report, length in
                guard let context else { return }
                let tap = Unmanaged<Tap>.fromOpaque(context).takeUnretainedValue()
                tap.sensor?.received(tap.stream, UnsafeBufferPointer(start: report, count: length))
            }, Unmanaged.passUnretained(tap).toOpaque())
            IOHIDDeviceSetDispatchQueue(device, queue)
            // The device holds this block, and so the tap, until it has stopped calling back.
            IOHIDDeviceSetCancelHandler(device) { IOHIDDeviceClose(tap.device, IOOptionBits(kIOHIDOptionsTypeNone)) }
            IOHIDDeviceActivate(device)
            opened.append(tap)
        }
        // A knock is read from both, so one alone is no use.
        guard opened.count == Stream.allCases.count else {
            opened.forEach { IOHIDDeviceCancel($0.device) }
            return false
        }
        taps = opened
        isRunning = true
        switchedOn = switchingOn
        guard switchingOn else { return true }
        Self.setInterval(Self.reportInterval)

        // ponytail: a check every three seconds. Sleep, or another program that reads the sensor and switches it
        // off when it leaves, stops the reports without a word; asking again starts them.
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 3, repeating: 3, leeway: .seconds(1))
        timer.setEventHandler { [weak self] in
            guard let self, ProcessInfo.processInfo.systemUptime - lastReport > 2 else { return }
            Self.setInterval(Self.reportInterval)
        }
        timer.resume()
        watchdog = timer
        return true
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        watchdog?.cancel()
        watchdog = nil
        if switchedOn { Self.setInterval(0) }
        taps.forEach { IOHIDDeviceCancel($0.device) }
        taps = []
    }

    /// For a sensor that a killed run left reporting.
    static func switchOff() {
        if !shared.isRunning { setInterval(0) }
    }

    private func received(_ stream: Stream, _ bytes: UnsafeBufferPointer<UInt8>) {
        guard let report = MotionReport(bytes) else { return }
        lastReport = ProcessInfo.processInfo.systemUptime
        handler?(stream, report)
    }

    /// The interval goes to the driver under the device; the device itself takes the property and does nothing with it.
    private static func setInterval(_ microseconds: Int) {
        for stream in Stream.allCases {
            guard let driver = service("AppleSPUHIDDriver", stream) else { continue }
            IORegistryEntrySetCFProperty(driver, "ReportInterval" as CFString, microseconds as CFNumber)
            IOObjectRelease(driver)
        }
    }

    /// The caller releases what this returns.
    private static func service(_ className: String, _ stream: Stream) -> io_service_t? {
        var iterator = io_iterator_t()
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(className), &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }
        func number(_ entry: io_registry_entry_t, _ key: String) -> Int? {
            (IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber)?.intValue
        }
        while case let candidate = IOIteratorNext(iterator), candidate != 0 {
            if number(candidate, "PrimaryUsagePage") == usagePage, number(candidate, "PrimaryUsage") == usage(stream) {
                return candidate
            }
            IOObjectRelease(candidate)
        }
        return nil
    }

    /// One open sensor and the memory its reports land in.
    private final class Tap {
        static let capacity = 64
        weak var sensor: MotionSensor?
        let stream: Stream
        let device: IOHIDDevice
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: capacity)

        init(sensor: MotionSensor, stream: Stream, device: IOHIDDevice) {
            self.sensor = sensor
            self.stream = stream
            self.device = device
        }

        deinit {
            buffer.deallocate()
        }
    }
}
