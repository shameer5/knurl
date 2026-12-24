import Foundation
import Testing
@testable import KnurlCore

@Suite struct ReleaseVersions {
    @Test func aTagIsReadWithOrWithoutItsV() {
        #expect(ReleaseVersion("0.1.0")?.description == "0.1.0")
        #expect(ReleaseVersion("v0.1.0")?.description == "0.1.0")
        #expect(ReleaseVersion("V1.2.3")?.description == "1.2.3")
        #expect(ReleaseVersion(" v0.2.0\n")?.description == "0.2.0")
    }

    @Test func itsThreeNumbersAreReadAsNumbers() throws {
        let version = try #require(ReleaseVersion("v12.0.34"))
        #expect(version.major == 12)
        #expect(version.minor == 0)
        #expect(version.patch == 34)
        #expect(!version.isPrerelease)
    }

    @Test func aMissingNumberCountsAsZero() {
        #expect(ReleaseVersion("0.2")?.description == "0.2.0")
        #expect(ReleaseVersion("3")?.description == "3.0.0")
    }

    @Test func aPreReleaseKeepsItsParts() throws {
        let version = try #require(ReleaseVersion("v1.0.0-beta.2"))
        #expect(version.isPrerelease)
        #expect(version.prerelease == ["beta", "2"])
        #expect(version.description == "1.0.0-beta.2")
    }

    @Test func buildDetailsAfterAPlusAreDropped() {
        #expect(ReleaseVersion("1.2.3+20261222")?.description == "1.2.3")
        #expect(ReleaseVersion("1.2.3-rc.1+abc")?.description == "1.2.3-rc.1")
    }

    @Test(arguments: [
        "", " ", "v", "latest", "nightly", "release-2", "1.2.3.4", "1..2", ".1.2", "1.2.", "1.2.x", "-1.2.3", "1.-2.3",
        "1.2.3-", "1.2.3-beta..1", "1.2.3-.beta", "1.2.3 beta", "1.2.3-béta", "１.２.３", "vv1.2.3", "v 1.2.3",
        "1,2,3", "0x10.1.1", "1e3.0.0", "99999999999999999999.0.0", "1.2.3+", "+1.2.3",
    ])
    func whatIsNotAVersionIsRefused(_ text: String) {
        #expect(ReleaseVersion(text) == nil)
    }

    @Test func aTagOfUnreasonableLengthIsRefused() {
        #expect(ReleaseVersion("1.2.3-" + String(repeating: "a", count: 200)) == nil)
    }

    @Test func numbersAreComparedAsNumbersNotAsText() throws {
        let nine = try #require(ReleaseVersion("0.9.0")), ten = try #require(ReleaseVersion("0.10.0"))
        #expect(nine < ten)
        #expect(try #require(ReleaseVersion("0.10.0")) < #require(ReleaseVersion("0.10.1")))
        #expect(try #require(ReleaseVersion("0.99.99")) < #require(ReleaseVersion("1.0.0")))
        #expect(try !(#require(ReleaseVersion("1.0.0")) < #require(ReleaseVersion("1.0.0"))))
    }

    /// The order the Semantic Versioning text gives as its own example.
    @Test func preReleasesComeBeforeTheirReleaseInTheStandardOrder() throws {
        let inOrder = ["1.0.0-alpha", "1.0.0-alpha.1", "1.0.0-alpha.beta", "1.0.0-beta", "1.0.0-beta.2", "1.0.0-beta.11",
                       "1.0.0-rc.1", "1.0.0"]
        let versions = try inOrder.map { try #require(ReleaseVersion($0)) }
        for (earlier, later) in zip(versions, versions.dropFirst()) {
            #expect(earlier < later, "\(earlier) should come before \(later)")
            #expect(!(later < earlier), "\(later) should not come before \(earlier)")
        }
        #expect(versions.shuffled().sorted() == versions)
    }
}

@Suite struct UpdateOffers {
    @Test func aNewerReleaseIsOffered() {
        #expect(UpdateCheck.newer(tag: "v0.2.0", than: "0.1.0")?.description == "0.2.0")
        #expect(UpdateCheck.newer(tag: "v1.0.0", than: "0.9.9")?.description == "1.0.0")
        #expect(UpdateCheck.newer(tag: "0.10.0", than: "0.9.0")?.description == "0.10.0")
    }

    @Test func theSameOrAnOlderReleaseIsNot() {
        #expect(UpdateCheck.newer(tag: "v0.1.0", than: "0.1.0") == nil)
        #expect(UpdateCheck.newer(tag: "v0.1.0", than: "0.2.0") == nil)
        #expect(UpdateCheck.newer(tag: "0.1", than: "0.1.0") == nil)
    }

