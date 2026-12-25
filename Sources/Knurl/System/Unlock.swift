import AppKit
import IOKit.pwr_mgt
import KnurlCore
import OpenDirectory
import Security

/// The login session, as far as Knurl needs to know about it.
enum Session {
    /// Whether the Mac is locked. macOS says so in two places, and either is believed: actions are held back
    /// on the word of one. False when neither can be read: nothing is ever typed on a guess, and no action is
    /// held back on one either.
    static var isLocked: Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        if (session?["CGSSessionScreenIsLocked"] as? NSNumber)?.boolValue == true { return true }
        let root = IORegistryGetRootEntry(kIOMainPortDefault)
        defer { IOObjectRelease(root) }
        let console = IORegistryEntryCreateCFProperty(root, "IOConsoleLocked" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        return (console as? NSNumber)?.boolValue == true
    }

    /// Whether this user's session is the one on the screen. With fast user switching it may not be, and then
    /// whatever Knurl typed would be for someone else to receive. False when it cannot be told.
    static var isOnScreen: Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return (session?["kCGSSessionOnConsoleKey"] as? NSNumber)?.boolValue == true
    }

    private static func isLockScreen(_ app: NSRunningApplication?) -> Bool {
        LockScreen.isReal(identifier: app?.bundleIdentifier, executable: app?.executableURL?.path)
    }

    /// The process that draws the lock screen and takes the password: macOS's own, told by where it is kept as
    /// well as by its name. An app that only calls itself the lock screen is passed over.
    static var lockScreenProcess: pid_t? {
        NSRunningApplication.runningApplications(withBundleIdentifier: LockScreen.identifier).first(where: isLockScreen)?.processIdentifier
    }

    /// Whether keys from a keyboard would go to the lock screen right now. For a moment after the Mac locks
    /// they still go to the app that was in front.
    static var lockScreenIsInFront: Bool {
        isLockScreen(NSWorkspace.shared.frontmostApplication)
    }

    private static var activity = IOPMAssertionID(0)

    /// Wakes the display and ends a screen saver, as touching a key would. macOS takes it as word that somebody
    /// is at the Mac, and keeps that word until `rest` takes it back or the display's own time to sleep has passed.
    static func wake() {
        IOPMAssertionDeclareUserActivity("Knurl unlock" as CFString, kIOPMUserActiveLocal, &activity)
    }

    /// Takes back the word that somebody is at the Mac. A lock screen that Knurl lit and could not open is then
    /// left to go dark by itself, and a display that is set never to sleep is not held for as long as Knurl runs.
    static func rest() {
        guard activity != 0 else { return }
        IOPMAssertionRelease(activity)
        activity = 0
    }

    /// Whether the display is dark. One that is swallows the keys sent to it.
    static var displayIsAsleep: Bool { CGDisplayIsAsleep(CGMainDisplayID()) != 0 }

    /// Seconds on a clock that runs on while the Mac sleeps. The one `ProcessInfo.systemUptime` reads stands still.
    static var clock: Double { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9 }

    /// How long the Mac has been asleep in all since it was started, in seconds: how far the two clocks are apart.
    static var timeAsleep: Double { clock - Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e9 }
}

/// The login password, kept in the user's keychain so that a triple tap can type it at the lock screen.
/// The keychain ties the item to the copy of the app that saved it: no other app, and no later build of
/// this one, reads it without the user being asked. Any build can remove it and save a new one.
enum LoginPassword {
    // A copy run outside an app bundle gets a name of its own: it must not find, and so remove, the real app's item.
    fileprivate static let service = (Bundle.main.bundleIdentifier ?? "com.shameer.knurl.unbundled") + ".unlock"

