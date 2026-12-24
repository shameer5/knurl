import Foundation

/// A version of Knurl as its releases name them: "0.2.0", "v0.2.0", "1.0.0-beta.2". Ordered the way Semantic
/// Versioning orders them, so a pre-release comes before the release it leads up to.
public struct ReleaseVersion: Comparable, Hashable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int
    /// The parts after a hyphen, as in "beta.2". Empty for a release.
    public let prerelease: [String]

    public var isPrerelease: Bool { !prerelease.isEmpty }

    /// Nil for anything that is not a version. The text may come from outside the Mac, so nothing is guessed:
    /// one to three numbers, then at most a hyphen and dot-separated words of letters, digits and hyphens.
    public init?(_ text: String) {
        var rest = Substring(text.trimmingCharacters(in: .whitespacesAndNewlines))
        guard rest.count <= Self.longest else { return nil }
        if rest.first == "v" || rest.first == "V" { rest = rest.dropFirst() }
        // Build details after a plus say nothing about which version is newer.
        if let plus = rest.firstIndex(of: "+") {
            guard rest.index(after: plus) != rest.endIndex else { return nil }
            rest = rest[..<plus]
        }
        var words: [String] = []
        if let hyphen = rest.firstIndex(of: "-") {
            words = rest[rest.index(after: hyphen)...].split(separator: ".", omittingEmptySubsequences: false).map(String.init)
            guard words.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy(Self.isWordByte) }) else { return nil }
            rest = rest[..<hyphen]
        }
        let numbers = rest.split(separator: ".", omittingEmptySubsequences: false).map(Self.number)
        guard (1...3).contains(numbers.count), !numbers.contains(nil) else { return nil }
        major = numbers[0] ?? 0
        minor = numbers.count > 1 ? numbers[1] ?? 0 : 0
        patch = numbers.count > 2 ? numbers[2] ?? 0 : 0
        prerelease = words
    }

    /// A tag longer than this is not a version anybody wrote.
    private static let longest = 64

    /// Plain digits only: `Int` alone would also take a sign, and digits from other scripts.
    private static func number(_ text: Substring) -> Int? {
        guard !text.isEmpty, text.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        return Int(text)
    }

    private static func isWordByte(_ byte: UInt8) -> Bool {
        (48...57).contains(byte) || (65...90).contains(byte) || (97...122).contains(byte) || byte == 45
    }

    public var description: String {
        let core = "\(major).\(minor).\(patch)"
        return prerelease.isEmpty ? core : core + "-" + prerelease.joined(separator: ".")
    }

    public static func < (lhs: ReleaseVersion, rhs: ReleaseVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }
        // With the same three numbers a pre-release comes first, and two pre-releases go word by word.
        if lhs.prerelease.isEmpty || rhs.prerelease.isEmpty { return !lhs.prerelease.isEmpty && rhs.prerelease.isEmpty }
        for (left, right) in zip(lhs.prerelease, rhs.prerelease) where left != right {
            switch (number(Substring(left)), number(Substring(right))) {
            case let (l?, r?): return l < r
            // A number comes before a word.
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return left < right
            }
        }
        return lhs.prerelease.count < rhs.prerelease.count
    }
}

/// What the update check decides: which release is newer, when to ask again, and what Knurl may say it knows.
/// The request and the clock belong to the app; nothing here reaches outside.
public enum UpdateCheck {
    /// Knurl asks by itself this often, and no more.
    public static let interval: TimeInterval = 24 * 60 * 60
    /// "Up to date" is a claim about now, so it is made only this long after GitHub last gave an answer.
    public static let freshness: TimeInterval = 2 * interval

    /// The tag of the newest release, from GitHub's answer to `releases/latest`. Nil for any other answer.
    public static func tag(inLatestRelease answer: Data) -> String? {
        struct Release: Decodable {
            let tag_name: String
        }
        return (try? JSONDecoder().decode(Release.self, from: answer))?.tag_name
    }

    /// The version to offer: the one `tag` names, if it is a release and newer than the one running.
    /// A pre-release is never offered, and a copy that cannot read its own version is offered nothing.
    public static func newer(tag: String, than running: String) -> ReleaseVersion? {
        guard let latest = ReleaseVersion(tag), !latest.isPrerelease, let own = ReleaseVersion(running), own < latest else {
            return nil
        }
        return latest
    }

    /// Whether a reply that sends the question on to another address may be followed there. GitHub answers for a
    /// repository that was renamed or moved with its new address, on the host that was asked. Nothing else is
    /// followed: the question goes to the host it was written for, over an encrypted line, and to nobody else.
    public static func mayFollow(from asked: URL, to next: URL) -> Bool {
        func door(_ address: URL) -> String? {
            guard address.scheme?.lowercased() == "https", let host = address.host?.lowercased(), !host.isEmpty else { return nil }
            return "\(host):\(address.port ?? 443)"
        }
        guard let askedAt = door(asked) else { return false }
        return door(next) == askedAt
    }

    /// Whether it is time to ask again. A last time in the future means the clock was set back: ask.
    public static func isDue(lastAsked: Date?, now: Date) -> Bool {
        guard let lastAsked else { return true }
        let since = now.timeIntervalSince(lastAsked)
        return since < 0 || since >= interval
    }

    public enum Standing: Equatable, Sendable {
        /// No answer yet, or none recent enough to go by.
        case unknown
        case upToDate
        case available(ReleaseVersion)
    }

    /// What Knurl knows, from the tag GitHub last gave and when it gave it.
    public static func standing(latest tag: String?, answered: Date?, now: Date, running: String) -> Standing {
        guard let tag, ReleaseVersion(tag) != nil, ReleaseVersion(running) != nil else { return .unknown }
        // A release that was out is still out, however long ago GitHub said so.
        if let newer = newer(tag: tag, than: running) { return .available(newer) }
        guard let answered, (0...freshness).contains(now.timeIntervalSince(answered)) else { return .unknown }
        return .upToDate
    }
}
