import AppKit
import CoreAudio
import KnurlCore

/// Asks media players where they are in their track and sends them somewhere else in it, with Apple events: what
/// AppleScript uses, and the one public way to another app's playhead. `Player` in KnurlCore says which players and
/// which of their properties, and nothing here can ask for any other.
///
/// Every event goes to a process that is running, by its number, because one addressed by an app's name would open
/// that app. And no slide ever puts macOS's question on the screen: a player that was never connected refuses.
/// Only `connect` asks, when the user presses the button for it.
enum Players {
    /// Where the waiting is done. A player that takes its time holds up neither the trackpad nor the overlay.
    static let queue = DispatchQueue(label: "knurl.players", qos: .userInteractive)

    // MARK: Finding them

    /// The players that are on this Mac, in the table's order.
    static var installed: [Player] { Player.all.filter { Apps.url(of: $0.id) != nil } }

    /// The process of a player that is running. The self-test puts itself here, so that every event goes to it.
    static var process: (Player) -> pid_t? = { player in
        NSRunningApplication.runningApplications(withBundleIdentifier: player.id).first { !$0.isTerminated }?.processIdentifier
    }

    /// The app in front. The self-test says which one it is.
    static var front: () -> String? = { NSWorkspace.shared.frontmostApplication?.bundleIdentifier }

    /// What there is to choose from. The self-test puts a scene of its own here.
    static var look: (_ pinned: String?, _ front: String?) -> ScrubScene = { pinned, front in
        let running = Player.all.compactMap { player in process(player).map { (player.id, $0) } }
        let heard = soundMakers
        // A pinned player that has left this Mac since pins nothing.
        let pinned = pinned.flatMap { id in running.contains { $0.0 == id } || Apps.url(of: id) != nil ? id : nil }
        return ScrubScene(pinned: pinned, front: front, running: Set(running.map(\.0)),
                          sounding: Set(running.filter { heard.contains($0.1) }.map(\.0)))
    }

    /// For the seek keys: whether a video that was moved a moment ago is there still. Only on `queue`.
    static var video = VideoMemory()
    /// For the seek bar of a page: the ones that were no use. Only on `queue`.
    static var bars = BarMemory()

    /// Which player a slide moves and where it is, and when that was. Waits for the players: only on `queue`.
    /// `pressable` are the apps whose seek keys may be pressed. No other is looked at for a video.
    static func choose(pinned: String?, front: String?, pressable: Set<String> = []) -> (choice: ScrubChoice, asOf: Double) {
        var asOf = 0.0, scene = look(pinned, front)
        scene.pressable = pressable
        if scene.pinned == nil, let keys = scene.keysInFront {
            if let process = SeekKeys.keyboard.process(of: keys) {
                scene.showsVideo = video.plays(holds: SeekKeys.keyboard.showsVideo(keys, in: process), in: process, at: ProcessInfo.processInfo.systemUptime)
            } else {
                // Another app has come to the front since the slide began.
                scene.pressable = []
            }
        }
        let choice = scene.choose { player in
            let (answer, time) = ask(player)
            asOf = time
            return answer
        }
        return (choice, asOf)
    }