    private static func query(_ service: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: NSUserName()]
    }

    /// Whether one is saved. This does not read it.
    static func isSaved(in service: String = service) -> Bool {
        SecItemCopyMatching(query(service) as CFDictionary, nil) == errSecSuccess
    }

    /// False if the keychain would not take it.
    @discardableResult
    static func save(_ password: String, in service: String = service) -> Bool {
        forget(in: service)
        var item = query(service)
        item[kSecValueData] = Data(password.utf8)
        item[kSecAttrLabel] = "Knurl (unlock with a triple tap)"
        let status = SecItemAdd(item as CFDictionary, nil)
        if status != errSecSuccess { Log.add(.app, "the keychain would not keep the password: \(status)") }
        return status == errSecSuccess
    }

    /// Removes it, whichever build saved it. Never with a question: this also runs when Knurl opens, where a
    /// dialog about the keychain would come from nowhere. What a locked keychain keeps is tried again next time.
    static func forget(in service: String = service) {
        let keychain = Legacy.self as any SilentKeychain.Type
        keychain.withoutAsking {
            let status = SecItemDelete(query(service) as CFDictionary)
            guard status != errSecSuccess, status != errSecItemNotFound else { return }
            // An item that an earlier build saved is not this build's to delete by asking for it: macOS answers
            // errSecInvalidOwnerEdit, as measured with a made-up item. Deleting it by reference is allowed.
            guard let item = reference(to: service) else { return }
            let removed = keychain.delete(item)
            if removed != errSecSuccess { Log.add(.app, "the keychain would not remove the password: \(removed) after \(status)") }
        }
    }

    /// The item itself, and not the password in it.
    private static func reference(to service: String) -> CFTypeRef? {
        var item = query(service)
        item[kSecReturnRef] = true
        item[kSecMatchLimit] = kSecMatchLimitOne
        var found: CFTypeRef?
        return SecItemCopyMatching(item as CFDictionary, &found) == errSecSuccess ? found : nil
    }

    /// nil if there is none, or if the keychain would first have to ask the user. It is never allowed to ask:
    /// at the lock screen nobody could see the question, and the app would wait on it for ever.
    static func read(from service: String = service) -> String? { ask(for: service).password }

    private static func ask(for service: String) -> (status: OSStatus, password: String?) {
        (Legacy.self as any SilentKeychain.Type).withoutAsking {
            var item = query(service)
            item[kSecReturnData] = true
            item[kSecMatchLimit] = kSecMatchLimitOne
            var result: CFTypeRef?
            let status = SecItemCopyMatching(item as CFDictionary, &result)
            guard status == errSecSuccess, let data = result as? Data else {
                if status != errSecItemNotFound { Log.add(.app, "the keychain would not give the password: \(status)") }
                return (status, nil)
            }
            return (status, String(data: data, encoding: .utf8))
        }
    }

    /// Removes a password that another copy of Knurl saved, which this one can never read. True once it is gone.
    /// Whatever else keeps a password from being read leaves it where it is: `SavedPassword` has the rule.
    static func removeUnreadable(in service: String = service) -> Bool {
        // The keychain is asked whether it is unlocked on both sides of the read. One that was locked in between
        // refused a password that may well be this copy's own.
        guard isUnlocked(service) == true,
              SavedPassword.isAnotherCopys(status: ask(for: service).status, keychainUnlocked: isUnlocked(service)) else { return false }
        forget(in: service)
        return !isSaved(in: service)
    }

    /// What keeps this copy of Knurl from reading the password, for Settings to say. nil if nothing does.
    static func obstacle(in service: String = service) -> SavedPassword.Obstacle? {
        // Asked on both sides of the read here as well: whoever is told to enter the password again throws this one away.
        let before = isUnlocked(service), answer = ask(for: service), after = isUnlocked(service)
        guard answer.password == nil else { return nil }
        return SavedPassword.obstacle(status: answer.status, keychainUnlocked: before == after ? after : nil)
    }

    /// Whether the keychain that holds the password is unlocked. nil if there is none, or if it does not say.
    private static func isUnlocked(_ service: String) -> Bool? {
        let keychain = Legacy.self as any SilentKeychain.Type
        return keychain.withoutAsking { reference(to: service).flatMap(keychain.isUnlocked) }
    }
}

/// Checking the password as it is typed into Settings. A slip there used to show only at the lock screen,
/// as a wrong password typed twice: seen on 23 December 2026, two tries, four refusals.
extension LoginPassword {
    /// What this Mac says about a password.
    enum Verdict { case right, wrong, unchecked }
    /// What became of a password typed into Settings.
    enum Kept { case kept, wrong, refused }

    /// The user's record in this Mac's own directory, which is where the lock screen looks too. Only the local
    /// directory is opened, so nothing is ever asked over the network.
    private static func record(of user: String) -> ODRecord? {
        guard let node = try? ODNode(session: ODSession.default(), type: ODNodeType(kODNodeTypeLocalNodes)) else { return nil }
        return try? node.record(withRecordType: kODRecordTypeUsers, name: user, attributes: nil)
    }

    /// Whether there is a record to check a password against. An account that lives only on a server has none.
    static func canCheck(for user: String = NSUserName()) -> Bool {
        record(of: user) != nil
    }

