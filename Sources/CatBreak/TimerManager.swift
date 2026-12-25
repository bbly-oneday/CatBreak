import Foundation
import Combine

enum TimerState {
    case idle, monitoring, paused, warning, breaking
}

/// One clock for work, deferrals and breaks. A cycle snapshots the two durations
/// on first activity; protection switches remain live throughout the cycle.
@MainActor
final class TimerManager: ObservableObject {
    let settingsStore: SettingsStore
    private let now: () -> Date
    private let microphoneActive: () -> Bool
    private var lastUpdate: Date
    private var lastInput: Date
    private var nextCheck = Date.distantPast
    private var pendingMicRelease = false
    private var sleepStart: Date?
    private var warningSent = false
    private var deadline = 0
    private var breakEnd: Date?
    private var hasSnoozed = false

    @Published private(set) var state: TimerState = .idle
    @Published private(set) var elapsedSeconds = 0
    @Published private(set) var breakRemainingSeconds = 0
    @Published private(set) var isInSensitiveApp = false
    @Published private(set) var presentationRemaining = 0
    @Published private(set) var inGrace = false
    private(set) var cycleLimit: Int
    private(set) var cycleBreak: Int
    private(set) var presentationEnd: Date?

    var onBreakStarted: (() -> Void)?
    var onBreakEnded: (() -> Void)?
    var onWarning: (() -> Void)?
    var onWarningCleared: (() -> Void)?

    var canSnooze: Bool {
        settingsStore.allowSnooze && isWarning && !hasSnoozed && !inGrace
    }

    func snooze() {
        guard canSnooze else { return }
        hasSnoozed = true
        deadline += 120
        leaveWarning()
        warningSent = false
    }

    func takeBreak() {
        guard state != .breaking, !isProtected, sleepStart == nil else { return }
        recordUserActivity()
        updateMicrophone(at: now(), force: true)
        if isProtected { leaveWarning() } else { startBreak() }
    }

    func togglePresentation() {
        guard state != .breaking else { return }
        recordUserActivity()
        if presentationEnd == nil {
            presentationEnd = now().addingTimeInterval(1800)
            presentationRemaining = 1800
            leaveWarning()
        } else {
            presentationEnd = now()
            nextCheck = .distantPast
            tick()
        }
    }

    func suspend() {
        if sleepStart == nil { sleepStart = now() }
    }

    func resume() {
        guard let start = sleepStart else { return }
        sleepStart = nil
        lastUpdate = now()
        lastInput = lastUpdate
        nextCheck = .distantPast
        if state != .breaking && lastUpdate.timeIntervalSince(start) >= Double(breakLength) {
            reset()
        }
        tick()
    }

    var isUserAway: Bool { state == .paused }
    var isWarning: Bool { state == .warning }
    var isProtected: Bool { isInSensitiveApp || presentationRemaining > 0 }
    var isDeferred: Bool { isProtected && state != .idle && secondsToLimit == 0 }
    var isInterrupted: Bool { state != .breaking && breakRemainingSeconds > 0 }
    var breakLength: Int {
        if state == .idle { return settingsStore.breakDurationSeconds }
        return isInterrupted ? breakRemainingSeconds : cycleBreak
    }
    var secondsToLimit: Int {
        state == .idle ? settingsStore.usageLimitSeconds : max(0, deadline - elapsedSeconds)
    }
    var warningAdvanceSeconds: Int { inGrace ? 60 : min(300, cycleLimit / 10) }

    init(settingsStore: SettingsStore, now: @escaping () -> Date = Date.init,
         microphoneActive: @escaping () -> Bool = { MicrophoneDetector.checkActive().isActive }) {
        self.settingsStore = settingsStore
        self.now = now
        self.microphoneActive = microphoneActive
        let date = now()
        lastInput = date
        lastUpdate = date
        cycleLimit = settingsStore.usageLimitSeconds
        cycleBreak = settingsStore.breakDurationSeconds
    }

    func recordUserActivity() {
        guard sleepStart == nil, state != .breaking else { return }
        let date = now()
        // A queued input can arrive before the first timer tick after a stall.
        // Settle the old interval before replacing its only idle timestamp.
        if !isProtected && state != .idle && state != .paused &&
            date.timeIntervalSince(lastInput) >= 60 {
            settleIdle(at: date)
        }
        if !isProtected && date.timeIntervalSince(lastInput) >= 600 { reset() }
        lastInput = date
        if state == .idle {
            cycleLimit = settingsStore.usageLimitSeconds
            cycleBreak = settingsStore.breakDurationSeconds
            deadline = cycleLimit
            lastUpdate = date
            state = .monitoring
        } else if state == .paused {
            lastUpdate = date
            state = .monitoring
            if secondsToLimit == 0 && !isProtected { beginGrace() }
        }
    }

