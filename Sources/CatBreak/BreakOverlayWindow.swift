import AppKit
import SwiftUI
import Combine

/// A borderless NSWindow normally cannot become key. The cover must receive
/// ordinary clicks and Escape instead of forwarding them to the covered app.
private final class CoverWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    var escape: (() -> Void)?
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { escape?() }
        else { super.keyDown(with: event) }
    }
    override func cancelOperation(_ sender: Any?) { escape?() }
}

@MainActor final class BreakOverlayWindow {
    private var windows: [NSWindow] = []
    private weak var timerManager: TimerManager?
    private var countdown: AnyCancellable?
    private let overlayState: BreakOverlayState
    private var screenChangeObserver: Any?

    init(timerManager: TimerManager) {
        self.timerManager = timerManager
        overlayState = BreakOverlayState(settings: timerManager.settingsStore)
    }

    func show(preview: Bool = false, onReturn: @escaping () -> Void) {
        guard let timerManager else { return }
        let seconds = preview ? 10 : timerManager.breakRemainingSeconds
        overlayState.onReturn = onReturn
        overlayState.prepare(seconds: seconds, preview: preview)
        if preview {
            countdown = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()
                .sink { [weak self] _ in
                    guard let self else { return }
                    let remaining = Int(ceil(self.overlayState.endTime.timeIntervalSinceNow))
                    if remaining <= 0 { self.overlayState.onReturn() }
                    else { self.overlayState.remainingSeconds = remaining }
                }
        } else {
            countdown = timerManager.$breakRemainingSeconds.sink { [weak self] in
                self?.overlayState.remainingSeconds = $0
            }
        }
        screenChangeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.rebuildWindows() }
        }
        NSApp.activate(ignoringOtherApps: true)
        rebuildWindows()
    }

    private func rebuildWindows() {
        guard screenChangeObserver != nil else { return }
        let old = windows
        windows = NSScreen.screens.map(makeOverlayWindow)
        windows.forEach { $0.orderFrontRegardless() }
        windows.first?.makeKeyAndOrderFront(nil)
        old.forEach { $0.orderOut(nil) }
    }

    func hide() {
        countdown = nil
        if let observer = screenChangeObserver { NotificationCenter.default.removeObserver(observer) }
        screenChangeObserver = nil
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
    }

    func makeOverlayWindow(for screen: NSScreen) -> NSWindow {
        let window = CoverWindow(contentRect: screen.frame, styleMask: .borderless,
                                 backing: .buffered, defer: false)
        window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        window.backgroundColor = .black
        window.hasShadow = false
        window.ignoresMouseEvents = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.isReleasedWhenClosed = false
        window.escape = { [weak self] in self?.overlayState.escape() }
        window.contentView = NSHostingView(rootView: CatOverlayView(state: overlayState))
        window.setFrame(screen.frame, display: false)
        return window
    }

    deinit {
        if let observer = screenChangeObserver { NotificationCenter.default.removeObserver(observer) }
    }
}
