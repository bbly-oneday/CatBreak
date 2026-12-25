import AppKit
import SwiftUI
import XCTest
@testable import CatBreak

@MainActor final class InterfaceTests: XCTestCase {
    func testSliderSelectionClampsAndSnapsAtBothEnds() async {
        let work = TimeControl(title: "Work", value: .constant(3600), range: 60...7200, step: 30, tint: .blue)
        let rest = TimeControl(title: "Break", value: .constant(300), range: 10...1200, step: 10, tint: .mint)
        XCTAssertEqual(work.seconds(at: -0.1), 60)
        XCTAssertEqual(work.seconds(at: 0.5), 3630)
        XCTAssertEqual(work.seconds(at: 1.3), 7200)
        XCTAssertEqual(rest.seconds(at: 0), 10)
        XCTAssertEqual(rest.seconds(at: 0.5), 610)
        XCTAssertEqual(rest.seconds(at: 1), 1200)
    }

    func testPanelSizeStaysStableAcrossTimerStatesAndPages() async {
        _ = NSApplication.shared
        let session = Session(limit: 7200, duration: 1200)
        session.settings.hasStarted = true
        session.settings.allowSnooze = true
        let panel = PanelModel()
        func measuredSize() -> CGSize {
            let view = ContentView(timerManager: session.timer, settingsStore: session.settings, panel: panel)
            return NSHostingView(rootView: view).fittingSize
        }
        let size = measuredSize()
        session.advance(6900)
        XCTAssertTrue(session.timer.canSnooze)
        XCTAssertEqual(measuredSize(), size)
        session.timer.togglePresentation()
        session.advance(300)
        XCTAssertTrue(session.timer.isDeferred)
        XCTAssertEqual(measuredSize(), size)
        for page in [PanelModel.Page.settings, .favorites, .about(fromSettings: true)] {
            panel.page = page
            XCTAssertEqual(measuredSize(), size, "Popover moves on \(page)")
        }
    }

    func testHomeStatusIsLocalized() async {
        for key in ["app.tagline", "badge.running", "badge.protected", "badge.paused", "badge.warning",
                    "status.worked", "protection.ready", "protection.off", "settings.custom"] {
            let zh = L10n.localized(key, language: "zh-Hans")
            let en = L10n.localized(key, language: "en")
            XCTAssertNotEqual(zh, key)
            XCTAssertNotEqual(en, key)
            XCTAssertNotEqual(zh, en)
        }
    }

    func testAboutUsesBundleVersionAndHandlesMissingBuildInformation() async {
        let info = ["CFBundleShortVersionString": "4.2.1", "CFBundleVersion": "36"]
        for lang in ["zh-Hans", "en"] {
            let version = L10n.version(info: info, language: lang)
            XCTAssertTrue(version.contains("4.2.1"))
            XCTAssertTrue(version.contains("36"))
            let short = L10n.version(info: ["CFBundleShortVersionString": "4.2.1"], language: lang)
            XCTAssertTrue(short.contains("4.2.1"))
            XCTAssertFalse(short.contains("()"))
            XCTAssertEqual(L10n.version(info: [:], language: lang),
                           L10n.localized("about.development", language: lang))
        }
    }

    func testAboutReturnsToItsEntryPoint() async {
        let panel = PanelModel()
        panel.page = .settings
        panel.page = .about(fromSettings: true)
        panel.goBack()
        XCTAssertEqual(panel.page, .settings)
        panel.goBack()
        XCTAssertEqual(panel.page, .home)
        panel.page = .about(fromSettings: false)
        panel.goBack()
        XCTAssertEqual(panel.page, .home)
    }

