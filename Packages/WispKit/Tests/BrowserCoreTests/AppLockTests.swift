import Foundation
import Testing
@testable import BrowserCore

@Suite("Touch ID lock")
struct AppLockTests {
    let work = LockKey.space(UUID())
    let start = Date(timeIntervalSinceReferenceDate: 1000)

    @Test func everythingStartsLocked() {
        var state = AppLockState()
        #expect(state.isLocked(work))
        #expect(state.isLocked(.privateWindows))
        state.unlock(work)
        #expect(!state.isLocked(work))
        #expect(state.isLocked(.privateWindows))
        state.lockAll()
        #expect(state.isLocked(work))
    }

    @Test func locksAfterTimeAway() {
        var state = AppLockState()
        state.unlock(work)
        let r11 = state.leftWisp(at: start, delay: .fiveMinutes)
        #expect(!r11)
        let r1 = state.cameBack(at: start.addingTimeInterval(299), delay: .fiveMinutes)
        #expect(!r1)
        #expect(!state.isLocked(work))
        _ = state.leftWisp(at: start, delay: .fiveMinutes)
        let r2 = state.cameBack(at: start.addingTimeInterval(300), delay: .fiveMinutes)
        #expect(r2)
        #expect(state.isLocked(work))
    }

    @Test func rightAwayAndOnlyWhenTheMacLocks() {
        var state = AppLockState()
        state.unlock(work)
        let r12 = state.leftWisp(at: start, delay: .immediately)
        #expect(r12)
        #expect(state.isLocked(work))

        state.unlock(work)
        _ = state.leftWisp(at: start, delay: .onlyWhenMacLocks)
        let r3 = state.cameBack(at: start.addingTimeInterval(86_400), delay: .onlyWhenMacLocks)
        #expect(!r3)
        #expect(!state.isLocked(work))
    }

    @Test func comingBackWithoutLeavingDoesNothing() {
        var state = AppLockState()
        state.unlock(work)
        let r13 = state.cameBack(at: start, delay: .immediately)
        #expect(!r13)
        #expect(!state.isLocked(work))
    }

    @Test func savedWithTheSettings() throws {
        var settings = BrowserSettings()
        settings.lock.lockPrivateWindows = true
        settings.lock.relock = .oneMinute
        var space = Space(name: "Work")
        space.isLocked = true
        settings.spaces = [space]
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.lock == settings.lock)
        #expect(decoded.spaces.first?.isLocked == true)
        let old = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        #expect(!old.lock.lockPrivateWindows && old.lock.relock == .fiveMinutes)
        let oldSpace = try JSONDecoder().decode(Space.self, from: Data(#"{"id":"5A1E0000-0000-4000-8000-000000000001","name":"Home","icon":"wisp.home"}"#.utf8))
        #expect(!oldSpace.isLocked)
    }
}
