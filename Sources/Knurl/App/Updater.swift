import AppKit
import KnurlCore

/// Asks GitHub which version of Knurl is the newest, and remembers the answer. This is the only code in Knurl
/// that uses the network: one question to one address, with nothing in it about the Mac or who uses it.
/// Nothing is downloaded and nothing is installed; a newer version is fetched by hand, in the browser.
/// Main thread only.
final class Updater: ObservableObject {
    static let shared: Updater = {
        #if DEBUG
        // `--pretend-update 9.0.0` answers every check with that version, to see how an update shows.
        // GitHub is not asked, and nothing is saved.
        let arguments = CommandLine.arguments
        if let flag = arguments.firstIndex(of: "--pretend-update"), arguments.indices.contains(flag + 1) {
            return Updater(defaults: nil, running: ReleaseVersion(ownVersion) == nil ? "0.0.0" : ownVersion,
                           ask: canned(arguments[flag + 1]))
        }
        #endif
        return Updater(defaults: .standard)
    }()

    /// The one address Knurl ever asks.
    static let latestRelease = URL(string: "https://api.github.com/repos/shameer5/knurl/releases/latest")!
    /// Where a newer version is fetched, in the browser. Fixed: no address out of GitHub's answer is ever opened.
    static let downloadPage = URL(string: "https://github.com/shameer5/knurl/releases/latest")!
    /// The version that is running. A build that was not made by the build script has none, and reads "dev".
    static let ownVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"

    /// Takes a question to GitHub, and hands the answer to the errand on the main thread.
    typealias Ask = (Errand) -> Void

    @Published private(set) var standing = UpdateCheck.Standing.unknown
    /// The question that is out, while one is.
    @Published private var out: Errand?
    var isAsking: Bool { out != nil }
    /// The last question got no answer that names a version.
    @Published private(set) var cameBackEmpty = false
    /// Called after any of the above changes, for what cannot observe this object.
    var onChange: (() -> Void)?

    let running: String
    private let defaults: UserDefaults?
    private let now: () -> Date
    private let ask: Ask
    private var allowed: () -> Bool = { false }
    private var timer: Timer?

    /// The tag GitHub last gave, when it gave it, and when Knurl last asked. All that is kept.
    private var latest: String? { didSet { defaults?.set(latest, forKey: "updateLatest") } }
    private var answered: Date? { didSet { defaults?.set(answered, forKey: "updateAnswered") } }
    private var asked: Date? { didSet { defaults?.set(asked, forKey: "updateAsked") } }

    /// Pass nil for one that never saves, for snapshots and self-tests. `ask` stands in for GitHub there.
    init(defaults: UserDefaults?, running: String = Updater.ownVersion, now: @escaping () -> Date = Date.init,
         ask: @escaping Ask = Updater.askGitHub) {
        self.defaults = defaults
        self.running = running
        self.now = now
        self.ask = ask
        latest = defaults?.string(forKey: "updateLatest")
        answered = defaults?.object(forKey: "updateAnswered") as? Date
        asked = defaults?.object(forKey: "updateAsked") as? Date
        refresh()
    }

    /// Starts asking once a day, for as long as `allowed` says the switch in Settings is on.
    func watch(allowed: @escaping () -> Bool) {
        self.allowed = allowed
        // ponytail: a look at the clock every hour, not a timer set for the exact moment. It survives sleep and a
        // changed clock with no code of its own, and a look that finds nothing due costs nothing.
        let timer = Timer(timeInterval: 60 * 60, repeats: true) { [weak self] _ in self?.checkIfDue() }
        timer.tolerance = 5 * 60
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        checkIfDue()
    }

    /// Asks if the daily check is on and a day has gone by since the last question. If it is off, a daily question
    /// that is still out is called off. Safe to call often.
    func checkIfDue() {
        refresh()
        guard allowed() else { return callOffDaily() }
        guard UpdateCheck.isDue(lastAsked: asked, now: now()) else { return }
        check(byHand: false)
    }

    /// It still counts as the day's question: whether it had reached GitHub already, nobody can tell.
    private func callOffDaily() {
        guard let errand = out, !errand.byHand else { return }
        errand.callOff()
        out = nil
        onChange?()
    }

    /// Asks now, whatever the switch says. `done` hears whether GitHub named a version.
    /// A copy that cannot read its own version has nothing to compare an answer with, so it does not ask.
    func check(then done: ((Bool) -> Void)? = nil) {
        check(byHand: true, then: done)
    }

    private func check(byHand: Bool, then done: ((Bool) -> Void)? = nil) {
        guard !isAsking, ReleaseVersion(running) != nil else {
            done?(false)
            return
        }
        let errand = Errand(byHand: byHand) { [weak self] answer in
            guard let self else { return }
            // Only a tag that reads as a version is kept. Anything else is no answer.
            let tag = answer.flatMap(UpdateCheck.tag(inLatestRelease:)).flatMap { ReleaseVersion($0) == nil ? nil : $0 }
            if let tag {
                latest = tag
                answered = now()
            }
            cameBackEmpty = tag == nil
            out = nil
            if !refresh() { onChange?() }
            done?(tag != nil)
        }
        out = errand
        asked = now()
        onChange?()
        ask(errand)
    }