    /// Asks this Mac whether `password` is the user's. It takes a moment, and longer for a wrong one, so not on
    /// the main thread. Whatever the Mac's reason for refusing a password, the lock screen would refuse it too,
    /// so every refusal counts as wrong. A wrong one is a failed attempt in the Mac's own count, once.
    static func check(_ password: String, for user: String = NSUserName()) -> Verdict {
        guard let record = record(of: user) else {
            Log.add(.action, "unlock: this Mac has no record to check the password against")
            return .unchecked
        }
        do {
            try record.verifyPassword(password)
            Log.add(.action, "unlock: this Mac accepted the password typed into Settings")
            return .right
        } catch {
            Log.add(.action, "unlock: this Mac did not accept the password typed into Settings (\((error as NSError).code)); it is not saved")
            return .wrong
        }
    }

    /// Saves a password unless this Mac called it wrong. One that could not be checked is saved as typed.
    static func keep(_ password: String, judged verdict: Verdict, savedBy save: (String) -> Bool) -> Kept {
        guard verdict != .wrong else { return .wrong }
        return save(password) ? .kept : .refused
    }
}

// The only switch for "do not put up a dialog" that the login keychain obeys is from the older keychain calls,
// which the compiler flags. Reaching it through a protocol keeps that one flag out of every build's output.
private protocol SilentKeychain {
    static func withoutAsking<T>(_ body: () -> T) -> T
    static func delete(_ item: CFTypeRef) -> OSStatus
    /// Whether the keychain that holds `item` is unlocked. nil if it does not say.
    static func isUnlocked(around item: CFTypeRef) -> Bool?
}

private enum Legacy: SilentKeychain {
    @available(macOS, deprecated: 10.10)
    static func withoutAsking<T>(_ body: () -> T) -> T {
        var was = DarwinBoolean(true)
        SecKeychainGetUserInteractionAllowed(&was)
        SecKeychainSetUserInteractionAllowed(false)
        defer { SecKeychainSetUserInteractionAllowed(was.boolValue) }
        return body()
    }

    @available(macOS, deprecated: 10.10)
    static func delete(_ item: CFTypeRef) -> OSStatus {
        guard CFGetTypeID(item) == SecKeychainItemGetTypeID() else { return errSecParam }
        return SecKeychainItemDelete(item as! SecKeychainItem)
    }

    @available(macOS, deprecated: 10.10)
    static func isUnlocked(around item: CFTypeRef) -> Bool? {
        var keychain: SecKeychain?, status = SecKeychainStatus()
        guard CFGetTypeID(item) == SecKeychainItemGetTypeID(),
              SecKeychainItemCopyKeychain(item as! SecKeychainItem, &keychain) == errSecSuccess, let keychain,
              SecKeychainGetStatus(keychain, &status) == errSecSuccess else { return nil }
        return status & kSecUnlockStateStatus != 0
    }
}

/// Types the login password at the lock screen when the case is tapped three times. Main thread only.
///
/// What keeps the password out of the wrong place: the keys go straight to the lock screen's own process, where
/// no other app can receive them. Only if that leaves the Mac locked are they sent as a keyboard would send them,
/// and that way is never taken first. Every key goes out only while the Mac is locked and this user's session has
/// the screen, and a keyboard's keys only while the lock screen is in front as well. The Return that hands the
/// password in follows a moment later, once all of that has been asked again.
/// What keeps a wrong password from being typed over and over: after a try that left the Mac locked, nothing
/// more is typed until the Mac has been seen unlocked. Quitting Knurl does not forget that.
final class Unlocker: ObservableObject {
    static let shared = Unlocker()

    /// How the keys reach the lock screen, in the order tried.
    enum Route: String, CaseIterable {
        case lockScreen, keyboard
    }

    private static let failedKey = "unlockLastFailed", spentKey = "unlockSpent", removedKey = "unlockPasswordRemoved"
    /// How long the lock screen gets to let the user in before a try counts as failed, in seconds. Too short, and
    /// a slow Mac is sent the password a second time while it is still checking the first. A dark display gets as
    /// long to light up.
    private static let patience = 3.0
    /// Between the password and its Return, in seconds: long enough for macOS to say what is in front now.
    private static let pause = 0.15
    /// How long the lock screen takes to come up, in seconds, once the Mac is locked or its display lights up.
    private static let comingUp = 1.5

