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

/// What may be drawn above the lock screen, where whoever stands in front of the Mac sees it.
@Suite struct WhatMayShowAboveTheLockScreen {
    @Test func anOverlayFitForItOnALitLockScreenOfThisAccount() {
        #expect(LockScreen.mayCarryOverlay(fit: true, locked: true, accountOnScreen: true, displayLit: true))
    }

    // Any one of the four missing is enough, whatever the other three say.
    @Test(arguments: 0..<15) func nothingInAnyOtherState(_ state: Int) {
        let (fit, locked, accountOnScreen, displayLit) = (state & 1 != 0, state & 2 != 0, state & 4 != 0, state & 8 != 0)
        #expect(LockScreen.mayCarryOverlay(fit: fit, locked: locked, accountOnScreen: accountOnScreen, displayLit: displayLit) == false)
    }

    // Every overlay on the desktop asks this too, and each answer is a question to macOS.
    @Test func nothingMoreIsAskedAfterANo() {
        var asked = 0
        func answer(_ yes: Bool) -> Bool {
            asked += 1
            return yes
        }
        #expect(LockScreen.mayCarryOverlay(fit: true, locked: answer(false), accountOnScreen: answer(true), displayLit: answer(true)) == false)
        #expect(asked == 1)
    }
}
