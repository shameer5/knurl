import Testing
@testable import KnurlCore

// Taken for another copy's when it is this copy's own, a password is removed and has to be typed in again. So
// there is one answer that says whose it is, and every other one leaves it where it is.
@Suite struct WhatBecomesOfASavedPassword {
    private let refused: Int32 = -25293 // errSecAuthFailed

    @Test func oneThatAnUnlockedKeychainRefusesIsAnotherCopys() {
        #expect(SavedPassword.isAnotherCopys(status: refused, keychainUnlocked: true))
    }

    // A locked keychain gives the same answer for every password in it, this copy's own among them.
    @Test func oneThatALockedKeychainRefusesMayBeThisCopysOwn() {
        #expect(SavedPassword.isAnotherCopys(status: refused, keychainUnlocked: false) == false)
    }

    @Test func soMayOneWhoseKeychainWillNotSayWhetherItIsLocked() {
        #expect(SavedPassword.isAnotherCopys(status: refused, keychainUnlocked: nil) == false)
    }

    @Test(arguments: [
        0, // it was read
        -25300, // errSecItemNotFound: there is none
        -25308, -25315, // errSecInteractionNotAllowed, errSecInteractionRequired: the keychain would have to ask
        -25291, -25294, -25307, // no keychain to be had, or not this one
        -25244, // errSecInvalidOwnerEdit: what deleting another copy's item gets, not reading it
        -128, // errSecUserCanceled
        -25292, 25293, -1, 1, .min, .max, // numbers nobody expects
    ])
    func noOtherAnswerSaysThatItIsAnotherCopys(_ status: Int32) {
        for unlocked in [true, false, nil] {
            #expect(SavedPassword.isAnotherCopys(status: status, keychainUnlocked: unlocked) == false)
        }
    }
}

// What is in the way when the password cannot be read, for Settings to say. Told to enter it again, somebody throws
// away the one that is saved. So that is said only of one this copy cannot read from a keychain known to be unlocked.
@Suite struct WhatKeepsASavedPasswordFromBeingRead {
    /// Every answer but "there is none": refused, two that would have to ask, no keychain to be had, read but no
    /// text, and a number nobody expects.
    static let answers: [Int32] = [-25293, -25308, -25315, -25291, 0, 1]

    // The number is the one another copy's password gets, and this copy's own may well be in there.
    @Test(arguments: answers) func inALockedKeychainItIsTheLock(_ status: Int32) {
        #expect(SavedPassword.obstacle(status: status, keychainUnlocked: false) == .locked)
    }

    @Test(arguments: answers) func aKeychainThatWillNotSayCountsAsLockedHereToo(_ status: Int32) {
        #expect(SavedPassword.obstacle(status: status, keychainUnlocked: nil) == .locked)
    }

    @Test(arguments: answers) func inAnUnlockedKeychainItIsThePassword(_ status: Int32) {
        #expect(SavedPassword.obstacle(status: status, keychainUnlocked: true) == .unreadable)
    }

    // errSecItemNotFound. There is no item then whose keychain could be asked, so that is usually nil.
    @Test func whereNoneIsSavedThatIsAllThereIsToSay() {
        for unlocked in [nil, true, false] {
            #expect(SavedPassword.obstacle(status: -25300, keychainUnlocked: unlocked) == .missing)
        }
    }
}