    /// The processes that are making sound, and the processes that started them: browsers and Spotify play through
    /// a helper. CoreAudio says it without asking the user anything. Apple does not write from which macOS on, so
    /// it is looked for each time; without it no player counts as making sound, and they are asked in the table's order.
    private static var soundMakers: Set<pid_t> {
        func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
            AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        }
        func read<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ initial: T) -> T? {
            var address = address(selector), value = initial, size = UInt32(MemoryLayout<T>.size)
            let status = withUnsafeMutableBytes(of: &value) { AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0.baseAddress!) }
            return status == noErr ? value : nil
        }
        let system = AudioObjectID(kAudioObjectSystemObject)
        var list = address(kAudioHardwarePropertyProcessObjectList), size: UInt32 = 0
        guard AudioObjectHasProperty(system, &list), AudioObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr else { return [] }
        var processes = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &list, 0, nil, &size, &processes) == noErr else { return [] }
        return processes.prefix(Int(size) / MemoryLayout<AudioObjectID>.size).reduce(into: []) { makers, process in
            guard read(process, kAudioProcessPropertyIsRunningOutput, UInt32(0)) ?? 0 != 0,
                  let pid = read(process, kAudioProcessPropertyPID, pid_t(0)) else { return }
            makers.insert(pid)
            var info = proc_bsdinfo()
            let known = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, Int32(MemoryLayout<proc_bsdinfo>.size))
            if known > 0, info.pbi_ppid > 1 { makers.insert(pid_t(info.pbi_ppid)) }
        }
    }

    // MARK: Asking and telling

    /// How long a player gets to say where it is, and to go where it is sent, in seconds. Choices of feel: a slide
    /// that starts half a second late feels broken, and a player that fetches its music may need longer to jump.
    private static let toAnswer = 0.5, toMove = 2.0

    /// Where a player is and when that was. Three questions at most: the length, the position, whether it plays.
    static func ask(_ player: Player) -> (answer: PlayerAnswer, asOf: Double) {
        func now() -> Double { ProcessInfo.processInfo.systemUptime }
        guard let pid = process(player) else { return (.silent, now()) }
        var position = 0.0, length = 0.0, isPlaying = false, asOf = 0.0
        do {
            length = try number(send(get(player.length), to: pid, waiting: toAnswer))
            let asked = now()
            position = try number(send(get(player.position), to: pid, waiting: toAnswer))
            asOf = (asked + now()) / 2
            isPlaying = try saysPlaying(send(get(player.playing), to: pid, waiting: toAnswer), as: player.playing.kind)
        } catch {
            return ((error as? Failure ?? .gone).answer, now())
        }
        let reading = PlayerReading(position: position, length: length, isPlaying: isPlaying,
                                    mayBeMilliseconds: player.lengthMayBeMilliseconds)
        return (reading.map(PlayerAnswer.reading) ?? .nothingLoaded, asOf)
    }

    /// Sends a player to a place in its track, in seconds. False when there is no going on: it has quit, the track is
    /// gone, or Knurl may not control it any more. One that only takes its time is still there.
    static func move(_ player: Player, to place: Double) -> Bool {
        guard let pid = process(player) else { return false }
        do {
            _ = try send(set(player.position, to: place), to: pid, waiting: toMove)
            return true
        } catch {
            return error as? Failure == .late
        }
    }

    /// What becomes of a player's track in the middle of a slide.
    enum Track {
        case same(isPlaying: Bool)
        /// It is at another one or at none, has quit, or may not be controlled any more.
        case gone
        /// It did not say: it hangs, or is between two tracks.
        case unsaid
    }

    /// Whether a player is still at the track that it was read in, and whether it plays. The track last, so that as
    /// little time as can be lies between that answer and an order. Waits for the player: only on `queue`.
    static func track(of player: Player, readAs reading: PlayerReading) -> Track {
        guard let pid = process(player) else { return .gone }
        do {
            let isPlaying = try saysPlaying(send(get(player.playing), to: pid, waiting: toAnswer), as: player.playing.kind)
            let length = try number(send(get(player.length), to: pid, waiting: toAnswer))
            return reading.isOfAnotherTrack(length, mayBeMilliseconds: player.lengthMayBeMilliseconds) ? .gone : .same(isPlaying: isPlaying)
        } catch {
            return error as? Failure == .notAllowed ? .gone : .unsaid
        }
    }

    enum Failure: Error, Equatable {
        case notAllowed, late, gone
        /// The player answered that it has no such thing: no track, no document.
        case nothingThere

        fileprivate var answer: PlayerAnswer {
            switch self {
            case .notAllowed: .notAllowed
            case .late, .gone: .silent
            case .nothingThere: .nothingLoaded
            }
        }

        init(_ status: OSStatus) {
            switch Int(status) {
            case errAEEventNotPermitted, errAEEventWouldRequireUserConsent: self = .notAllowed
            case errAETimeout: self = .late
            default: self = .gone
            }
        }
    }

    /// How every event is sent. With the last flag one that would make macOS ask the user comes back refused instead.
    static let mode = AESendMode(kAEWaitReply | kAENeverInteract | kAEDoNotPromptForUserConsent)

    static func send(_ event: NSAppleEventDescriptor, to pid: pid_t, waiting seconds: Double) throws -> NSAppleEventDescriptor? {
        event.setAttribute(NSAppleEventDescriptor(processIdentifier: pid), forKeyword: AEKeyword(keyAddressAttr))
        var reply = AppleEvent()
        // Apple's header calls this one safe on any thread. It counts in sixtieths of a second.
        let status = withExtendedLifetime(event) { event.aeDesc.map { AESendMessage($0, &reply, mode, Int(seconds * 60)) } }
        guard status == noErr else { throw Failure(status ?? OSStatus(procNotFound)) }
        let answer = NSAppleEventDescriptor(aeDescNoCopy: &reply)
        if let error = answer.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber))?.int32Value, error != 0 {
            let failure = Failure(error)
            throw failure == .gone ? .nothingThere : failure
        }
        return answer.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))
    }

    private static func number(_ answer: NSAppleEventDescriptor?) throws -> Double {
        // Players answer "missing value" when nothing is loaded, and that is no number.
        guard let number = answer?.coerce(toDescriptorType: DescType(typeIEEE64BitFloatingPoint)) else { throw Failure.nothingThere }
        return number.doubleValue
    }

    private static func saysPlaying(_ answer: NSAppleEventDescriptor?, as kind: Player.Property.Kind) throws -> Bool {
        guard let answer else { throw Failure.nothingThere }
        return kind == .state ? answer.enumCodeValue == FourCharCode(letters: Player.playingState) : answer.booleanValue
    }

    // MARK: The events

    /// "get player position", "get duration of current track", "get current time of document 1".
    static func get(_ property: Player.Property) -> NSAppleEventDescriptor {
        event(AEEventID(kAEGetData), about: property)
    }

    /// "set player position to 42.5".
    static func set(_ property: Player.Property, to place: Double) -> NSAppleEventDescriptor {
        let event = event(AEEventID(kAESetData), about: property)
        let value = property.kind == .integer ? NSAppleEventDescriptor(int32: Int32(place.rounded())) : NSAppleEventDescriptor(double: place)
        event.setParam(value, forKeyword: AEKeyword(keyAEData))
        return event
    }

    private static func event(_ id: AEEventID, about property: Player.Property) -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(eventClass: AEEventClass(kAECoreSuite), eventID: id, targetDescriptor: nil,
                                           returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        let owner = switch property.owner {
        case .app: NSAppleEventDescriptor.null()
        case .currentTrack: named("pTrk", of: .null())
        case .frontDocument: object(DescType(cDocument), by: DescType(formAbsolutePosition), NSAppleEventDescriptor(int32: 1), of: .null())
        }
        event.setParam(named(property.code, of: owner), forKeyword: AEKeyword(keyDirectObject))
        return event
    }

    private static func named(_ code: String, of owner: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        object(DescType(cProperty), by: DescType(formPropertyID), NSAppleEventDescriptor(typeCode: FourCharCode(letters: code)), of: owner)
    }

    /// An object specifier: a thing of some kind, picked out of its owner by its name or its place.
    private static func object(_ kind: DescType, by form: DescType, _ key: NSAppleEventDescriptor, of owner: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode: kind), forKeyword: AEKeyword(keyAEDesiredClass))
        record.setDescriptor(NSAppleEventDescriptor(enumCode: form), forKeyword: AEKeyword(keyAEKeyForm))
        record.setDescriptor(key, forKeyword: AEKeyword(keyAEKeyData))
        record.setDescriptor(owner, forKeyword: AEKeyword(keyAEContainer))
        return record.coerce(toDescriptorType: DescType(typeObjectSpecifier)) ?? record
    }

    // MARK: Connecting

    /// Whether macOS lets Knurl control a player.
    enum Standing: Equatable {
        /// Not running, and macOS only answers for an app that runs.
        case notOpen
        case notAsked, allowed, refused

        init(_ status: OSStatus) {
            switch Int(status) {
            case Int(noErr): self = .allowed
            case errAEEventNotPermitted: self = .refused
            case procNotFound: self = .notOpen
            default: self = .notAsked
            }
        }
    }

    /// The question goes to macOS and not to the player. With `asking` off nobody sees anything of it. With it on,
    /// macOS puts its own question on the screen if it has not before, and this waits for the answer: never on the main thread.
    static func standing(with player: Player, asking: Bool = false) -> Standing {
        guard let pid = process(player) else { return .notOpen }
        let target = NSAppleEventDescriptor(processIdentifier: pid)
        return withExtendedLifetime(target) {
            target.aeDesc.map { Standing(AEDeterminePermissionToAutomateTarget($0, AEEventClass(typeWildCard), AEEventID(typeWildCard), asking)) }
        } ?? .notOpen
    }

    /// Has macOS ask whether Knurl may control a player. One that is not open is opened first, behind what is in
    /// front, since macOS cannot ask about it otherwise. Hands the answer back on the main thread.
    static func connect(_ player: Player, then done: @escaping (Standing) -> Void) {
        func ask() {
            DispatchQueue.global(qos: .userInitiated).async {
                waitUntilOpen(player)
                let answer = standing(with: player, asking: true)
                DispatchQueue.main.async { done(answer) }
            }
        }
        guard process(player) == nil, let url = Apps.url(of: player.id) else { return ask() }
        let behind = NSWorkspace.OpenConfiguration()
        behind.activates = false
        behind.addsToRecentItems = false
        NSWorkspace.shared.openApplication(at: url, configuration: behind) { _, _ in ask() }
    }

    /// An app that has only just been opened may take a moment until macOS can say anything about it. Gives up after five seconds.
    static func waitUntilOpen(_ player: Player) {
        for _ in 0..<50 {
            if standing(with: player) != .notOpen { return }
            Thread.sleep(forTimeInterval: 0.1)
        }
    }
}