    @Test func aPreReleaseIsNeverOffered() {
        #expect(UpdateCheck.newer(tag: "v0.2.0-beta.1", than: "0.1.0") == nil)
        #expect(UpdateCheck.newer(tag: "v9.0.0-rc.1", than: "0.1.0") == nil)
    }

    @Test func someoneRunningAPreReleaseIsOfferedItsRelease() {
        #expect(UpdateCheck.newer(tag: "v0.2.0", than: "0.2.0-beta.1")?.description == "0.2.0")
    }

    @Test(arguments: ["", "latest", "v", "1.2.3.4", "0.2.0 ; rm -rf", "<script>"])
    func aTagThatIsNotAVersionOffersNothing(_ tag: String) {
        #expect(UpdateCheck.newer(tag: tag, than: "0.1.0") == nil)
    }

    /// A build that was not made by the build script has no version: it reads as "dev".
    @Test func aCopyThatDoesNotKnowItsOwnVersionIsOfferedNothing() {
        #expect(UpdateCheck.newer(tag: "v0.2.0", than: "dev") == nil)
        #expect(UpdateCheck.newer(tag: "v0.2.0", than: "") == nil)
    }
}

@Suite struct GitHubAnswers {
    private func answer(_ text: String) -> Data { Data(text.utf8) }

    @Test func theTagIsReadFromTheAnswer() {
        let body = #"{"url":"https://api.github.com/repos/shameer5/knurl/releases/1","tag_name":"v0.1.0","name":"Knurl 0.1.0","draft":false,"prerelease":false,"assets":[{"name":"Knurl-0.1.0.dmg","size":1930693}]}"#
        #expect(UpdateCheck.tag(inLatestRelease: answer(body)) == "v0.1.0")
    }

    @Test(arguments: [
        "", "not json", "[]", "null", "42", #""v0.2.0""#, "{}", #"{"tag_name":null}"#, #"{"tag_name":7}"#,
        #"{"tag_name":["v0.2.0"]}"#, #"{"message":"API rate limit exceeded"}"#, #"{"tag_name":"v0.2.0""#,
    ])
    func anAnswerThatIsNotAReleaseGivesNoTag(_ body: String) {
        #expect(UpdateCheck.tag(inLatestRelease: answer(body)) == nil)
    }
}

@Suite struct UpdateTiming {
    private let noon = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private func hours(_ count: Double) -> TimeInterval { count * 3600 }

    @Test func aCopyThatNeverAskedIsDue() {
        #expect(UpdateCheck.isDue(lastAsked: nil, now: noon))
    }

    @Test func itIsNotDueAgainWithinTheDay() {
        #expect(!UpdateCheck.isDue(lastAsked: noon, now: noon))
        #expect(!UpdateCheck.isDue(lastAsked: noon, now: noon + hours(1)))
        #expect(!UpdateCheck.isDue(lastAsked: noon, now: noon + hours(24) - 1))
    }

    @Test func itIsDueOnceADayHasPassed() {
        #expect(UpdateCheck.isDue(lastAsked: noon, now: noon + hours(24)))
        #expect(UpdateCheck.isDue(lastAsked: noon, now: noon + hours(24 * 30)))
    }

    /// A clock that was set back must not put the next check years away.
    @Test func aLastTimeInTheFutureCountsAsDue() {
        #expect(UpdateCheck.isDue(lastAsked: noon + hours(48), now: noon))
    }
}

@Suite struct UpdateStanding {
    private let noon = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private func hours(_ count: Double) -> TimeInterval { count * 3600 }

    @Test func nothingIsKnownBeforeTheFirstAnswer() {
        #expect(UpdateCheck.standing(latest: nil, answered: nil, now: noon, running: "0.1.0") == .unknown)
    }

    @Test func aNewerReleaseIsAvailable() throws {
        let newer = try #require(ReleaseVersion("0.2.0"))
        #expect(UpdateCheck.standing(latest: "v0.2.0", answered: noon, now: noon + hours(1), running: "0.1.0") == .available(newer))
    }

    /// A release that was out last month is still out.
    @Test func aNewerReleaseStaysAvailableHoweverOldTheAnswer() throws {
        let newer = try #require(ReleaseVersion("0.2.0"))
        #expect(UpdateCheck.standing(latest: "v0.2.0", answered: noon, now: noon + hours(24 * 40), running: "0.1.0") == .available(newer))
    }

    @Test func aFreshAnswerWithNothingNewerIsUpToDate() {
        #expect(UpdateCheck.standing(latest: "v0.1.0", answered: noon, now: noon + hours(1), running: "0.1.0") == .upToDate)
        #expect(UpdateCheck.standing(latest: "v0.1.0", answered: noon, now: noon + hours(48), running: "0.1.0") == .upToDate)
        #expect(UpdateCheck.standing(latest: "v0.1.0", answered: noon, now: noon + hours(1), running: "0.3.0") == .upToDate)
    }

