import AppKit
import SwiftUI
import XCTest
@testable import CatBreak

@MainActor final class OverlayTests: XCTestCase {
    func testOnlyOutputsActuallyMutedByUsAreRestored() async {
        var attempted: [UInt32] = []
        let changes = MuteCapability.muteOutputs([1, 2, 3, 4], read: { id in
            if id == 3 { return nil }
            return id == 2
        }, mute: { id in
            attempted.append(id)
            return id == 1
        })
        XCTAssertEqual(attempted, [1, 4])
        XCTAssertEqual(changes, [1: false])
    }
    func testGuideAndQuietModesCannotSaveInstructions() async {
        let s = Session()
        let state = BreakOverlayState(settings: s.settings)
        s.settings.breakContentMode = .quiet
        state.prepare(seconds: 300, preview: false)
        XCTAssertEqual(state.content, .quiet)
        state.toggleFavorite()
        s.settings.breakContentMode = .guide
        state.prepare(seconds: 10, preview: false)
        guard case .guide(let short) = state.content else { return XCTFail("Expected guide") }
        XCTAssertFalse(short.isEmpty)
        XCTAssertFalse(short.hasPrefix("break."))
        XCTAssertLessThan(short.count, 40)
        XCTAssertFalse(state.shouldFade)
        state.prepare(seconds: 10, preview: false)
        XCTAssertNotEqual(state.content, .guide(short))
        state.prepare(seconds: 300, preview: false)
        XCTAssertTrue(state.shouldFade)
        state.toggleFavorite()
        XCTAssertTrue(s.settings.favoriteQuotes.isEmpty)
    }

    func testPreviewPicksForConfiguredDurationWithoutReducingRealBreak() async {
        let s = Session(duration: 300)
        let state = BreakOverlayState(settings: s.settings)
        s.settings.breakContentMode = .guide
        state.prepare(seconds: 10, preview: true)
        let longGuides = (0...2).map { L10n.tr("break.long.\($0)") }
        guard case .guide(let prompt) = state.content else { return XCTFail("Expected guide") }
        XCTAssertTrue(longGuides.contains(prompt))
        XCTAssertFalse(state.shouldFade)
        XCTAssertEqual(state.remainingSeconds, 10)
        XCTAssertEqual(s.settings.breakDurationSeconds, 300)
    }

    func testDefaultQuoteStaysVisibleAndSavingDoesNotEndBreak() async {
        let s = Session()
        let state = BreakOverlayState(settings: s.settings)
        var returns = 0
        state.onReturn = { returns += 1 }
        state.prepare(seconds: 300, preview: false)
        guard case .quote(let text) = state.content else { return XCTFail("Expected a quote") }
        XCTAssertTrue(QuoteStore.quotes(language: LanguageManager.shared.resolvedCode).contains(text))
        XCTAssertFalse(state.shouldFade)
        state.remainingSeconds = 250
        state.toggleFavorite()
        XCTAssertEqual(s.settings.favoriteQuotes, [text])
        XCTAssertEqual(state.content, .quote(text))
        XCTAssertEqual(state.remainingSeconds, 250)
        XCTAssertFalse(state.confirmingReturn)
        state.toggleFavorite()
        XCTAssertTrue(s.settings.favoriteQuotes.isEmpty)
        XCTAssertEqual(returns, 0)
    }

    func testQuotePreviewSharesStateAcrossDisplayWindows() async throws {
        _ = NSApplication.shared
        let s = Session()
        let overlay = BreakOverlayWindow(timerManager: s.timer)
        let screen = try XCTUnwrap(NSScreen.main)
        func view() throws -> CatOverlayView {
            try XCTUnwrap((overlay.makeOverlayWindow(for: screen).contentView as? NSHostingView<CatOverlayView>)?.rootView)
        }
        let first = try view()
        first.state.prepare(seconds: 10, preview: true)
        guard case .quote(let text) = first.state.content else { return XCTFail("Expected preview quote") }
        first.state.toggleFavorite()
        let second = try view()
        XCTAssertEqual(second.state.content, .quote(text))
        XCTAssertTrue(second.state.settings.favoriteQuotes.contains(text))
        second.state.toggleFavorite()
        XCTAssertTrue(first.state.settings.favoriteQuotes.isEmpty)
    }

    func testOverlayAcceptsInputWithoutOrderingOnScreen() async throws {
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.main)
        let s = Session()
        let overlay = BreakOverlayWindow(timerManager: s.timer)
        let window = overlay.makeOverlayWindow(for: screen)
        XCTAssertFalse(window.ignoresMouseEvents)
        XCTAssertTrue(window.canBecomeKey)
        XCTAssertFalse(window.isVisible)
    }

    func testEmergencyReturnCannotEraseWorkOrRemainingBreak() async {
        let s = Session()
        s.advance(1800)
        s.timer.takeBreak()
        s.advance(20)
        s.timer.interruptBreak()
        XCTAssertEqual(s.timer.breakRemainingSeconds, 280)
        XCTAssertEqual(s.timer.elapsedSeconds, 1800)
        XCTAssertEqual(s.timer.secondsToLimit, 60)
        s.advance(60)
        XCTAssertEqual(s.timer.breakRemainingSeconds, 280)
    }

    func testEscapeExitsPreviewButOnlyAsksDuringRealBreak() async {
        let state = BreakOverlayState(settings: Session().settings)
        var exits = 0
        state.onReturn = { exits += 1 }
        state.escape()
        XCTAssertEqual(exits, 0)
        XCTAssertTrue(state.confirmingReturn)
        state.escape()
        XCTAssertFalse(state.confirmingReturn)
        state.isPreview = true
        state.escape()
        XCTAssertEqual(exits, 1)
    }


    func testAllPromptsExistInBothLanguages() async {
        for lang in ["zh-Hans", "en"] {
            for group in ["short", "medium", "long"] {
                for index in 0..<3 {
                    let key = "break.\(group).\(index)"
                    let value = L10n.localized(key, language: lang)
                    XCTAssertNotEqual(value, key)
                    XCTAssertLessThanOrEqual(value.count, 48)
                    XCTAssertEqual(value.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }, lang == "zh-Hans")
                }
            }
        }
    }
}
