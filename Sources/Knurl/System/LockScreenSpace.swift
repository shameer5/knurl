import AppKit

/// Apple's private SkyLight framework, the window server's side of every app: the only way to a space of one's own.
private enum SkyLight {
    private static let library = DynamicLibrary("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight")

    static let connection: (@convention(c) () -> Int32)? = library.symbol("SLSMainConnectionID")
    static let create: (@convention(c) (Int32, Int32, CFDictionary?) -> UInt64)? = library.symbol("SLSSpaceCreate")
    static let setLevel: (@convention(c) (Int32, UInt64, Int32) -> Int32)? = library.symbol("SLSSpaceSetAbsoluteLevel")
    static let level: (@convention(c) (Int32, UInt64) -> Int32)? = library.symbol("SLSSpaceGetAbsoluteLevel")
    static let add: (@convention(c) (Int32, UInt64, CFArray, Int32) -> Int32)? = library.symbol("SLSSpaceAddWindowsAndRemoveFromSpaces")
    static let spaces: (@convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?)? = library.symbol("SLSCopySpacesForWindows")
    static let show: (@convention(c) (Int32, CFArray) -> Int32)? = library.symbol("SLSShowSpaces")
    static let hide: (@convention(c) (Int32, CFArray) -> Int32)? = library.symbol("SLSHideSpaces")
}

/// A space of Knurl's own in front of the lock screen, with one window in it. Main thread only.
///
/// macOS stacks its spaces by their absolute level, and a window's own level only counts among the windows of one
/// space. The desktop and full-screen apps are at 0 and the lock screen is at 300, so no window on the desktop gets in
/// front of it, not even one at the highest window level. This space is at 400, the level macOS names for the
/// notifications that show at the lock screen. Read at a lock screen of macOS 26.5.2, on a MacBook Air (13-inch, M4).
/// An app like Knurl is refused any level from 750 up.
///
/// Most of these calls only leave word with the window server, and what they return says nothing about what became
/// of it. So the space's level and the window's place in it are read back. Whether it is on the screen can only be read
/// a moment later, which the developer build does for the overlay journal. macOS removes the space when Knurl ends,
/// however it ends.
final class LockScreenSpace {
    let window: NSWindow
    let id: UInt64
    /// What the last two calls to bring the window in front returned. For the journal, and not believed.
    private(set) var returned: (add: Int32, show: Int32) = (0, 0)
    private let connection: Int32
    private let limit: Double
    /// Showing, hiding and the limit take turns here.
    private let queue = DispatchQueue(label: "knurl.lock-screen-space", qos: .userInteractive)
    private let end: DispatchSourceTimer

    /// nil if this macOS lacks one of the calls, or will not have such a space.
    ///
    /// `limit` is how many seconds the window stays in front if nobody shows it again. Five is a choice of feel: a
    /// label stays for a second and a half, and a meter is shown again with every change of level, so only one that
    /// was forgotten, or whose finger lies still, reaches it.
    init?(holding window: NSWindow, level: Int32 = 400, limit: Double = 5) {
        guard let connection = SkyLight.connection?(), let create = SkyLight.create, let setLevel = SkyLight.setLevel,
              let readLevel = SkyLight.level, SkyLight.add != nil, SkyLight.spaces != nil, SkyLight.show != nil, SkyLight.hide != nil else {
            Log.add(.system, "lock screen overlay: stays behind the lock screen, this macOS lacks one of SkyLight's calls")
            return nil
        }
        // 1 says that the space is the caller's own. An app is refused any other kind.
        let id = create(connection, 1, nil)
        let answer = setLevel(connection, id, level)
        let reached = readLevel(connection, id)
        Log.add(.system, "lock screen overlay: SLSSpaceCreate gave \(id), SLSSpaceSetAbsoluteLevel \(level) returned \(answer), the level reads \(reached)")
        guard id != 0, reached == level else {
            Log.add(.system, "lock screen overlay: stays behind the lock screen, macOS would not have a space at level \(level)")
            return nil
        }
        (self.window, self.id, self.connection, self.limit) = (window, id, connection, limit)
        // Not on the main thread: one that hangs must not leave a window standing in front of a lock screen. Made only
        // now, because a timer that is dropped before it was started takes the app down with it.
        end = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        end.setEventHandler { [connection] in
            _ = SkyLight.hide?(connection, [id] as CFArray)
            Log.add(.system, String(format: "lock screen overlay: taken away, not shown again for %.1f s", limit))
        }
        end.resume()
    }

    /// The space's absolute level, as macOS has it.
    var level: Int32 { SkyLight.level?(connection, id) ?? 0 }

    /// The spaces a window is in, as macOS has it: those of the desktop and any of an app's own.
    func spaces(of window: NSWindow) -> [UInt64] {
        // 15 asks for every kind of space. 7, which is often seen, leaves out an app's own.
        let found = SkyLight.spaces?(connection, 15, [window.windowNumber] as CFArray)?.takeRetainedValue() as? [NSNumber]
        return (found ?? []).map(\.uint64Value).sorted()
    }

    /// Brings the window in front of the lock screen, and starts the limit anew. False if macOS did not put it there.
    ///
    /// All of it is said each time, also for a window that is there already: macOS may have dropped it since.
    func show() -> Bool {
        // 7 takes it out of every other space.
        returned.add = SkyLight.add?(connection, id, [window.windowNumber] as CFArray, 7) ?? -1
        window.orderFrontRegardless()
        guard spaces(of: window) == [id] else {
            Log.add(.system, "lock screen overlay: stays behind the lock screen, macOS has the window in \(spaces(of: window)) and not in \(id)")
            takeDown()
            return false
        }
        queue.sync {
            returned.show = SkyLight.show?(connection, [id] as CFArray) ?? -1
            end.schedule(deadline: .now() + limit)
        }
        return true
    }

    /// Hiding the space takes the window off the screen at once. Ordering it out alone would take a moment.
    func takeDown() {
        queue.sync {
            _ = SkyLight.hide?(connection, [id] as CFArray)
            end.schedule(deadline: .distantFuture)
        }
        window.orderOut(nil)
    }
}
