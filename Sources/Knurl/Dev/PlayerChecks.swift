#if DEBUG
import AppKit
import Combine
import KnurlCore

/// A player that does not exist. It lives in the self-test's own process and answers what Knurl sends there:
/// macOS hands an event that a process sends to itself straight over, so no other app hears of it, nobody is
/// asked for a permission, and the code that sends is the real one.
final class MadeUpPlayer: NSObject {
    private let lock = NSLock()
    private var player = Player.all[0]
    private var position = 0.0, length = 0.0, isPlaying = false
    private var error: Int?
    private var delay = 0.0
    private var before: ((_ code: FourCharCode?) -> Void)?
    private var sent: [NSAppleEventDescriptor] = []
    private var orders: [(place: Double, at: Double)] = []

    /// Every event since the last look, as it arrived.
    var heard: [NSAppleEventDescriptor] {
        lock.withLock {
            defer { sent = [] }
            return sent
        }
    }

    /// Every place it was sent to since the last look, and when.
    var told: [(place: Double, at: Double)] {
        lock.withLock {
            defer { orders = [] }
            return orders
        }
    }

    /// `error` is what it answers every event with, for one that has nothing loaded or will not be controlled.
    func play(_ player: Player, at position: Double = 0, of length: Double = 0, playing: Bool = false, error: Int? = nil, takes delay: Double = 0) {
        lock.withLock {
            (self.player, self.position, self.length, isPlaying) = (player, position, length, playing)
            (self.error, self.delay) = (error, delay)
        }
    }

    /// What happens before an event is answered. It may take its time over that, or have something else play.
    func beforeEach(_ happens: ((_ code: FourCharCode?) -> Void)?) { lock.withLock { before = happens } }

