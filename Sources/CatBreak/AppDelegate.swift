import AppKit
import SwiftUI
import ServiceManagement
import UserNotifications
import CoreAudio
import Combine
import os.log

extension NSStatusBarButton {
    func configureForCatBreak() {
        title = ""
        image = NSImage(systemSymbolName: "cat.fill", accessibilityDescription: "CatBreak")
            ?? NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "CatBreak")
        image?.isTemplate = true
        imagePosition = .imageLeading
        // Keep the variable-length status item and its popover anchor still as digits change.
        font = .monospacedDigitSystemFont(ofSize: font?.pointSize ?? NSFont.systemFontSize, weight: .regular)
    }

    func updateCountdown(from timerManager: TimerManager, panelShown: Bool = false) {
        let seconds = timerManager.isWarning ? timerManager.secondsToLimit : timerManager.presentationRemaining
        // AppKit resizes a variable-length item before moving its window. A
        // visible popover would anchor to the intermediate, wrong position.
        // Keep the opening footprint until close, including across rapid toggles.
        if panelShown && title.isEmpty { return }
        // Figure spaces match the monospaced digits; punctuation space matches
        // the colon. Clear a stopped clock without displaying a stale time.
        let blankClock = "\u{2007}\u{2007}\u{2008}\u{2007}\u{2007}"
        let countdown = seconds > 0 ? L10n.clock(seconds) : (panelShown ? blankClock : "")
        if title != countdown { title = countdown }
    }
}

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private let panel = PanelModel()
    private let settingsStore = SettingsStore()
    private lazy var timerManager = TimerManager(settingsStore: settingsStore)
    private lazy var monitor = ActivityMonitor(timerManager: timerManager)
    private var cancellables = Set<AnyCancellable>()
    private var breakWindow: BreakOverlayWindow?
    private var previewing = false
    private var previousApp: NSRunningApplication?
    private let notificationID = "CatBreak.warning"

    private var muteStatesBeforeBreak: [AudioObjectID: Bool] = [:]
    private enum MutePersistence {
        static let statesKey = "muteStatesBeforeBreak"
        static let activeKey = "muteRestorePending"
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        restoreMuteStatesIfCrashed()
        setupStatusBar()
        configurePanel()
        settingsStore.onLaunchAtLoginChanged = { [weak self] enabled in self?.setLaunchAtLogin(enabled) }
        timerManager.onBreakStarted = { [weak self] in self?.showBreakOverlay() }
        timerManager.onBreakEnded = { [weak self] in self?.hideBreakOverlay() }
        timerManager.onWarning = { [weak self] in self?.showWarningNotification() }
        timerManager.onWarningCleared = { [weak self] in self?.clearWarning() }
        timerManager.objectWillChange.receive(on: RunLoop.main).sink { [weak self] in
            self?.refreshStatusBar()
        }.store(in: &cancellables)
        refreshAuthorization()
        if settingsStore.hasStarted { monitor.start() }
        else { DispatchQueue.main.async { [weak self] in self?.showPanel(.home) } }
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor.stop()
        clearWarning()
        breakWindow?.hide()
        if !muteStatesBeforeBreak.isEmpty { restoreMuteStates() }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            DispatchQueue.main.async { [weak self] in
                self?.settingsStore.restoreLaunchAtLogin(!enabled)
                let alert = NSAlert()
                alert.messageText = L10n.tr("settings.failed")
                alert.informativeText = error.localizedDescription
                alert.addButton(withTitle: L10n.tr("action.ok"))
                alert.runModal()
            }
        }
    }

    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem.button else { return }
        button.configureForCatBreak()
        button.target = self
        button.action = #selector(statusBarButtonClicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    private func refreshStatusBar() {
        guard let button = statusItem.button else { return }
        button.updateCountdown(from: timerManager, panelShown: popover.isShown)
        button.toolTip = timerManager.isDeferred ? L10n.tr("status.deferred") :
            String(format: L10n.tr("status.remaining"), L10n.duration(timerManager.secondsToLimit))
    }

    @objc private func statusBarButtonClicked() {
        guard let button = statusItem.button, breakWindow == nil else { return }
        if NSApp.currentEvent?.type == .rightMouseUp {
            popover.performClose(nil)
            let menu = NSMenu()
            menu.addItem(withTitle: L10n.tr("menu.settings"), action: #selector(showSettings),
                         keyEquivalent: ",").target = self
            menu.addItem(withTitle: L10n.tr("menu.about"), action: #selector(showAbout),
                         keyEquivalent: "").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: L10n.tr("menu.quit"), action: #selector(NSApplication.terminate(_:)),
                         keyEquivalent: "q").target = NSApp
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY), in: button)
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            showPanel(.home)
        }
    }

    @objc private func showAbout() { showPanel(.about(fromSettings: false)) }
    @objc private func showSettings() { showPanel(.settings) }

    private func configurePanel() {
        panel.onClose = { [weak self] in self?.popover.performClose(nil) }
        panel.onPreview = { [weak self] in self?.preview() }
        panel.onNotifications = { [weak self] in self?.requestNotifications() }
        panel.onStart = { [weak self] in
            guard let self, !self.settingsStore.hasStarted else { return }
            self.settingsStore.hasStarted = true
            self.monitor.start()
            self.timerManager.recordUserActivity()
        }
        let host = NSHostingController(rootView: ContentView(
            timerManager: timerManager, settingsStore: settingsStore, panel: panel))
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
    }

    private func showPanel(_ page: PanelModel.Page) {
        guard let button = statusItem.button, breakWindow == nil else { return }
        refreshAuthorization()
        panel.page = page
        if !NSApp.isActive { previousApp = NSWorkspace.shared.frontmostApplication }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) {
        // Apply the latest state, not the value at the time the panel opened.
        statusItem.button?.updateCountdown(from: timerManager)
    }

    private func refreshAuthorization() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async { self?.panel.authorization = settings.authorizationStatus }
        }
    }

    private func requestNotifications() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        if panel.authorization == .denied {
            if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
            return
        }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.refreshAuthorization() }
        }
    }

    private func showWarningNotification() {
        guard panel.authorization == .authorized || panel.authorization == .provisional else { return }
        let content = UNMutableNotificationContent()
        content.title = L10n.tr("warning.title")
        content.body = L10n.reminder(remaining: timerManager.secondsToLimit, duration: timerManager.breakLength)
        content.sound = .default
        let request = UNNotificationRequest(identifier: notificationID, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            if let error { Logger.app.error("Warning notification error: \(error)") }
        }
    }

    private func clearWarning() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationID])
        center.removeDeliveredNotifications(withIdentifiers: [notificationID])
    }

    private func preview() {
        guard timerManager.state != .breaking, !timerManager.isProtected else { return }
        popover.performClose(nil)
        showPreviewOverlay()
    }

    private func showPreviewOverlay() {
        previewing = true
        breakWindow = BreakOverlayWindow(timerManager: timerManager)
        breakWindow?.show(preview: true) { [weak self] in
            guard let self, self.previewing else { return }
            self.previewing = false
            self.breakWindow?.hide()
            self.breakWindow = nil
            self.showPanel(self.panel.page)
        }
    }

    private func showBreakOverlay() {
        if !NSApp.isActive { previousApp = NSWorkspace.shared.frontmostApplication }
        previewing = false
        breakWindow?.hide()
        popover.performClose(nil)
        if settingsStore.muteOnBreak && MuteCapability.isSupported { muteAllOutputDevices() }
        breakWindow = BreakOverlayWindow(timerManager: timerManager)
        breakWindow?.show { [weak self] in self?.timerManager.interruptBreak() }
    }

    private func hideBreakOverlay() {
        if !muteStatesBeforeBreak.isEmpty { restoreMuteStates() }
        breakWindow?.hide()
        breakWindow = nil
        if NSApp.isActive { previousApp?.activate(options: []) }
        previousApp = nil
    }

    // MARK: - Volume Control (CoreAudio)

    /// 获取所有输出设备
    private func getAllOutputDevices() -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        var status = AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0, nil, &dataSize
        )
        guard status == noErr else { return [] }

        let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        var deviceIDs = [AudioObjectID](repeating: 0, count: count)

        status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address, 0, nil, &dataSize, &deviceIDs
        )
        guard status == noErr else { return [] }

        // 过滤：只保留有输出流的设备
        return deviceIDs.filter { deviceID in
            var streamAddress = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            var streamSize: UInt32 = 0
            let s = AudioObjectGetPropertyDataSize(deviceID, &streamAddress, 0, nil, &streamSize)
            return s == noErr && streamSize > 0
        }
    }

    /// 获取设备的静音状态
    private func getDeviceMuteState(_ deviceID: AudioObjectID) -> Bool? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )

        var isMuted = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &isMuted)
        return status == noErr ? isMuted != 0 : nil
    }

    /// 设置设备的静音状态
    private func setDeviceMuteState(_ deviceID: AudioObjectID, muted: Bool) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )

        // 检查该设备是否支持静音设置
        var isSettable = DarwinBoolean(false)
        let settableStatus = AudioObjectIsPropertySettable(deviceID, &address, &isSettable)
        if settableStatus != noErr || !isSettable.boolValue {
            return false
        }

        var muteValue: UInt32 = muted ? 1 : 0
        let status = AudioObjectSetPropertyData(
            deviceID,
            &address,
            0, nil,
            UInt32(MemoryLayout<UInt32>.size),
            &muteValue
        )
        return status == noErr
    }

    /// 静音所有输出设备，并保存原始静音状态
    private func muteAllOutputDevices() {
        muteStatesBeforeBreak = MuteCapability.muteOutputs(
            getAllOutputDevices(), read: getDeviceMuteState, mute: { setDeviceMuteState($0, muted: true) }
        )
        if !muteStatesBeforeBreak.isEmpty { persistMuteStates() }
    }

    /// 恢复所有输出设备的静音状态
    private func restoreMuteStates() {
        for (deviceID, wasMuted) in muteStatesBeforeBreak {
            // 只恢复原本没静音的设备
            if !wasMuted {
                _ = setDeviceMuteState(deviceID, muted: false)
            }
        }
        muteStatesBeforeBreak.removeAll()

        // 已正常恢复，清除崩溃恢复标记
        clearPersistedMuteStates()
    }

    // MARK: - 静音状态持久化（崩溃恢复，仅 DMG 版有效）

    /// 把静音前状态写入 UserDefaults，并置待恢复标记
    private func persistMuteStates() {
        // [AudioObjectID( UInt32 ): Bool] -> [String: Bool]
        let dict = muteStatesBeforeBreak.reduce(into: [String: Bool]()) { result, entry in
            result[String(entry.key)] = entry.value
        }
        UserDefaults.standard.set(dict, forKey: MutePersistence.statesKey)
        UserDefaults.standard.set(true, forKey: MutePersistence.activeKey)
    }

    /// 清除持久化的静音状态与标记
    private func clearPersistedMuteStates() {
        UserDefaults.standard.removeObject(forKey: MutePersistence.statesKey)
        UserDefaults.standard.removeObject(forKey: MutePersistence.activeKey)
    }

    /// 启动时检测上次是否在休息静音中异常退出，若是则恢复设备静音状态
    /// 仅在支持系统级静音的构建（DMG 版）下执行
    private func restoreMuteStatesIfCrashed() {
        guard MuteCapability.isSupported else { return }
        guard UserDefaults.standard.bool(forKey: MutePersistence.activeKey) else { return }

        Logger.app.info("Detected unfinished mute restore from previous run, restoring device mute states")
        if let dict = UserDefaults.standard.dictionary(forKey: MutePersistence.statesKey) as? [String: Bool] {
            for (key, wasMuted) in dict {
                guard let deviceID = AudioObjectID(key) else { continue }
                if !wasMuted {
                    _ = setDeviceMuteState(deviceID, muted: false)
                }
            }
        }
        clearPersistedMuteStates()
    }
}
