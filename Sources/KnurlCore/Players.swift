import Foundation

/// An app whose playhead Knurl can move, and where its scripting dictionary keeps the three things a slide has to
/// know: where the playhead is, how long the track is, and whether it is playing. Nothing else is ever asked for,
/// so what is playing stays between the user and the player. Another player is another row in `all`.
public struct Player: Equatable, Sendable, Identifiable {
    /// A property of a player by its four-letter code, with the type its dictionary gives it.
    public struct Property: Equatable, Sendable {
        /// `state` is one of the player's own words, itself a four-letter code.
        public enum Kind: Equatable, Sendable { case real, integer, boolean, state }
        /// What it is a property of.
        public enum Owner: Equatable, Sendable { case app, currentTrack, frontDocument }

        public let code: String
        public let kind: Kind
        public let owner: Owner

        init(_ code: String, _ kind: Kind, of owner: Owner = .app) {
            self.code = code
            self.kind = kind
            self.owner = owner
        }
    }

    /// The app's bundle identifier.
    public let id: String
    /// Where the playhead is, in seconds. The one thing Knurl also sets.
    public let position: Property
    public let length: Property
    public let playing: Property
    /// Whether the length may be milliseconds, whatever the dictionary says. See `PlayerReading`.
    public let lengthMayBeMilliseconds: Bool
    /// The first place in a track that the player can be sent to, in seconds.
    public let earliest: Double
    /// The least time between two messages while a finger moves, in seconds. A choice of feel: a picture should
    /// follow the finger, and music that jumps ten times a second is only noise.
    public let interval: Double

    init(_ id: String, position: Property, length: Property, playing: Property,
         lengthMayBeMilliseconds: Bool = false, earliest: Double = 0, interval: Double) {
        self.id = id
        self.position = position
        self.length = length
        self.playing = playing
        self.lengthMayBeMilliseconds = lengthMayBeMilliseconds
        self.earliest = earliest
        self.interval = interval
    }

    /// Read from the dictionaries inside the apps on a Mac with macOS 26.5; the self-test reads them again wherever
    /// it runs. VLC was not on that Mac: its row comes from the source of VLC 3.0, whose dictionary is of an older kind.
    public static let all = [
        Player("com.apple.Music", position: Property("pPos", .real), length: Property("pDur", .real, of: .currentTrack),
               playing: Property("pPlS", .state), interval: 0.25),
        Player("com.spotify.client", position: Property("pPos", .real), length: Property("pDur", .integer, of: .currentTrack),
               playing: Property("pPlS", .state), lengthMayBeMilliseconds: true, interval: 0.25),
        Player("com.apple.TV", position: Property("pPos", .real), length: Property("pDur", .real, of: .currentTrack),
               playing: Property("pPlS", .state), interval: 0.25),
        Player("com.apple.QuickTimePlayerX", position: Property("time", .real, of: .frontDocument),
               length: Property("durn", .real, of: .frontDocument), playing: Property("play", .boolean, of: .frontDocument), interval: 0.1),
        // Whole seconds only, and its source drops an order to go to 0.
        Player("org.videolan.vlc", position: Property("AACT", .integer), length: Property("AADU", .integer),
               playing: Property("AAPL", .boolean), earliest: 1, interval: 0.1),
    ]

    /// What a player whose `playing` is a state says while it plays. Paused is `kPSp`, with a small p.
    public static let playingState = "kPSP"
}

/// Where a player is in its track and how long the track is, in seconds, and whether it is playing.
public struct PlayerReading: Equatable, Sendable {
    public let position: Double
    public let length: Double
    public let isPlaying: Bool

    /// nil when there is nothing to scrub: nothing loaded, a radio station with no length, or numbers that do not
    /// fit together. Going by those would throw the user out of the track.
    public init?(position: Double, length: Double, isPlaying: Bool, mayBeMilliseconds: Bool = false) {
        guard position.isFinite, length.isFinite, position >= 0, length > 0 else { return nil }
        var length = length
        // Spotify's dictionary says seconds, and people report milliseconds. In milliseconds anything below ten
        // thousand would be over in ten seconds, so that is taken for seconds; so is a length that would put the
        // playhead, which is in seconds, past the end.
        if mayBeMilliseconds, length >= 10_000, position <= length / 1000 + Self.rounding { length /= 1000 }
        guard length <= Self.longest, position <= length + Self.rounding else { return nil }
        self.position = min(position, length)
        self.length = length
        self.isPlaying = isPlaying
    }