    private let defaults: UserDefaults
    /// The last try left the Mac locked. Settings says so, since nobody saw it happen.
    @Published private(set) var lastFailed: Bool
    /// Knurl removed a password that it could not read, and switched unlocking off. Settings says so until
    /// unlocking is switched on again.
    @Published private(set) var removedPassword: Bool {
        didSet { defaults.set(removedPassword, forKey: Self.removedKey) }
    }
    /// A try left the Mac locked, and it has not been seen unlocked since. Nothing is typed meanwhile.
    @Published private(set) var isSpent: Bool {
        didSet { defaults.set(isSpent, forKey: Self.spentKey) }
    }
    /// A try is in hand. When it is over, whichever way it ends, the display is macOS's own again.
    private var busy = false {
        didSet { if !busy { Session.rest() } }
    }
    /// How long the Mac had been asleep in all when the try in hand began.
    private var asleepBefore = 0.0
    /// The Mac has slept since the try in hand began. Such a try is over: every wait in it runs on a clock that
    /// stands still in a sleep, and whoever wakes the Mac hours later is not who tapped.
    private var hasSlept: Bool { Session.timeAsleep - asleepBefore > 0.5 }
    private var lockedAt = -Double.infinity
    private var observers: [NSObjectProtocol] = []

    private var now: Double { ProcessInfo.processInfo.systemUptime }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        lastFailed = defaults.bool(forKey: Self.failedKey)
        isSpent = defaults.bool(forKey: Self.spentKey)
        removedPassword = defaults.bool(forKey: Self.removedKey)
    }

    /// Starts watching the lock screen come and go. Call once at launch.
    func watch() {
        guard observers.isEmpty else { return }
        // Someone may have unlocked the Mac by hand while Knurl was closed.
        if !Session.isLocked { seenUnlocked() }
        let center = DistributedNotificationCenter.default()
        observers.append(center.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            self?.lockedAt = ProcessInfo.processInfo.systemUptime
        })
        observers.append(center.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            self?.seenUnlocked()
        })
    }

    /// The Mac is unlocked, whoever did it. The next time it is locked, a tap may try again.
    func seenUnlocked() {
        if isSpent { isSpent = false }
    }

    /// A new password was given, or the feature was switched off: what happened before no longer says anything.
    func startOver() {
        seenUnlocked()
        note(failed: false)
    }

    /// Removes the saved password if another copy of Knurl saved it, and switches unlocking off with it, since this
    /// copy has nothing to type then. Called when Knurl opens and when three taps find no password that can be read.
    func removeUnreadable(in service: String = LoginPassword.service, of store: SettingsStore = .shared) {
        #if DEBUG
        // `--spare` runs this copy beside one that must not be touched, and the password may be that one's.
        if CommandLine.arguments.contains("--spare") { return }
        #endif
        guard store.settings.palmUnlock, LoginPassword.removeUnreadable(in: service) else { return }
        store.settings.palmUnlock = false
        removedPassword = true
        Log.add(.action, "unlock: removed a saved password that this copy of Knurl cannot read, and switched unlocking off")
    }

    /// Unlocking is on, so there is a password again, and nothing left to say about the one that was removed.
    func switchedOn() {
        if removedPassword { removedPassword = false }
    }

    /// A try is over and the Mac is still locked. If anything was typed, that was the one try for this lock.
    func leftLocked(typed: Bool) {
        busy = false
        if typed { isSpent = true }
        note(failed: true)
        Log.add(.action, "unlock: the Mac is still locked" + (typed ? "; nothing more is typed until it has been unlocked" : ""))
    }

    /// - Parameter dark: the display has been said to be asleep. It is asked as well. A dark display is woken,
    ///   and nothing is typed until it is lit.
    func unlock(dark: Bool = false) {
        guard !busy, Session.isLocked else {
            Log.add(.action, busy ? "unlock: still at the last try" : "unlock: the Mac is not locked")
            return
        }
        guard !isSpent else {
            Log.add(.action, "unlock: not typing again until the Mac has been unlocked by hand")
            return
        }
        guard Session.isOnScreen else {
            Log.add(.action, "unlock: another user has the screen")
            return
        }
        guard AXIsProcessTrusted() else {
            // Not noted as a failed try. Settings asks for the access for as long as it is missing, and once it is
            // granted the note would blame a password that was never typed.
            Log.add(.action, "unlock: needs Accessibility access")
            return
        }
        guard let password = LoginPassword.read(), !password.isEmpty else {
            // Not noted as a failed try. Settings names what is in the way for as long as it is there, and once a
            // locked keychain is open again the note would blame a password that was never typed.
            Log.add(.action, "unlock: no password that this copy of Knurl can read")
            return removeUnreadable()
        }
        busy = true
        asleepBefore = Session.timeAsleep
        let dark = dark || Session.displayIsAsleep
        Session.wake()
        guard dark else {
            // The lock screen takes a moment to come up.
            let wait = max(0.6, Self.comingUp - (now - lockedAt))
            Log.add(.action, String(format: "unlock: this copy may type and has the password; typing in %.1f s", wait))
            return start(password, in: wait)
        }
        Log.add(.action, "unlock: this copy may type and has the password; waking the display first")
        onceLit(since: now) { [self] in start(password, in: Self.comingUp) }
    }

    private func start(_ password: String, in wait: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [self] in
            attempt(password, by: Route.allCases, typedAny: false)
        }
    }

    /// A display that was dark swallows the first keys, so none are sent before it is lit. If it stays dark,
    /// nothing is typed. Such a try spends nothing and is not held against the password: nobody may have been there.
    /// - Parameter asked: when the display was asked to wake.
    private func onceLit(since asked: Double, then go: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [self] in
            if hasSlept {
                Log.add(.action, "unlock: the Mac has slept since the taps, so nothing is typed")
                busy = false
            } else if !Session.displayIsAsleep {
                Log.add(.action, String(format: "unlock: the display lit up after %.1f s; typing in %.1f s", now - asked, Self.comingUp))
                go()
            } else if now - asked < Self.patience {
                onceLit(since: asked, then: go)
            } else {
                Log.add(.action, "unlock: the display stayed dark, so nothing was typed")
                busy = false
            }
        }
    }

    private func attempt(_ password: String, by routes: [Route], typedAny: Bool) {
        guard Session.isLocked else {
            Log.add(.action, "unlock: unlocked some other way in the meantime")
            busy = false
            return
        }
        // A dark display swallows keys, and what is left of a password is a wrong one.
        guard !hasSlept, !Session.displayIsAsleep else {
            Log.add(.action, "unlock: the " + (hasSlept ? "Mac has slept since the taps" : "display is dark again") + ", so nothing more is typed")
            if typedAny { leftLocked(typed: true) } else { busy = false }
            return
        }
        guard let route = routes.first else { return leftLocked(typed: typedAny) }
        var sent = 0
        // One event carries twenty characters at most. The space bar is only what carries them.
        let whole = password.typingChunks(atMost: 20).allSatisfy { Self.press(49, $0, by: route, sent: &sent) }
        guard whole else {
            guard sent == 0 else { return cutShort() }
            let inFront = route == .keyboard ? "; in front: \(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nothing")" : ""
            Log.add(.action, "unlock: no way in by the \(route.rawValue)" + inFront)
            return attempt(password, by: Array(routes.dropFirst()), typedAny: typedAny)
        }
        // The Return goes separately, after the run loop has turned: only then does macOS say afresh what is in
        // front. A password that went astray after all is then at least not handed in.
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.pause) { [self] in
            var returned = 0
            guard !hasSlept, Self.press(36 /* Return */, by: route, sent: &returned) else { return cutShort() }
            Log.add(.action, "unlock: typed by way of the \(route.rawValue)")
            settle(after: route, password, then: Array(routes.dropFirst()), by: now + Self.patience)
        }
    }

    /// The typing stopped part of the way. If the Mac is no longer locked, someone got in another way and nothing
    /// is owed. If it is, part of a password sits in the field, and anything typed after it would be a wrong
    /// password of Knurl's own making: the try ends here.
    private func cutShort() {
        if Session.isLocked { leftLocked(typed: true) } else { busy = false }
    }

    /// Waits for the lock screen to let the user in, and takes the next way if it does not.
    private func settle(after route: Route, _ password: String, then rest: [Route], by deadline: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [self] in
            if !Session.isLocked {
                busy = false
                note(failed: false)
                Log.add(.action, "unlock: unlocked by way of the \(route.rawValue)")
            } else if now < deadline {
                settle(after: route, password, then: rest, by: deadline)
            } else {
                attempt(password, by: rest, typedAny: true)
            }
        }
    }

    private func note(failed: Bool) {
        guard failed != lastFailed else { return }
        lastFailed = failed
        defaults.set(failed, forKey: Self.failedKey)
    }

    /// Sends one key, down and up, carrying `characters` if it has any. False, with nothing more sent, once the
    /// Mac is no longer locked, another user has the screen, or a keyboard's keys would land in an app.
    private static func press(_ key: CGKeyCode, _ characters: [UniChar] = [], by route: Route, sent: inout Int) -> Bool {
        let lockScreen = Session.lockScreenProcess
        if route == .lockScreen, lockScreen == nil { return false }
        let source = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            guard Session.isLocked, Session.isOnScreen, route == .lockScreen || Session.lockScreenIsInFront,
                  let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else { return false }
            event.flags = []
            if down, !characters.isEmpty { event.keyboardSetUnicodeString(stringLength: characters.count, unicodeString: characters) }
            if route == .lockScreen, let lockScreen { event.postToPid(lockScreen) } else { event.post(tap: .cghidEventTap) }
            sent += 1
        }
        return true
    }
}
