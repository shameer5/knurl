import Testing
@testable import KnurlCore

@Suite struct WhichProgramIsTheLockScreen {
    private let itsPlace = "/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow"

    @Test func macOSsOwnLockScreenIsTheLockScreen() {
        #expect(LockScreen.isReal(identifier: "com.apple.loginwindow", executable: itsPlace))
    }

    // Any app may give itself that name. The password is typed to the lock screen's process, so a name is not enough.
    @Test(arguments: [
        "/Applications/Lock.app/Contents/MacOS/loginwindow",
        "/Applications/loginwindow.app/Contents/MacOS/loginwindow",
        "/private/tmp/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow",
        "/Volumes/Untitled/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow",
        "/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow/",
        "/system/library/coreservices/loginwindow.app/contents/macos/loginwindow",
        "System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow",
        "",
    ])
    func anAppThatOnlyCallsItselfTheLockScreenIsNot(_ place: String) {
        #expect(LockScreen.isReal(identifier: "com.apple.loginwindow", executable: place) == false)
    }

    @Test func oneWhosePlaceCannotBeReadIsNot() {
        #expect(LockScreen.isReal(identifier: "com.apple.loginwindow", executable: nil) == false)
    }

    @Test func anotherNameInThatPlaceIsNot() {
        #expect(LockScreen.isReal(identifier: "com.example.lock", executable: itsPlace) == false)
        #expect(LockScreen.isReal(identifier: nil, executable: itsPlace) == false)
    }
}
