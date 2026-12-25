import XCTest
@testable import CatBreak

@MainActor
final class Session {
    private let suite = "CatBreak.Tests." + UUID().uuidString
    let settings: SettingsStore
    var time = Date(timeIntervalSince1970: 1_700_000_000)
    var busy = false
    var checks = 0
    var starts = 0
    var ends = 0
    var warnings: [Int] = []
    lazy var timer: TimerManager = {
        let value = TimerManager(settingsStore: settings, now: { [unowned self] in self.time },
                                 microphoneActive: { [unowned self] in
            self.checks += 1
            return self.busy
        })
        value.onWarning = { [unowned self] in self.warnings.append(self.timer.secondsToLimit) }
        value.onBreakStarted = { [unowned self] in self.starts += 1 }
        value.onBreakEnded = { [unowned self] in self.ends += 1 }
        return value
    }()

    init(limit: Int = 3600, duration: Int = 300, detect: Bool = true) {
        settings = SettingsStore(defaults: UserDefaults(suiteName: suite)!)
        settings.usageLimitSeconds = limit
        settings.breakDurationSeconds = duration
        settings.enableSensitiveAppDetection = detect
        timer.recordUserActivity()
    }

    func advance(_ seconds: Int, active: Bool = true) {
        for _ in 0..<seconds {
            time.addTimeInterval(1)
            if active { timer.recordUserActivity() }
            timer.tick()
        }
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }
}

@MainActor final class TimerTests: XCTestCase {
    func testShortCycleDoesNotImmediatelyWarn() async {
        let s = Session(limit: 60)
        s.advance(1)
        XCTAssertFalse(s.timer.isWarning)
        s.advance(58)
        XCTAssertEqual(s.warnings, [6])
    }

    func testChangesAreForNextCycle() async {
        let s = Session()
        s.advance(2700)
        s.settings.usageLimitSeconds = 1800
        s.settings.breakDurationSeconds = 10
        XCTAssertEqual(s.timer.secondsToLimit, 900)
        s.advance(900)
        XCTAssertEqual(s.timer.breakRemainingSeconds, 300)
        s.advance(300, active: false)
        s.timer.recordUserActivity()
        XCTAssertEqual(s.timer.secondsToLimit, 1800)
    }

    func testIdleClockHasOneOrigin() async {
        let s = Session()
        s.advance(3360)
        s.advance(181, active: false)
        XCTAssertEqual(s.timer.state, .paused)
        s.advance(479, active: false)
        XCTAssertEqual(s.timer.state, .idle)
        s.advance(1)
        XCTAssertGreaterThanOrEqual(s.timer.secondsToLimit, 3599)
    }

    func testDisabledDetectionAlsoAppliesDuringBreak() async {
        let s = Session(limit: 60, detect: false)
        s.advance(60)
        s.busy = true
        s.advance(5)
        XCTAssertEqual(s.timer.state, .breaking)
        XCTAssertEqual(s.timer.breakRemainingSeconds, 295)
        XCTAssertEqual(s.checks, 0)
    }

    func testNoAutomaticSecondBreakWithoutInput() async {
        let s = Session(limit: 60, duration: 10)
        s.advance(60)
        s.advance(150, active: false)
        XCTAssertEqual(s.starts, 1)
        XCTAssertEqual(s.ends, 1)
        XCTAssertEqual(s.timer.state, .idle)
    }

    func testListeningAndTakingNotesBothGetGraceTime() async {
        for active in [true, false] {
            let s = Session()
            s.advance(3299)
            s.busy = true
            s.advance(840, active: active)
            XCTAssertTrue(s.timer.isInSensitiveApp)
            XCTAssertEqual(s.starts, 0)
            s.busy = false
            s.advance(10)
            XCTAssertTrue(s.timer.isDeferred)
            s.advance(10)
            XCTAssertEqual(s.starts, 0)
            XCTAssertTrue((50...60).contains(s.timer.secondsToLimit))
            s.advance(60)
            XCTAssertEqual(s.starts, 1)
        }
    }

    func testCallInterruptionPreservesRemainingTime() async {
        let s = Session(limit: 60)
        s.advance(60)
        s.busy = true
        s.advance(5)
        XCTAssertEqual(s.ends, 1)
        XCTAssertEqual(s.timer.breakRemainingSeconds, 295)
        s.busy = false
        s.advance(20)
        XCTAssertTrue(s.timer.inGrace)
        s.advance(s.timer.secondsToLimit)
        XCTAssertEqual(s.starts, 2)
        XCTAssertEqual(s.timer.breakRemainingSeconds, 295)
    }

    func testShortAbsenceDoesNotStartBreakOnEmptyDesk() async {
        let s = Session()
        s.advance(3540)
        s.advance(90, active: false)
        XCTAssertEqual(s.starts, 0)
        s.advance(1)
        XCTAssertGreaterThan(s.timer.secondsToLimit, 0)
    }

    func testMalformedPreferencesCannotCauseUnboundedOverlay() async {
        let suite = "CatBreak.Tests." + UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        prefs.set(Int.max, forKey: "breakDurationSeconds")
        prefs.set(1, forKey: "usageLimitSeconds")
        let settings = SettingsStore(defaults: prefs)
        XCTAssertEqual(settings.breakDurationSeconds, 1200)
        XCTAssertEqual(settings.usageLimitSeconds, 60)
    }