    func tick() {
        let date = now()
        guard sleepStart == nil else { return }
        let protectedBefore = isProtected
        updatePresentation(at: date)
        guard state != .idle else { return }
        if let end = breakEnd {
            breakRemainingSeconds = max(0, Int(ceil(end.timeIntervalSince(date))))
            if breakRemainingSeconds == 0 {
                reset()
                return
            }
            updateMicrophone(at: date)
            if isInSensitiveApp { interruptBreak() }
            return
        }

        let delta = max(0, Int(date.timeIntervalSince(lastUpdate)))
        if date < lastUpdate { lastUpdate = date }
        let due = delta >= secondsToLimit
        updateMicrophone(at: date, force: due && !isProtected && state != .paused)
        if protectedBefore && !isProtected {
            lastInput = date
            if secondsToLimit - delta <= 60 || inGrace {
                beginGrace()
                return
            }
        }
        if isProtected && inGrace { deadline = elapsedSeconds; inGrace = false }
        if !isProtected && settleIdle(at: date) { return }
        if state == .paused {
            if isProtected { state = .monitoring } else { return }
        }
        if delta > 0 {
            elapsedSeconds += delta
            lastUpdate.addTimeInterval(Double(delta))
        }
        if isProtected {
            leaveWarning()
        } else if secondsToLimit == 0 {
            startBreak()
        } else if secondsToLimit <= warningAdvanceSeconds {
            warn()
        } else {
            leaveWarning()
        }
    }

    @discardableResult
    private func settleIdle(at date: Date) -> Bool {
        let idle = date.timeIntervalSince(lastInput)
        guard idle >= 60 else { return false }
        if idle >= 600 {
            reset()
            return true
        }
        let cutoff = min(date, lastInput.addingTimeInterval(180))
        let work = max(0, Int(cutoff.timeIntervalSince(lastUpdate)))
        guard idle >= 180 || work >= secondsToLimit else { return false }
        elapsedSeconds += min(work, secondsToLimit)
        lastUpdate = date
        leaveWarning()
        state = .paused
        return true
    }

    private func updateMicrophone(at date: Date, force: Bool = false) {
        guard settingsStore.enableSensitiveAppDetection else {
            if isInSensitiveApp { isInSensitiveApp = false }
            pendingMicRelease = false
            nextCheck = .distantPast
            return
        }
        guard force || date >= nextCheck else { return }
        let busy = microphoneActive()
        nextCheck = date.addingTimeInterval(state == .breaking ? 5 : 10)
        if isInSensitiveApp && !busy && !pendingMicRelease {
            pendingMicRelease = true
            return
        }
        pendingMicRelease = false
        if busy != isInSensitiveApp { isInSensitiveApp = busy }
    }

    private func warn() {
        if !isWarning { state = .warning }
        guard !warningSent else { return }
        warningSent = true
        onWarning?()
    }

    private func leaveWarning() {
        guard isWarning else { return }
        state = .monitoring
        onWarningCleared?()
    }

    private func beginGrace() {
        inGrace = true
        lastUpdate = now()
        lastInput = lastUpdate
        deadline = elapsedSeconds + 60
        warningSent = false
        warn()
    }

    private func startBreak() {
        leaveWarning()
        inGrace = false
        if breakRemainingSeconds == 0 { breakRemainingSeconds = cycleBreak }
        breakEnd = now().addingTimeInterval(Double(breakRemainingSeconds))
        nextCheck = now().addingTimeInterval(5)
        state = .breaking
        onBreakStarted?()
    }

    func interruptBreak() {
        guard state == .breaking, let end = breakEnd else { return }
        breakRemainingSeconds = max(0, Int(ceil(end.timeIntervalSince(now()))))
        if breakRemainingSeconds == 0 {
            reset()
            return
        }
        breakEnd = nil
        lastUpdate = now()
        lastInput = lastUpdate
        deadline = elapsedSeconds
        state = .monitoring
        onBreakEnded?()
        if !isProtected { beginGrace() }
    }

    private func updatePresentation(at date: Date) {
        guard let end = presentationEnd else { return }
        presentationRemaining = max(0, Int(ceil(end.timeIntervalSince(date))))
        if presentationRemaining == 0 { presentationEnd = nil }
    }

    func reset() {
        let wasBreaking = state == .breaking
        leaveWarning()
        state = .idle
        breakEnd = nil
        breakRemainingSeconds = 0
        elapsedSeconds = 0
        isInSensitiveApp = false
        pendingMicRelease = false
        nextCheck = .distantPast
        warningSent = false
        hasSnoozed = false
        inGrace = false
        if wasBreaking { onBreakEnded?() }
    }
}