/// The players on this Mac and where Knurl stands with each, for Settings. Main thread only.
final class PlayerList: ObservableObject {
    static let shared = PlayerList(Players.installed.map { Row($0) }, takingKeys: SeekKeys.installed)

    struct Row: Equatable, Identifiable {
        let player: Player
        let name: String
        /// nil until macOS has been asked.
        let standing: Players.Standing?
        var id: String { player.id }

        init(_ player: Player, standing: Players.Standing? = nil) {
            self.player = player
            self.standing = standing
            name = Apps.name(of: player.id) ?? player.id
        }
    }

    @Published private(set) var rows: [Row]
    /// The apps on this Mac that are moved with their own seek keys.
    @Published private(set) var takingKeys: [SeekKeys]
    /// The one whose Connect button was pressed, until macOS has its answer.
    @Published private(set) var connecting: String?
    private let isFixed: Bool

    /// A fixed list asks nobody anything, for previews and snapshots.
    init(_ rows: [Row], takingKeys: [SeekKeys] = [], isFixed: Bool = false) {
        self.rows = rows
        self.takingKeys = takingKeys
        self.isFixed = isFixed
    }

    /// Asks macOS again which players there are and where Knurl stands with each, which puts nothing on the screen.
    func refresh() {
        guard !isFixed else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let rows = Players.installed.map { Row($0, standing: Players.standing(with: $0)) }, takingKeys = SeekKeys.installed
            DispatchQueue.main.async {
                if rows != self.rows { self.rows = rows }
                if takingKeys != self.takingKeys { self.takingKeys = takingKeys }
            }
        }
    }

    func connect(_ row: Row) {
        guard !isFixed, connecting == nil else { return }
        connecting = row.id
        Players.connect(row.player) { standing in
            Log.add(.action, "Connect in Settings → \(standing)")
            self.connecting = nil
            self.refresh()
        }
    }

    /// Where a player that was refused can be allowed after all.
    static func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }
}

extension FourCharCode {
    /// The number that a four-letter code stands for. The name keeps it apart from reading digits, which `FourCharCode("1234")` does.
    init(letters code: String) { self = code.utf8.reduce(0) { $0 << 8 | FourCharCode($1) } }
}
