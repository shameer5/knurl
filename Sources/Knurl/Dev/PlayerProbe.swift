#if DEBUG
import AppKit
import KnurlCore

/// Four tools that speak to real players and to real apps with a video in them, for whoever is watching them. No check
/// runs any of them.
///
/// `Knurl --players`: for each player on this Mac, whether it is open, whether Knurl may control it, and if so what
/// it answers, word for word and as Knurl reads it. Changes nothing.
/// `Knurl --nudge [player]`: sends the playhead back five seconds and forward again, and reads it after each.
/// `Knurl --focus [seconds]`: for a minute, or as long as it is told, every change in what has the keyboard in the app in
/// front, if that is one that takes seek keys, and what a slide would do about it. Presses no key.
/// `Knurl --seekbar [seconds]`: for as long, what the sliders on the page in front say of themselves, and which of them a
/// slide would take for the seek bar. Steps nothing. `Knurl --seekbar step` steps that bar once forward and once back
/// and writes down when the bar said so.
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
        case let .noVideo(keys): say("a slide would find no playing video in \(Apps.name(of: keys.id) ?? keys.id)")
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

    /// Asks what a slide asks of a page and no more: the kinds of its controls, and of its sliders where they stand, how
    /// wide they are and their own words for where they stand. Of those words it writes the digits and the signs, and
    /// an "a" for every letter.
    static func seekBar(_ arguments: [String]) -> Int32 {
        checkIn()
        func inFront() -> (keys: SeekKeys, process: pid_t)? {
            // Which app is in front is only kept up to date while events are handled.
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            return SeekKeys.all.lazy.compactMap { keys in SeekKeys.keyboard.process(of: keys).map { (keys, $0) } }.first
        }
        func place(_ said: SeekBar.Said?) -> Double? {
            said.flatMap { SeekBar.reading(of: $0)?.position ?? ($0.value.isNaN ? nil : $0.value) }
        }
        func written(_ said: SeekBar.Said) -> String {
            let numbers = said.value.isNaN ? "no number" : String(format: "at %g of %g to %g", said.value, said.least, said.most)
            let words = said.says.isEmpty ? "says nothing" : "says \"" + String(said.says.prefix(200).map { $0.isLetter ? "a" : $0 }) + "\""
            let read = SeekBar.reading(of: said).map { "read as \(Playhead.text($0.position)) of \(Playhead.text($0.length))" } ?? "not read as a seek bar"
            return String(format: "%@, %.0f wide, %@: %@", numbers, said.width, words, read)
        }
        let start = now()
        guard arguments.first == "step" else {
            let seconds = arguments.first.flatMap(Double.init) ?? 60
            var last: [String] = [], lastShape: [String] = [], saidAt = 0.0
            while now() - start < seconds {
                Thread.sleep(forTimeInterval: 0.3)
                var found = ["the app in front is none that Knurl moves a video in"], took = 0.0
                if let (keys, process) = inFront() {
                    let asked = now()
                    let sliders = PageBar.sliders(in: process)
                    took = (now() - asked) * 1000
                    found = ["\(Apps.name(of: keys.id) ?? keys.id): a video is \(SeekKeys.keyboard.showsVideo(keys, in: process) ? "playing" : "not playing")"]
                    if let sliders {
                        let chosen = SeekBar.choose(among: sliders)
                        found.append(sliders.isEmpty ? "its page shows no slider" : "its page shows \(sliders.count) of them")
                        found += sliders.enumerated().map { written($1) + ($0 == chosen ? ", and this is the seek bar" : "") }
                    } else {
                        found.append("it does not say what is on its page")
                    }
                }
                // Everything is written down when something other than a number changes, and the numbers once a second.
                let shape = found.map { $0.replacingOccurrences(of: "[0-9.:]+", with: "0", options: .regularExpression) }
                guard shape != lastShape || (found != last && now() - saidAt >= 1) else { continue }
                (last, lastShape, saidAt) = (found, shape, now())
                say(String(format: "%.1f s, asked in %.0f ms", now() - start, took))
                found.forEach { say("  " + $0) }
            }
            return finish("seekbar.txt")
        }
        say("waiting for a browser in front whose page shows a seek bar")
        var found: (keys: SeekKeys, process: pid_t, bar: PageBar, said: SeekBar.Said)?
        while found == nil, now() - start < 20 {
            Thread.sleep(forTimeInterval: 0.3)
            if let (keys, process) = inFront(), case let .bar(bar, said) = PageBar.find(in: process) { found = (keys, process, bar, said) }
        }
        guard let (keys, process, first, said) = found else {
            say("none within 20 s")
            return finish("seekbar.txt")
        }
        say("\(Apps.name(of: keys.id) ?? keys.id): \(written(said))")
        var bar = first
        for forward in [true, false] {
            // As a slide does it: no step to a Mac that is locked by now, to an app that is not in front any more, or to
            // a bar whose page is not. A slide looks at the Mac once more just before the step, and this does not.
            if let why = SeekKeys.keyboard.glance(keys, in: process, allowed: [keys.id]).refusal(ofAStepIn: keys) {
                say("no step \(forward ? "forward" : "back"), and none after it: \(why)")
                break
            }
            if !bar.isInFront() {
                // As a slide does it: the page in front is looked through again. A bar there may be the same one, on a
                // page that the app calls something else by now, and whether an app does that is worth knowing. A slide
                // takes only a bar of a video as long there, and this takes any.
                guard case let .bar(again, stands) = PageBar.find(in: process) else {
                    say("no step \(forward ? "forward" : "back"), and none after it: the page of the seek bar is not the one in front any more")
                    break
                }
                say("the app does not call the page in front what it called it when the bar was found. Found there: \(written(stands))")
                bar = again
            }
            let before = place(bar.said())
            let asked = now(), taken = bar.step(forward)
            say(String(format: "a step %@ was %@, which took %.0f ms", forward ? "forward" : "back", taken ? "taken" : "refused", (now() - asked) * 1000))
            var last = before, hasAnswered = false
            defer { if !hasAnswered { say("  within 1.5 s it did not say that it stands anywhere else") } }
            while now() - asked < 1.5 {
                Thread.sleep(forTimeInterval: 0.01)
                let at = place(bar.said())
                guard at != last else { continue }
                (last, hasAnswered) = (at, true)
                say(String(format: "  after %.0f ms ", (now() - asked) * 1000)
                    + (at.map { at in String(format: "it stands at %g", at) + (before.map { String(format: ", %+g from where it stood", at - $0) } ?? "") } ?? "it does not say where it stands"))
            }
        }
        return finish("seekbar.txt")
    }

    /// A four-letter code as letters.
    private static func letters(_ code: FourCharCode) -> String {
        String(bytes: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> $0) }, encoding: .macOSRoman) ?? "\(code)"
    }
}
#endif