    func testAboutOffersDescriptionPrivacyAndProjectLinksInBothLanguages() async {
        for key in ["about.description", "about.privacy", "about.github", "about.feedback", "about.development"] {
            let zh = L10n.localized(key, language: "zh-Hans")
            let en = L10n.localized(key, language: "en")
            XCTAssertNotEqual(zh, key)
            XCTAssertNotEqual(en, key)
            XCTAssertTrue(zh.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) })
            XCTAssertTrue(en.contains(where: { $0.isLetter }))
            XCTAssertNotEqual(zh, en)
        }
    }

    func testStartingProtectionDoesNotMoveAnOpenCompactPopover() async {
        _ = NSApplication.shared
        let button = NSStatusBarButton(frame: .zero)
        button.configureForCatBreak()
        let s = Session()
        button.updateCountdown(from: s.timer)
        let compact = button.intrinsicContentSize.width
        for _ in 0..<3 {
            s.timer.togglePresentation()
            button.updateCountdown(from: s.timer, panelShown: true)
            XCTAssertEqual(button.intrinsicContentSize.width, compact)
            XCTAssertTrue(button.title.isEmpty)
        }
        s.advance(2)
        button.updateCountdown(from: s.timer)
        XCTAssertEqual(button.title, "29:58")
    }

    func testEndingProtectionKeepsPopoverAnchoredWithoutStaleTime() async {
        _ = NSApplication.shared
        let button = NSStatusBarButton(frame: .zero)
        button.configureForCatBreak()
        let s = Session()
        s.timer.togglePresentation()
        button.updateCountdown(from: s.timer)
        let wide = button.intrinsicContentSize.width
        s.advance(1)
        button.updateCountdown(from: s.timer, panelShown: true)
        XCTAssertEqual(button.title, "29:59")
        s.timer.togglePresentation()
        button.updateCountdown(from: s.timer, panelShown: true)
        XCTAssertEqual(button.intrinsicContentSize.width, wide)
        XCTAssertTrue(button.title.trimmingCharacters(in: .whitespaces).isEmpty)
        button.updateCountdown(from: s.timer)
        XCTAssertTrue(button.title.isEmpty)
        XCTAssertLessThan(button.intrinsicContentSize.width, wide)
    }

    func testWarningAndSnoozeDeferMenuWidthChangesUntilClose() async {
        _ = NSApplication.shared
        let button = NSStatusBarButton(frame: .zero)
        button.configureForCatBreak()
        let s = Session(limit: 60)
        s.settings.allowSnooze = true
        let compact = button.intrinsicContentSize.width
        s.advance(54)
        button.updateCountdown(from: s.timer, panelShown: true)
        XCTAssertTrue(s.timer.isWarning)
        XCTAssertEqual(button.intrinsicContentSize.width, compact)
        button.updateCountdown(from: s.timer)
        XCTAssertEqual(button.title, "00:06")
        let wide = button.intrinsicContentSize.width
        s.timer.snooze()
        button.updateCountdown(from: s.timer, panelShown: true)
        XCTAssertEqual(s.timer.secondsToLimit, 126)
        XCTAssertEqual(button.intrinsicContentSize.width, wide)
        XCTAssertTrue(button.title.trimmingCharacters(in: .whitespaces).isEmpty)
        button.updateCountdown(from: s.timer)
        XCTAssertEqual(button.intrinsicContentSize.width, compact)
    }

    func testStatusButtonKeepsItsWidthDuringWarningAndPresentation() async {
        _ = NSApplication.shared
        let button = NSStatusBarButton(frame: .zero)
        button.configureForCatBreak()
        let session = Session()
        let timer = session.timer
        button.updateCountdown(from: timer)
        XCTAssertEqual(button.title, "")
        let idleWidth = button.intrinsicContentSize.width

        session.advance(3300)
        button.updateCountdown(from: timer)
        XCTAssertEqual(button.title, "05:00")
        let width = button.intrinsicContentSize.width
        XCTAssertGreaterThan(width, idleWidth)
        var widths = Set<CGFloat>()
        for _ in 1..<300 {
            session.advance(1)
            button.updateCountdown(from: timer)
            widths.insert(button.intrinsicContentSize.width)
            if timer.secondsToLimit == 60 { XCTAssertEqual(button.title, "01:00") }
            if timer.secondsToLimit == 21 { XCTAssertEqual(button.title, "00:21") }
        }
        XCTAssertEqual(button.title, "00:01")
        XCTAssertEqual(widths, [width])
        session.advance(1)
        button.updateCountdown(from: timer)
        XCTAssertEqual(button.title, "")
        XCTAssertEqual(button.intrinsicContentSize.width, idleWidth)

        let presentation = Session()
        presentation.timer.togglePresentation()
        button.updateCountdown(from: presentation.timer)
        XCTAssertEqual(button.title, "30:00")
        XCTAssertEqual(button.intrinsicContentSize.width, width)
        presentation.advance(1129)
        button.updateCountdown(from: presentation.timer)
        XCTAssertEqual(button.title, "11:11")
        XCTAssertEqual(button.intrinsicContentSize.width, width)
    }

    func testQuoteControlsAreLocalizedInBothLanguages() async {
        let keys = ["action.favorites", "settings.content", "settings.quotes", "settings.guide", "settings.quiet",
                    "quote.save", "quote.saved", "quote.remove", "quote.keep", "quote.scroll",
                    "favorites.empty", "favorites.hint"]
        for key in keys {
            let zh = L10n.localized(key, language: "zh-Hans")
            let en = L10n.localized(key, language: "en")
            XCTAssertNotEqual(zh, key)
            XCTAssertNotEqual(en, key)
            XCTAssertNotEqual(zh, en)
        }
    }

    func testEndTimeUnambiguousAcrossPanelLanguages() async {
        let date = Calendar.current.date(bySettingHour: 8, minute: 35, second: 49, of: Date())!
        XCTAssertEqual(L10n.endTime(date), "08:35:49")
    }
    func testReminderShowsBothActualDurations() async {
        let text = L10n.reminder(remaining: 59, duration: 10)
        XCTAssertTrue(text.contains("59"))
        XCTAssertTrue(text.contains("10"))
        XCTAssertFalse(text.contains("%"))
    }

    func testProtectionAndDeferralAreDistinct() async {
        let s = Session()
        s.busy = true
        s.advance(1360)
        XCTAssertTrue(s.timer.isProtected)
        XCTAssertFalse(s.timer.isDeferred)
        s.advance(2240)
        XCTAssertTrue(s.timer.isDeferred)
        XCTAssertFalse(s.timer.isWarning)
    }

    func testLoginRollbackDoesNotTriggerOppositeOperation() async {
        let s = Session()
        var requests: [Bool] = []
        s.settings.onLaunchAtLoginChanged = { requests.append($0) }
        s.settings.launchAtLogin = true
        s.settings.launchAtLogin = true
        s.settings.restoreLaunchAtLogin(false)
        XCTAssertFalse(s.settings.launchAtLogin)
        XCTAssertEqual(requests, [true])
    }
}