    func openDownloadPage() {
        NSWorkspace.shared.open(Self.downloadPage)
    }

    /// Works out afresh what is known. Time alone changes it: "up to date" stops being said on an old answer.
    @discardableResult
    private func refresh() -> Bool {
        let fresh = UpdateCheck.standing(latest: latest, answered: answered, now: now(), running: running)
        guard fresh != standing else { return false }
        standing = fresh
        onChange?()
        return true
    }
}

// MARK: - The question

extension Updater {
    /// One question on its way to GitHub, until it is answered or called off.
    final class Errand {
        /// Somebody asked for it and is watching. If not, it is the daily one.
        let byHand: Bool
        /// Seconds the question may take in all, a wait for the network included. Choices of feel, not measured.
        /// By hand five: short enough to sit through, and a Mac opened a moment ago still gets a little time to find
        /// its network. The daily one may fall in the moment a Mac wakes, and nobody is waiting for it.
        var patience: TimeInterval
        /// Stops whatever is carrying the question. Set by what carries it.
        var stop: () -> Void = {}
        private var hear: ((Data?) -> Void)?

        init(byHand: Bool, hear: @escaping (Data?) -> Void) {
            self.byHand = byHand
            patience = byHand ? 5 : 120
            self.hear = hear
        }

        /// The body of the reply, or nil for none.
        func answer(_ body: Data?) { hear?(body) }

        /// No answer is heard after this, and a question that has not gone out yet never does.
        func callOff() {
            hear = nil
            stop()
        }
    }

    /// The question, whole. Left alone, `URLSession` would add the macOS version and the user's languages; these
    /// fixed lines take their place, so every copy of Knurl asks in exactly the same words.
    static let question: URLRequest = {
        var request = URLRequest(url: latestRelease, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue("Knurl", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        return request
    }()

    static func askGitHub(_ errand: Errand) {
        send(question, for: errand)
    }

    /// Sends one request and hands back the body of a 200 reply, on the main thread.
    /// No cookies, no cache and no saved credentials: nothing is carried from one question to the next.
    static func send(_ request: URLRequest, for errand: Errand, over quiet: URLSessionConfiguration = .ephemeral) {
        quiet.httpCookieStorage = nil
        quiet.httpShouldSetCookies = false
        quiet.urlCredentialStorage = nil
        quiet.urlCache = nil
        // A Mac that has just woken has no network for a moment. Waiting for it keeps the day's question from being lost.
        quiet.waitsForConnectivity = true
        quiet.timeoutIntervalForResource = errand.patience
        let session = URLSession(configuration: quiet, delegate: StaysWithTheHostAsked(), delegateQueue: nil)
        let task = session.dataTask(with: request) { data, response, _ in
            let answer = (response as? HTTPURLResponse)?.statusCode == 200 ? data : nil
            DispatchQueue.main.async { errand.answer(answer) }
        }
        errand.stop = task.cancel
        task.resume()
        session.finishTasksAndInvalidate()
    }
}

extension Updater {
    /// Where the question goes when a reply sends it on: to the host that was asked, or nowhere.
    static func sentOn(_ asked: URLRequest?, to next: URLRequest) -> URLRequest? {
        guard let from = asked?.url, let to = next.url, UpdateCheck.mayFollow(from: from, to: to) else { return nil }
        return next
    }

    /// Left alone, `URLSession` follows a reply that sends it on wherever that leads, and the fixed question
    /// with it. Stopped here, the reply that tried is all there is, and it is no answer.
    private final class StaysWithTheHostAsked: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(Updater.sentOn(task.originalRequest, to: request))
        }
    }
}

#if DEBUG
extension Updater {
    /// Stands in for GitHub with an answer that names `tag` as the latest release, or with no answer at all.
    static func canned(_ tag: String?) -> Ask {
        { errand in errand.answer(tag.map { Data(#"{"tag_name":"\#($0)"}"#.utf8) }) }
    }

    /// A fixed state, for snapshots. It never asks GitHub and never saves.
    static func preview(_ standing: UpdateCheck.Standing = .upToDate, running: String = "0.1.0") -> Updater {
        switch standing {
        case .unknown: return Updater(defaults: nil, running: running, ask: canned(nil))
        case .upToDate:
            let updater = Updater(defaults: nil, running: running, ask: canned(running))
            updater.check()
            return updater
        case let .available(version):
            let updater = Updater(defaults: nil, running: running, ask: canned(version.description))
            updater.check()
            return updater
        }
    }
}
#endif
