import AppKit

@MainActor
final class ActivityMonitor {
    private let timerManager: TimerManager
    private var pollTimer: Timer?
    private var eventMonitors: [Any] = []
    private var observers: [NSObjectProtocol] = []
    private var suspended = Set<String>()

    init(timerManager: TimerManager) {
        self.timerManager = timerManager
    }

    func start() {
        guard pollTimer == nil else { return }
        let events: NSEvent.EventTypeMask = [
            .mouseMoved, .leftMouseDown, .rightMouseDown, .keyDown, .scrollWheel, .leftMouseDragged
        ]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] _ in
            self?.timerManager.recordUserActivity()
        }) { eventMonitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] event in
            self?.timerManager.recordUserActivity()
            return event
        }) { eventMonitors.append(local) }

        observe("system", NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification)
        observe("screen", NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification)
        observe("session", NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification)

        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.timerManager.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    private func observe(_ reason: String, _ start: Notification.Name, _ end: Notification.Name) {
        for name in [start, end] {
            let token = NSWorkspace.shared.notificationCenter.addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    if name == start {
                        self.suspended.insert(reason)
                        self.timerManager.suspend()
                    } else {
                        self.suspended.remove(reason)
                        if self.suspended.isEmpty { self.timerManager.resume() }
                    }
                }
            }
            observers.append(token)
        }
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        eventMonitors.forEach { NSEvent.removeMonitor($0) }
        eventMonitors.removeAll()
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        observers.removeAll()
    }

    deinit {
        pollTimer?.invalidate()
        eventMonitors.forEach { NSEvent.removeMonitor($0) }
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
    }
}
