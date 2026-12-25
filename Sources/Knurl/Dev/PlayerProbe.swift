#if DEBUG
import AppKit
import KnurlCore

/// Three tools that speak to real players and to real apps with a video in them, for whoever is watching them. No check
/// runs any of them.
///
/// `Knurl --players`: for each player on this Mac, whether it is open, whether Knurl may control it, and if so what
/// it answers, word for word and as Knurl reads it. Changes nothing.
/// `Knurl --nudge [player]`: sends the playhead back five seconds and forward again, and reads it after each.
/// `Knurl --focus [seconds]`: for a minute, or as long as it is told, every change in what has the keyboard in the app in
/// front, if that is one that takes seek keys, and what a slide would do about it. Presses no key.
///
/// macOS lets an app control a player, not a program started in a terminal, so they are opened like an app and
/// write what they found to a file as well: `open -W -n -b com.shameer.knurl.dev --args --players`.
enum PlayerProbe {
    private static var lines: [String] = []

    private static func say(_ line: String) {
        print(line)
        lines.append(line)
    }

    /// An app that was opened like an app and quits without a word looks to macOS as if it had crashed at the start.
    private static func checkIn() { NSApplication.shared.setActivationPolicy(.prohibited) }

    private static func finish(_ file: String = "players.txt") -> Int32 {
        let folder = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent("Logs/Knurl", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? (lines.joined(separator: "\n") + "\n").write(to: folder.appendingPathComponent(file), atomically: true, encoding: .utf8)
        return 0
    }

    private static func now() -> Double { ProcessInfo.processInfo.systemUptime }
    private static func name(_ player: Player) -> String { Apps.name(of: player.id) ?? player.id }

    private static func describe(_ reading: PlayerReading) -> String {
        String(format: "%.2f of %.2f s (%@ of %@), %@", reading.position, reading.length, Playhead.text(reading.position),
               Playhead.text(reading.length), reading.isPlaying ? "playing" : "paused")
    }

    static func list() -> Int32 {
        checkIn()
        let pinned = SettingsStore.shared.settings.playbackPlayer, front = Players.front()
        let scene = Players.look(pinned, front)
        for player in Players.installed {
            say("\(name(player)), \(player.id)")
            guard let pid = Players.process(player) else { say("  not open"); continue }
            let standing = Players.standing(with: player)
            say("  open" + (scene.sounding.contains(player.id) ? ", making sound" : ", not making sound") + "; "
                + (standing == .allowed ? "Knurl may control it" : standing == .refused ? "Knurl was refused it" : "never connected"))
            guard standing == .allowed else { continue }
            for (what, property) in [("length", player.length), ("position", player.position), ("playing", player.playing)] {
                let start = now()
                let answer: String
                do {
                    let value = try Players.send(Players.get(property), to: pid, waiting: 2)
                    answer = value.map { "\(letters($0.descriptorType)) \($0.stringValue ?? letters($0.enumCodeValue))" } ?? "nothing"
                } catch { answer = "\(error)" }
                say(String(format: "  %@ (%@): %@, after %.0f ms", what, property.code, answer, (now() - start) * 1000))
            }
            switch Players.ask(player).answer {
            case let .reading(reading): say("  read as \(describe(reading))")
            case let other: say("  read as \(other)")
            }
        }
        switch Players.choose(pinned: pinned, front: front).choice {
        case let .scrub(player, _): say("a slide would move \(name(player))")
        case let .notOpen(player): say("a slide would say that \(name(player)) is not open")
        case let .notConnected(player): say("a slide would ask to connect \(name(player))")
        case let .press(keys): say("a slide would press the seek keys of \(Apps.name(of: keys.id) ?? keys.id)")
        case let .noVideo(keys): say("a slide would say that no video is playing in \(Apps.name(of: keys.id) ?? keys.id)")
        case .nothing: say("a slide would find nothing to scrub")
        }
        return finish()
    }

    static func nudge(_ arguments: [String]) -> Int32 {
        checkIn()
        let wanted = arguments.joined(separator: " ")
        let named = Players.installed.first { !wanted.isEmpty && name($0).localizedCaseInsensitiveContains(wanted) }
        if !wanted.isEmpty, named == nil {
            say("no player on this Mac is called \(wanted)")
            return finish()
        }
        var chosen = named
        if chosen == nil, case let .scrub(player, _) = Players.choose(pinned: SettingsStore.shared.settings.playbackPlayer, front: Players.front()).choice {
            chosen = player
        }
        guard let player = chosen else {
            say("nothing to scrub: play something in a connected player, or name one")
            return finish()
        }
        guard case let .reading(before) = Players.ask(player).answer else {
            say("\(name(player)) has nothing loaded, or Knurl may not control it")
            return finish()
        }
        say("\(name(player)) is at \(describe(before))")
        for step in [-5.0, 5.0] {
            guard case let .reading(from) = Players.ask(player).answer else { break }
            let to = max(player.earliest, from.position + step), start = now()
            guard Players.move(player, to: to) else { say("  it could not be sent to \(to)"); break }
            let took = (now() - start) * 1000
            guard case let .reading(at) = Players.ask(player).answer else { break }
            say(String(format: "  sent from %.2f to %.2f, which took %.0f ms; it says %.2f, %+.2f from where it was sent", from.position, to, took, at.position, at.position - to))
            Thread.sleep(forTimeInterval: 1.5)
            guard case let .reading(later) = Players.ask(player).answer else { break }
            say(String(format: "  1.5 s later it says %.2f", later.position))
        }
        return finish()
    }

    /// Asks what a slide asks and no more: kinds of things, never a name, a text or an address. No app but those in the
    /// table is asked anything.
    static func focus(_ arguments: [String]) -> Int32 {
        checkIn()
        func written(_ kind: Focus.Kind) -> String { kind.role + (kind.subrole.map { "/\($0)" } ?? "") }
        func written(_ kinds: [Focus.Kind]) -> String { kinds.isEmpty ? "nothing" : kinds.map(written).joined(separator: ", ") }
        let start = now(), seconds = arguments.first.flatMap(Double.init) ?? 60
        var last: [String] = []
        while now() - start < seconds {
            Thread.sleep(forTimeInterval: 0.4)
            // Which app is in front is only kept up to date while events are handled.
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            var found = ["the app in front takes no seek keys"], took = 0.0
            if let keys = SeekKeys.all.first(where: { SeekKeys.keyboard.process(of: $0) != nil }), let process = SeekKeys.keyboard.process(of: keys) {
                let asked = now()
                let scene = SeekKeys.keyboard.look(keys, in: process, allowed: [keys.id])
                took = (now() - asked) * 1000
                let holds = RealSeekKeyboard.holds(of: process).map { "\($0.kind) \"\($0.name)\"" }
                found = ["\(Apps.name(of: keys.id) ?? keys.id): a video is \(SeekKeys.keyboard.showsVideo(keys, in: process) ? "playing" : "not playing")",
                         "it holds: " + (holds.isEmpty ? "nothing" : holds.sorted().joined(separator: ", "))]
                if let focus = scene.focus {
                    found += ["the keyboard is with \(written(focus.kind)), which says it is \(focus.isFocused ? "" : "not ")focused"
                                + (focus.takesText ? ", and text can be put into it" : ""),
                              "in it: \(written(focus.inside))", "around it: \(written(focus.around))"]
                }
                found.append(scene.refusal(of: keys).map { "no key: \($0)" } ?? "a key could be pressed")
            }
            guard found != last else { continue }
            last = found
            say(String(format: "%.1f s, asked in %.0f ms", now() - start, took))
            found.forEach { say("  " + $0) }
        }
        return finish("focus.txt")
    }

    /// A four-letter code as letters.
    private static func letters(_ code: FourCharCode) -> String {
        String(bytes: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> $0) }, encoding: .macOSRoman) ?? "\(code)"
    }
}
#endif