    /// "Up to date" is a claim about now. After two days without an answer Knurl stops making it.
    @Test func upToDateIsNotSaidOnAnOldAnswer() {
        #expect(UpdateCheck.standing(latest: "v0.1.0", answered: noon, now: noon + hours(48) + 1, running: "0.1.0") == .unknown)
        #expect(UpdateCheck.standing(latest: "v0.1.0", answered: nil, now: noon, running: "0.1.0") == .unknown)
    }

    @Test func anAnswerDatedInTheFutureIsNotGoneBy() {
        #expect(UpdateCheck.standing(latest: "v0.1.0", answered: noon + hours(5), now: noon, running: "0.1.0") == .unknown)
    }

    @Test func afterUpdatingTheSameAnswerReadsAsUpToDate() {
        #expect(UpdateCheck.standing(latest: "v0.2.0", answered: noon, now: noon + hours(2), running: "0.2.0") == .upToDate)
    }

    @Test func aPreReleaseOnTopChangesNothing() {
        #expect(UpdateCheck.standing(latest: "v0.2.0-rc.1", answered: noon, now: noon + hours(2), running: "0.1.0") == .upToDate)
    }

    @Test func aCopyThatDoesNotKnowItsOwnVersionKnowsNothing() {
        #expect(UpdateCheck.standing(latest: "v0.2.0", answered: noon, now: noon + hours(1), running: "dev") == .unknown)
    }

    @Test func aRememberedTagThatIsNotAVersionKnowsNothing() {
        #expect(UpdateCheck.standing(latest: "latest", answered: noon, now: noon + hours(1), running: "0.1.0") == .unknown)
    }
}

@Suite struct UpdateSetting {
    @Test func checkingIsOnUnlessSwitchedOff() {
        #expect(KnurlSettings().checksForUpdates)
    }

    /// Settings saved by 0.1.0 have no such key.
    @Test func settingsSavedBeforeTheSwitchExistedLoadWithItOn() throws {
        let old = try JSONDecoder().decode(KnurlSettings.self, from: Data(#"{"enabled":false,"showHUD":false}"#.utf8))
        #expect(old.checksForUpdates)
        #expect(!old.enabled)
    }

    @Test func switchingItOffSurvivesSavingAndLoading() throws {
        var settings = KnurlSettings()
        settings.checksForUpdates = false
        let loaded = try JSONDecoder().decode(KnurlSettings.self, from: JSONEncoder().encode(settings))
        #expect(!loaded.checksForUpdates)
    }
}

@Suite struct WhereTheQuestionMayBeSentOn {
    private let asked = URL(string: "https://api.github.com/repos/shameer5/knurl/releases/latest")!

    // GitHub answers for a repository that was renamed or moved with its new address, on the host that was asked.
    @Test func theHostThatWasAskedMaySendItOnToAnotherOfItsPages() throws {
        #expect(UpdateCheck.mayFollow(from: asked, to: try #require(URL(string: "https://api.github.com/repositories/1/releases/latest"))))
        #expect(UpdateCheck.mayFollow(from: asked, to: try #require(URL(string: "https://API.GitHub.com/repositories/1/releases/latest"))))
        #expect(UpdateCheck.mayFollow(from: asked, to: try #require(URL(string: "https://api.github.com:443/repositories/1/releases/latest"))))
    }

    @Test(arguments: [
        "https://example.com/repos/shameer5/knurl/releases/latest",
        // Another host of GitHub's own is still not the one that was asked.
        "https://github.com/shameer5/knurl/releases/latest",
        "https://api.github.com.example.com/releases/latest",
        "https://api.github.com@example.com/releases/latest",
        "https://example.com/?api.github.com",
        // The same host, but not the same door.
        "http://api.github.com/repos/shameer5/knurl/releases/latest",
        "https://api.github.com:8443/repos/shameer5/knurl/releases/latest",
        "ftp://api.github.com/releases/latest",
        "file:///private/etc/hosts",
        "releases/latest",
    ])
    func itIsSentOnToNobodyElse(_ address: String) throws {
        #expect(UpdateCheck.mayFollow(from: asked, to: try #require(URL(string: address))) == false)
    }

    @Test func aQuestionThatWasNotAskedOverAnEncryptedLineIsNotSentOnAtAll() throws {
        let plain = try #require(URL(string: "http://api.github.com/repos/shameer5/knurl/releases/latest"))
        #expect(UpdateCheck.mayFollow(from: plain, to: plain) == false)
    }
}