    /// Whether a length that the player gives later on is that of another track. The length is all that Knurl knows a
    /// track by, so the next one passes for the same if it is as long, to the second. What has no length is another.
    public func isOfAnotherTrack(_ said: Double, mayBeMilliseconds: Bool = false) -> Bool {
        !(said > 0 && (abs(said - length) < 1 || mayBeMilliseconds && abs(said / 1000 - length) < 1))
    }

    /// How far past the end a playhead may say it is and still be believed, in seconds.
    private static let rounding = 1.0
    /// The longest length that is believed, in seconds: eleven days. No measurement, only more than anybody plays.
    static let longest = 1_000_000.0
}

/// What came of asking a player where it is.
public enum PlayerAnswer: Equatable, Sendable {
    case reading(PlayerReading)
    case nothingLoaded
    /// macOS does not let Knurl control it: never connected, or refused.
    case notAllowed
    /// It did not answer in time, or answered with something that is no answer.
    case silent
}

public enum ScrubChoice: Equatable, Sendable {
    case scrub(Player, PlayerReading)
    /// The player picked in Settings is not running.
    case notOpen(Player)
    /// This one would have been it, and macOS does not let Knurl control it.
    case notConnected(Player)
    /// The app in front cannot be asked. Its own seek keys are pressed.
    case press(SeekKeys)
    /// The app in front would have been it, and no video plays there.
    case noVideo(SeekKeys)
    case nothing
}

/// What is known when a slide begins, before any player has been asked.
public struct ScrubScene: Equatable, Sendable {
    /// The player picked in Settings. nil, or one that is not in the table, leaves it to the rest.
    public var pinned: String?
    /// The app in front.
    public var front: String?
    public var running: Set<String>
    /// The players that are making sound, as far as macOS says.
    public var sounding: Set<String>
    /// The apps whose seek keys are switched on in Settings.
    public var pressable: Set<String> = []
    /// Whether a video plays in the app in front. Worth finding out only if there are `keysInFront`.
    public var showsVideo = false

    public init(pinned: String? = nil, front: String?, running: Set<String>, sounding: Set<String>) {
        self.pinned = pinned
        self.front = front
        self.running = running
        self.sounding = sounding
    }

    /// The keys of the app in front, if it takes some and they are switched on.
    public var keysInFront: SeekKeys? { SeekKeys.all.first { $0.id == front && pressable.contains($0.id) } }

    /// Which player the slide moves. They are asked in turn, and no further than needed:
    /// the pinned one and no other; or else the one in front, playing or paused, or the video in front by its app's
    /// seek keys; or else one that plays behind what is in front, those that make sound first. One that is paused
    /// behind another app is left alone, since nothing would show that it moved. Making sound is only a hint: a
    /// player that plays on a speaker in another room makes none here.
    public func choose(asking ask: (Player) -> PlayerAnswer) -> ScrubChoice {
        if let player = Player.all.first(where: { $0.id == pinned }) {
            guard running.contains(player.id) else { return .notOpen(player) }
            switch ask(player) {
            case let .reading(reading): return .scrub(player, reading)
            case .notAllowed: return .notConnected(player)
            case .nothingLoaded, .silent: return .nothing
            }
        }
        // No app is in both tables, so no player in front is passed over here.
        if let keys = keysInFront, showsVideo { return .press(keys) }
        let open = Player.all.filter { running.contains($0.id) }
        let inFront = open.filter { $0.id == front }
        let behind = open.filter { $0.id != front }
        let heard = behind.filter { sounding.contains($0.id) }
        var barred: Player?
        for player in inFront + heard + behind.filter({ !sounding.contains($0.id) }) {
            switch ask(player) {
            case let .reading(reading) where reading.isPlaying || player.id == front: return .scrub(player, reading)
            case .notAllowed where player.id == front || sounding.contains(player.id): barred = barred ?? player
            case .reading, .notAllowed, .nothingLoaded, .silent: break
            }
        }
        return barred.map(ScrubChoice.notConnected) ?? keysInFront.map(ScrubChoice.noVideo) ?? .nothing
    }
}
