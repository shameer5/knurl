import AppKit
import KnurlCore

/// Sits in front of every mouse click so that clicks made inside an active corner zone
/// trigger the corner's action instead of reaching the app under the pointer.
/// Needs Accessibility access; without it corners still work by tap, but clicks pass through.
final class ClickTap {
    static let shared = ClickTap()

    private var port: CFMachPort?
    private var source: CFRunLoopSource?

    var isInstalled: Bool { port != nil }

    /// Installs the tap only while it is useful: something is in a corner and we are allowed to.
    func sync(with settings: KnurlSettings) {
        let wanted = settings.enabled
            && PadCorner.allCases.contains { settings[$0] != .none }
            && AXIsProcessTrusted()
        if wanted, port == nil { install() }
        if !wanted, port != nil { remove() }
    }

    private func install() {
        let types: [CGEventType] = [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << CGEventMask($1.rawValue)) }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: mask, callback: clickTapCallback, userInfo: nil) else {
            Log.add(.tap, "could not create the click tap")
            return
        }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        self.port = port
        self.source = source
        Log.add(.tap, "click tap installed")
    }

    private func remove() {
        if let port { CGEvent.tapEnable(tap: port, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        port = nil
        source = nil
        Log.add(.tap, "click tap removed")
    }

    fileprivate func reenable() {
        if let port { CGEvent.tapEnable(tap: port, enable: true) }
        Log.add(.tap, "click tap re-enabled after the system paused it")
    }
}

private func clickTapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
                              userInfo: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    switch type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
        ClickTap.shared.reenable()
    case .leftMouseDown, .rightMouseDown:
        if MultitouchBridge.shared.mouseDown(button: type == .leftMouseDown ? 0 : 1) { return nil }
    case .leftMouseUp, .rightMouseUp:
        if MultitouchBridge.shared.mouseUp(button: type == .leftMouseUp ? 0 : 1) { return nil }
    default:
        break
    }
    return Unmanaged.passUnretained(event)
}