    func testWarningsDoNotRepeatWhenInputSignalFlaps() async {
        let s = Session()
        s.advance(3300)
        for signal in [true, false, true, false] {
            s.busy = signal
            s.advance(10)
        }
        XCTAssertEqual(s.warnings, [300])
    }

    func testDelayedTickDoesNotStretchBreak() async {
        let s = Session(limit: 60)
        s.advance(60)
        s.time.addTimeInterval(299.25)
        s.timer.tick()
        XCTAssertEqual(s.timer.breakRemainingSeconds, 1)
        s.time.addTimeInterval(0.75)
        s.timer.tick()
        XCTAssertEqual(s.ends, 1)
    }

    func testEarlyBreakCancelsOldDeadline() async {
        let s = Session(duration: 10)
        s.advance(3540)
        s.timer.takeBreak()
        XCTAssertEqual(s.starts, 1)
        s.advance(10, active: false)
        s.advance(60)
        XCTAssertEqual(s.starts, 1)
        XCTAssertTrue(s.timer.secondsToLimit > 3500)
    }

    func testSnoozeIsOptInAndOnlyAppliesOnce() async {
        let s = Session()
        s.advance(3300)
        s.timer.snooze()
        XCTAssertEqual(s.timer.secondsToLimit, 300)
        s.settings.allowSnooze = true
        s.timer.snooze()
        XCTAssertEqual(s.timer.secondsToLimit, 420)
        s.advance(120)
        s.timer.snooze()
        XCTAssertEqual(s.timer.secondsToLimit, 300)
        XCTAssertEqual(s.settings.usageLimitSeconds, 3600)
    }

    func testPresentationExpiryWaitsForMicrophone() async {
        let s = Session(limit: 60)
        s.timer.togglePresentation()
        s.advance(1799, active: false)
        XCTAssertEqual(s.timer.presentationRemaining, 1)
        s.busy = true
        s.advance(10)
        XCTAssertEqual(s.timer.presentationRemaining, 0)
        XCTAssertTrue(s.timer.isDeferred)
        XCTAssertEqual(s.starts, 0)
        s.busy = false
        s.advance(20)
        XCTAssertTrue(s.timer.inGrace)
    }

    func testManualEndOfOverdueProtectionGivesGrace() async {
        let s = Session(limit: 60)
        s.timer.togglePresentation()
        s.advance(65)
        s.timer.togglePresentation()
        XCTAssertEqual(s.timer.secondsToLimit, 60)
        XCTAssertFalse(s.timer.isProtected)
    }

    func testSleepCanSatisfyBreakWithoutCountingWork() async {
        let s = Session()
        s.advance(2400)
        s.timer.suspend()
        s.time.addTimeInterval(30)
        s.timer.resume()
        s.timer.recordUserActivity()
        XCTAssertEqual(s.timer.secondsToLimit, 1200)
        s.timer.suspend()
        s.time.addTimeInterval(300)
        s.timer.resume()
        XCTAssertEqual(s.timer.state, .idle)
        XCTAssertEqual(s.timer.secondsToLimit, 3600)
    }


    func testDelayedActivityAndClockCallbacksAgreeAtIdleBoundaries() async {
        for seconds in [180, 240, 599, 600, 601] {
            for tickFirst in [false, true] {
                let s = Session()
                s.advance(1500)
                s.time.addTimeInterval(Double(seconds))
                if tickFirst { s.timer.tick() }
                s.timer.recordUserActivity()
                s.timer.tick()
                XCTAssertEqual(s.timer.elapsedSeconds, seconds >= 600 ? 0 : 1680)
                XCTAssertEqual(s.timer.state, .monitoring)
            }
        }
    }

    func testInputBeforeDelayedTickDoesNotCoverReturningUser() async {
        let s = Session()
        s.advance(3480)
        s.time.addTimeInterval(240)
        s.timer.recordUserActivity()
        s.timer.tick()
        XCTAssertEqual(s.starts, 0)
        XCTAssertEqual(s.timer.secondsToLimit, 60)
    }

    func testProtectionEndingJustBeforeLimitLeavesTimeToSave() async {
        let s = Session()
        s.advance(3580)
        s.timer.togglePresentation()
        s.advance(19)
        s.timer.togglePresentation()
        s.advance(1)
        XCTAssertEqual(s.starts, 0)
        XCTAssertEqual(s.timer.secondsToLimit, 59)
    }


    func testSignalFlapsAfterLimitDoNotSendMultipleGraceWarnings() async {
        let s = Session(limit: 60)
        s.busy = true
        s.advance(65)
        for signal in [false, true, false, true, false] {
            s.busy = signal
            s.advance(10)
        }
        XCTAssertEqual(s.warnings, [])
        s.advance(10)
        XCTAssertEqual(s.warnings, [60])
    }

    func testManualInterruptionSettlesPendingTick() async {
        for elapsed in [20, 300, 301] {
            let s = Session()
            s.timer.takeBreak()
            s.time.addTimeInterval(Double(elapsed))
            s.timer.interruptBreak()
            XCTAssertEqual(s.timer.breakRemainingSeconds, elapsed == 20 ? 280 : 0)
            XCTAssertEqual(s.timer.state, elapsed == 20 ? .warning : .idle)
        }
    }

}