    func listen(_ on: Bool) {
        for id in [kAEGetData, kAESetData] {
            let manager = NSAppleEventManager.shared()
            if on {
                manager.setEventHandler(self, andSelector: #selector(hear), forEventClass: AEEventClass(kAECoreSuite), andEventID: AEEventID(id))
            } else {
                manager.removeEventHandler(forEventClass: AEEventClass(kAECoreSuite), andEventID: AEEventID(id))
            }
        }
    }

    /// Answers in the types that the player's dictionary gives.
    @objc private func hear(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        lock.withLock { before }?(Self.code(of: event))
        lock.lock()
        defer { lock.unlock() }
        if let copy = event.copy() as? NSAppleEventDescriptor { sent.append(copy) }
        let place = event.paramDescriptor(forKeyword: AEKeyword(keyAEData))?.doubleValue
        if let place { orders.append((place, ProcessInfo.processInfo.systemUptime)) }
        if delay > 0 { Thread.sleep(forTimeInterval: delay) }
        if let error { return reply.setParam(NSAppleEventDescriptor(int32: Int32(error)), forKeyword: AEKeyword(keyErrorNumber)) }
        func number(_ value: Double, _ property: Player.Property) -> NSAppleEventDescriptor {
            property.kind == .integer ? NSAppleEventDescriptor(int32: Int32(value)) : NSAppleEventDescriptor(double: value)
        }
        if let place { return position = place }
        let answer: NSAppleEventDescriptor? = switch Self.code(of: event) {
        case FourCharCode(letters: player.position.code): number(position, player.position)
        case FourCharCode(letters: player.length.code): number(length, player.length)
        case FourCharCode(letters: player.playing.code): player.playing.kind == .state
            ? NSAppleEventDescriptor(enumCode: FourCharCode(letters: isPlaying ? Player.playingState : "kPSp")) : NSAppleEventDescriptor(boolean: isPlaying)
        default: nil
        }
        if let answer { reply.setParam(answer, forKeyword: AEKeyword(keyDirectObject)) }
    }

    /// The property an event is about.
    static func code(of event: NSAppleEventDescriptor) -> FourCharCode? {
        event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.forKeyword(AEKeyword(keyAEKeyData))?.typeCodeValue
    }
}

extension SelfTest {
    /// The playback position, without a player: no event leaves this process.
    static func playerChecks(_ check: (String, Bool, String) -> Void) {
        let made = MadeUpPlayer()
        let real = (Players.process, Players.look, Players.front)
        Players.process = { _ in ProcessInfo.processInfo.processIdentifier }
        made.listen(true)
        defer {
            made.listen(false)
            (Players.process, Players.look, Players.front) = real
        }
        let music = Player.all[0]

        // AppleScript is the witness for what the events look like. It is given each property by its code and told
        // to ask this very process, which is what it does with the same words for a player.
        var odd: [String] = []
        for player in Player.all {
            for property in [player.position, player.length, player.playing] {
                let name = "«property \(property.code)»" + (property.owner == .currentTrack ? " of «property pTrk»" : property.owner == .frontDocument ? " of «class docu» 1" : "")
                var pairs = [("get \(name)", Players.get(property))]
                if property == player.position {
                    pairs.append(("set \(name) to \(property.kind == .integer ? "42" : "42.5")", Players.set(property, to: property.kind == .integer ? 42.4 : 42.5)))
                }
                for (words, mine) in pairs {
                    var error: NSDictionary?
                    NSAppleScript(source: "tell current application to \(words)")?.executeAndReturnError(&error)
                    guard let theirs = made.heard.last, error == nil, same(mine, theirs) else { odd.append("\(player.id): \(words)"); continue }
                }
            }
        }
        check("each player is asked and told with the events AppleScript itself would send", odd.isEmpty, odd.joined(separator: ", "))

        // The table against the players' own dictionaries, which fails on the day one of them is changed.
        var wrong: [String] = [], read: [String] = []
        for player in Player.all {
            guard let faults = faults(of: player) else { continue }
            read.append(Apps.name(of: player.id) ?? player.id)
            wrong += faults.map { "\(player.id): \($0)" }
        }
        if read.isEmpty { print("SKIP  the players' dictionaries: no player with one on this Mac") } else {
            check("the dictionaries of \(read.joined(separator: ", ")) have every property as the table says", wrong.isEmpty, wrong.joined(separator: ", "))
        }

        // A player read and sent on, in the types of each.
        var misread: [String] = []
        for player in Player.all {
            let whole = player.position.kind == .integer
            for playing in [true, false] {
                made.play(player, at: 42.5, of: 185, playing: playing)
                let expected = PlayerReading(position: whole ? 42 : 42.5, length: 185, isPlaying: playing)
                if Players.ask(player).answer != expected.map(PlayerAnswer.reading) { misread.append(player.id) }
            }
            if !Players.move(player, to: 61.7) || Players.ask(player).answer != PlayerReading(position: whole ? 62 : 61.7, length: 185, isPlaying: false).map(PlayerAnswer.reading) {
                misread.append(player.id + " when moved")
            }
        }
        made.play(Player.all[1], at: 42.5, of: 185_040, playing: true)
        if Players.ask(Player.all[1]).answer != PlayerReading(position: 42.5, length: 185.04, isPlaying: true).map(PlayerAnswer.reading) { misread.append("milliseconds") }
        check("a made-up player is read and moved in the types of each real one", misread.isEmpty, misread.joined(separator: ", "))
        made.play(music, error: errAENoSuchObject)
        let empty = Players.ask(music).answer
        made.play(music, error: errAEEventWouldRequireUserConsent)
        let barred = Players.ask(music).answer
        check("one with nothing loaded says so, and one that was never connected is told apart from it", empty == .nothingLoaded && barred == .notAllowed, "")
        let standing = Players.standing(with: music)
        Players.process = { _ in nil }
        let gone = Players.standing(with: music)
        Players.process = { _ in ProcessInfo.processInfo.processIdentifier }
        check("macOS says where Knurl stands with a player that runs, and each answer is told apart",
              standing == .allowed && gone == .notOpen
                  && [errAEEventNotPermitted, errAEEventWouldRequireUserConsent, procNotFound].map { Players.Standing(OSStatus($0)) } == [.refused, .notAsked, .notOpen], "")
        // Every question to macOS can take a twentieth of a second, and somebody has just pressed a button.
        var looks = 0
        Players.process = { _ in
            looks += 1
            return looks > 2 ? ProcessInfo.processInfo.processIdentifier : nil
        }
        Players.waitUntilOpen(music)
        Players.process = { _ in ProcessInfo.processInfo.processIdentifier }
        check("Connect waits for a player that is only just opening, and not a moment longer", looks == 3, "\(looks) looks")
        // From an empty list: a player that came to this Mac while Knurl was running has to turn up as well.
        let list = PlayerList([])
        list.refresh()
        let patience = Date().addingTimeInterval(3)
        while list.rows.isEmpty, Date() < patience { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        check("Settings lists the players that are on this Mac now, each with where Knurl stands",
              list.rows == Players.installed.map { .init($0, standing: .allowed) }, "\(list.rows.count)")
        check("no event of a slide may make macOS put a question on the screen", Players.mode & AESendMode(kAEDoNotPromptForUserConsent) != 0, "")

        // The real look around, at the start of every slide: who runs, who is in front, who makes sound.
        Players.process = real.0
        var scene = real.1(nil, real.2())
        let before = ProcessInfo.processInfo.systemUptime
        for _ in 0..<5 { scene = real.1(nil, real.2()) }
        let took = (ProcessInfo.processInfo.systemUptime - before) / 5
        Players.process = { _ in ProcessInfo.processInfo.processIdentifier }
        check("what there is to choose from is seen without asking any app, and at once",
              took < 0.1 && scene.running.isSubset(of: Set(Player.all.map(\.id))) && scene.sounding.isSubset(of: scene.running),
              String(format: "%.0f ms, %d open, %d making sound", took * 1000, scene.running.count, scene.sounding.count))

        let quiet = Log.store.lines.last?.id ?? -1
        // A whole slide, from the recognizer's events to the last order.
        var settings = KnurlSettings()
        (settings.showHUD, settings.haptics, settings.bottomEdge) = (false, false, .playback)
        GestureRouter.shared.apply(settings)
        var fronts: [String?] = []
        Players.look = { _, front in
            fronts.append(front)
            return ScrubScene(front: nil, running: [music.id], sounding: [music.id])
        }
        var shown: [Double] = []
        let watching = TouchFeed.shared.$slide.sink { if let level = $0?.level { shown.append(level) } }
        defer { watching.cancel() }
        func told() -> [Double] { made.heard.compactMap { $0.paramDescriptor(forKeyword: AEKeyword(keyAEData))?.doubleValue } }
        /// Once the finger has lifted: every place the player was sent to since the last look.
        func orders() -> [Double] {
            GestureRouter.shared.flush()
            Players.queue.sync {}
            GestureRouter.shared.flush()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            return told()
        }
        func slide(frames: Int, by share: Double, pause: Double) {
            GestureRouter.shared.handle([.slideBegan(.bottom, position: 0.2)])
            for frame in 1...frames {
                Thread.sleep(forTimeInterval: pause)
                GestureRouter.shared.handle([.slideChanged(.bottom, delta: share, position: 0.2 + share * Double(frame))])
            }
            GestureRouter.shared.handle([.slideEnded(.bottom)])
        }
        _ = made.heard
        made.play(music, at: 60, of: 180, playing: true, takes: 0.02)
        slide(frames: 80, by: 0.004, pause: 0.008)
        let sent = orders()
        // The meter shows a share of what a slide can reach, which ends two seconds short of this track's end.
        let last = (shown.last ?? 0) * 178
        check("a slide moves the player along with the finger, a few times a second, and leaves it where the overlay ended",
              (2...5).contains(sent.count) && sent == sent.sorted() && abs((sent.last ?? 0) - last) < 0.2 && last > 65,
              sent.map { String(format: "%.1f", $0) }.joined(separator: ", ") + String(format: " s; the overlay ended at %.1f s", last))
        // A finger that has rested for a while and moves on. Its new place must not wait for anybody to look again.
        made.play(music, at: 60, of: 180, playing: true)
        GestureRouter.shared.handle([.slideBegan(.bottom, position: 0.2), .slideChanged(.bottom, delta: 0.05, position: 0.25)])
        Thread.sleep(forTimeInterval: 0.6)
        _ = made.heard
        GestureRouter.shared.handle([.slideChanged(.bottom, delta: 0.05, position: 0.3)])
        Thread.sleep(forTimeInterval: 0.04)
        let atOnce = told().count
        GestureRouter.shared.handle([.slideEnded(.bottom)])
        check("a finger that rested and moves on is followed at once", atOnce == 1 && orders().isEmpty, "")
        // The next song comes on under the finger: somebody asked for it, or the player faded into it early.
        made.play(music, at: 60, of: 180, playing: true)
        GestureRouter.shared.handle([.slideBegan(.bottom, position: 0.2), .slideChanged(.bottom, delta: 0.05, position: 0.25)])
        Thread.sleep(forTimeInterval: 0.1)
        let first = told().count
        made.play(music, at: 3, of: 240, playing: true)
        GestureRouter.shared.handle([.slideChanged(.bottom, delta: 0.05, position: 0.3), .slideEnded(.bottom)])
        let next = orders()
        check("a song that comes on under the finger is not sent anywhere", first == 1 && next.isEmpty, "\(first), \(next)")
        var wrongly: [String] = []
        for (what, ends, happens) in [("quits", true, { Players.process = { _ in nil } }),
                                      ("goes on to the next song", true, { made.play(music, at: 3, of: 240, playing: true) }),
                                      ("says nothing for a moment", false, { made.play(music, error: errAENoSuchObject) })] {
            made.play(music, at: 60, of: 180, playing: true)
            GestureRouter.shared.handle([.slideBegan(.bottom, position: 0.2), .slideChanged(.bottom, delta: 0.05, position: 0.25)])
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            let isShown = TouchFeed.shared.slide != nil
            happens()
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
            if !isShown || (TouchFeed.shared.slide == nil) != ends { wrongly.append(what) }
            GestureRouter.shared.handle([.slideEnded(.bottom)])
            _ = orders()
            Players.process = { _ in ProcessInfo.processInfo.processIdentifier }
        }
        check("under a resting finger a slide ends when the player quits or goes on to the next song, and not when it is silent for a moment",
              wrongly.isEmpty, wrongly.joined(separator: ", "))
        /// A slide whose first place has reached the player: what the player is told once `happens` has happened and the
        /// finger has moved on and lifted, and how long that took.
        func movingOn(after happens: () -> Void) -> (places: [Double], took: Double) {
            made.play(music, at: 60, of: 180, playing: true)
            GestureRouter.shared.handle([.slideBegan(.bottom, position: 0.2), .slideChanged(.bottom, delta: 0.05, position: 0.25)])
            Thread.sleep(forTimeInterval: 0.1)
            _ = made.told
            happens()
            let lifted = ProcessInfo.processInfo.systemUptime
            GestureRouter.shared.handle([.slideChanged(.bottom, delta: 0.05, position: 0.3), .slideEnded(.bottom)])
            _ = orders()
            return (made.told.map(\.place), ProcessInfo.processInfo.systemUptime - lifted)
        }
        // What comes next may be a radio station, or the player hangs. An order would throw whatever plays once it is heard.
        let unsure = [("no length", { made.play(music, at: 0.8, of: 0, playing: true) }), ("less than none", { made.play(music, at: 0.8, of: -1, playing: true) }),
                      ("no answer", { made.play(music, error: errAENoSuchObject) }), ("a player that hangs", { made.play(music, error: errAETimeout, takes: 0.5) })]
            .map { (what: $0.0, came: movingOn(after: $0.1)) }
        check("a player is sent nowhere unless it says that it is still at the same track, and is given up after a second",
              unsure.allSatisfy { $0.came.places.isEmpty && $0.came.took < 1.5 },
              unsure.map { "\($0.what): \($0.came.places) in \(String(format: "%.1f", $0.came.took)) s" }.joined(separator: "; "))
        let refused = movingOn { made.play(music, error: errAEEventNotPermitted) }
        check("one that Knurl may not control any more is given up at once", refused.places.isEmpty && refused.took < 0.5, "\(refused)")
        // Twice, and the first time is not held against it the second time.
        let silent = movingOn {
            made.play(music, error: errAENoSuchObject)
            Thread.sleep(forTimeInterval: 0.4)
            made.play(music, at: 61, of: 180, playing: true)
            Thread.sleep(forTimeInterval: 0.8)
            made.play(music, error: errAENoSuchObject)
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { made.play(music, at: 63, of: 180, playing: true) }
        }
        check("one that says nothing for a moment still gets the last place, once it speaks", silent.places.count == 1 && silent.took > 0.3, "\(silent)")
        // The player takes its time over every other question about the length. The last order waits for no clock.
        var questions = 0
        made.beforeEach { code in
            guard code == FourCharCode(letters: music.length.code) else { return }
            questions += 1
            if questions.isMultiple(of: 2) { Thread.sleep(forTimeInterval: 0.24) }
        }
        made.play(music, at: 60, of: 180, playing: true)
        _ = made.told
        slide(frames: 180, by: 0.002, pause: 0.008)
        _ = orders()
        let times = made.told.map(\.at), gaps = zip(times.dropFirst(), times).map { $0 - $1 }.dropLast()
        check("between two orders lies the least time the player gets, however long its answers take", gaps.count > 2 && gaps.allSatisfy { $0 > music.interval - 0.01 },
              gaps.map { String(format: "%.0f ms", $0 * 1000) }.joined(separator: ", "))
        // Slowly there and back again, so that only the clock has moved the playhead by the time of the second order.
        var askedAt = 0.0
        questions = 0
        made.play(music, at: 60, of: 180, playing: true)
        made.beforeEach { code in
            if code == FourCharCode(letters: music.position.code), askedAt == 0 { askedAt = ProcessInfo.processInfo.systemUptime }
            guard code == FourCharCode(letters: music.length.code) else { return }
            questions += 1
            if questions > 2 { Thread.sleep(forTimeInterval: 0.3) }
        }
        GestureRouter.shared.handle([.slideBegan(.bottom, position: 0.2)])
        Thread.sleep(forTimeInterval: 0.2)
        GestureRouter.shared.handle([.slideChanged(.bottom, delta: 0.02, position: 0.22)])
        Thread.sleep(forTimeInterval: 0.2)
        GestureRouter.shared.handle([.slideChanged(.bottom, delta: -0.02, position: 0.2), .slideEnded(.bottom)])
        _ = orders()
        made.beforeEach(nil)
        let back = made.told.last.map { $0.place - 60 - ($0.at - askedAt) } ?? 99
        check("a place is worked out as the order leaves, not before the player has said that it is still there", abs(back) < 0.05, String(format: "%.2f s off", back))
        // A finger that lies still trembles by a tenth of a millimetre, a hundred times a second.
        made.play(music, at: 60, of: 180, playing: true)
        GestureRouter.shared.handle([.slideBegan(.bottom, position: 0.2), .slideChanged(.bottom, delta: 0.05, position: 0.25)])
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        let wasLit = TouchFeed.shared.slide != nil
        Players.process = { _ in nil }
        for frame in 0..<60 {
            GestureRouter.shared.handle([.slideChanged(.bottom, delta: frame.isMultiple(of: 2) ? 0.001 : -0.001, position: 0.25)])
            RunLoop.main.run(until: Date().addingTimeInterval(0.008))
        }
        let isLit = TouchFeed.shared.slide != nil
        GestureRouter.shared.handle([.slideEnded(.bottom)])
        _ = orders()
        Players.process = { _ in ProcessInfo.processInfo.processIdentifier }
        check("a finger that trembles does not hide that the player has quit", wasLit && !isLit, "")
        // The first is read in time and says too late that it is still there. The second is read too late.
        let late = [0.26, 0.35].map { takes in
            made.play(music, at: 60, of: 180, playing: true, takes: takes)
            _ = made.told
            slide(frames: 3, by: 0.1, pause: 0)
            let lifted = ProcessInfo.processInfo.systemUptime
            _ = orders()
            return made.told.map { String(format: "%.2f s", $0.at - lifted) }
        }
        check("a flick moves nothing any more once the finger has been gone for a second", late == [[], []], "\(late)")
        // Somebody pauses it with a key while the finger rests, and sets it going again.
        func seconds(after pause: Double) -> Double {
            RunLoop.main.run(until: Date().addingTimeInterval(pause))
            return TouchFeed.shared.slide?.seconds ?? -1
        }
        made.play(music, at: 60, of: 180, playing: true)
        GestureRouter.shared.handle([.slideBegan(.bottom, position: 0.2), .slideChanged(.bottom, delta: 0.02, position: 0.22)])
        _ = seconds(after: 0.1)
        made.play(music, at: 60, of: 180)
        let paused = seconds(after: 0.4), later = seconds(after: 0.4)
        made.play(music, at: 60, of: 180, playing: true)
        let going = seconds(after: 0.4), on = seconds(after: 0.4)
        GestureRouter.shared.handle([.slideEnded(.bottom)])
        _ = orders()
        check("a pause under a resting finger stops the time that is shown, and it runs on when the player does",
              paused > 60 && paused == later && on - going > 0.2, [paused, later, going, on].map { String(format: "%.1f", $0) }.joined(separator: ", "))
        // Another slide still has the player, and by the time this one gets its turn another app has come to the front.
        made.play(music, at: 60, of: 180, playing: true)
        fronts = []
        Players.front = { "as it began" }
        Players.queue.async { Thread.sleep(forTimeInterval: 0.2) }
        slide(frames: 3, by: 0.1, pause: 0)
        GestureRouter.shared.flush()
        Players.front = { "later" }
        _ = orders()
        check("the app in front is the one that was there as the slide began", fronts == ["as it began"], "\(fronts.map { $0 ?? "none" })")
        Players.queue.async { Thread.sleep(forTimeInterval: 1.2) }
        shown = []
        slide(frames: 3, by: 0.1, pause: 0)
        check("a slide whose turn comes long after the finger has gone moves nothing", orders().isEmpty && shown.isEmpty, "")
        made.play(music, at: 60, of: 180, playing: true, takes: 0.05)
        slide(frames: 3, by: 0.1, pause: 0)
        check("a flick that is over before the player has answered arrives all the same, once", orders().count == 1, "")
        shown = []
        made.play(music, at: 60, of: 180)
        slide(frames: 10, by: 0.01, pause: 0.002)
        check("a paused player behind another app is left alone, and the slide after it still gets its turn", orders().isEmpty && shown.isEmpty, "")
        made.play(music, at: 60, of: 180, error: errAEEventNotPermitted)
        slide(frames: 10, by: 0.01, pause: 0.002)
        check("nothing is sent to a player that Knurl may not control", orders().isEmpty && shown.isEmpty, "")
        // With two trackpads, a slide on the other one was under way and has lost its turn to this one.
        TouchFeed.shared.slide = .init(edge: .left, target: .volume, level: 0.43)
        slide(frames: 10, by: 0.01, pause: 0.002)
        _ = orders()
        check("a slide that finds no player leaves no other slide lit in Settings", TouchFeed.shared.slide == nil, "")
        TouchFeed.shared.slide = nil
        // The last lines of the log are in the report that people post. What somebody listens to is not for that.
        let said = Log.store.lines.filter { $0.id > quiet && $0.message.contains("slide") }.map(\.message)
        let telling = said.filter { line in [music.id, Apps.name(of: music.id) ?? music.id, "playing", "paused"].contains(where: line.contains) || line.contains(where: \.isNumber) }
        check("the log says that an edge scrubbed, and neither which player it was nor where that stood", !said.isEmpty && telling.isEmpty, "\(Set(telling).sorted().prefix(3))")
        GestureRouter.shared.apply(KnurlSettings())
    }

    /// Whether two events ask the same thing of the same property. Who sends them and to whom is not compared.
    private static func same(_ mine: NSAppleEventDescriptor, _ theirs: NSAppleEventDescriptor) -> Bool {
        func alike(_ a: NSAppleEventDescriptor?, _ b: NSAppleEventDescriptor?) -> Bool {
            guard let a, let b else { return a == nil && b == nil }
            guard a.descriptorType == b.descriptorType, a.numberOfItems == b.numberOfItems else { return false }
            guard a.isRecordDescriptor, a.numberOfItems > 0 else { return a.data == b.data }
            return (1...a.numberOfItems).allSatisfy { alike(a.atIndex($0), b.forKeyword(a.keywordForDescriptor(at: $0))) }
        }
        return mine.eventClass == theirs.eventClass && mine.eventID == theirs.eventID
            && [keyDirectObject, keyAEData].allSatisfy { alike(mine.paramDescriptor(forKeyword: AEKeyword($0)), theirs.paramDescriptor(forKeyword: AEKeyword($0))) }
    }

    /// Where a row of the table differs from the dictionary inside the player itself. nil when the player is not on
    /// this Mac or keeps its dictionary in another form.
    private static func faults(of player: Player) -> [String]? {
        guard let app = Apps.url(of: player.id).flatMap(Bundle.init(url:)),
              let name = app.object(forInfoDictionaryKey: "OSAScriptingDefinition") as? String,
              let file = app.url(forResource: name, withExtension: nil),
              let dictionary = try? XMLDocument(contentsOf: file, options: .nodeLoadExternalEntitiesNever) else { return nil }
        func find(_ path: String) -> [XMLElement] { ((try? dictionary.nodes(forXPath: path)) ?? []).compactMap { $0 as? XMLElement } }
        func text(_ element: XMLElement, _ name: String) -> String? { element.attribute(forName: name)?.stringValue }
        let application = "(//class[@code='capp'] | //class-extension[@extends='application'])"
        var faults: [String] = []
        for property in [player.position, player.length, player.playing] {
            let owner = switch property.owner {
            case .app: application
            case .currentTrack: "//class[@name='track']"
            case .frontDocument: "(//class[@code='docu'] | //class-extension[@extends='document'])"
            }
            if property.owner == .currentTrack, find(application + "/property[@code='pTrk'][@type='track']").isEmpty { faults.append("no current track") }
            guard let found = find(owner + "/property[@code='\(property.code)']").first, let type = text(found, "type") else {
                faults.append("no \(property.code)")
                continue
            }
            let fits = switch property.kind {
            case .real: type == "real"
            case .integer: type == "integer"
            case .boolean: type == "boolean"
            case .state: !find("//enumeration[@name='\(type)']/enumerator[@code='\(Player.playingState)'][@name='playing']").isEmpty
            }
            if !fits { faults.append("\(property.code) is \(type)") }
            if property == player.position, ![nil, "rw"].contains(text(found, "access")) { faults.append("\(property.code) cannot be set") }
        }
        return faults
    }
}
#endif
