import XCTest
@testable import CatBreak

@MainActor final class QuoteTests: XCTestCase {
    func testCreditBreakKeepsPunctuationAndDoesNotSplitSentences() async {
        let parts = QuoteText("正文——补充。——作者")
        XCTAssertEqual(parts.body, "正文——补充。")
        XCTAssertEqual(parts.credit, "——作者")
        let sentence = "拆掉一些东西——但不要拆掉篱笆。"
        XCTAssertEqual(QuoteText(sentence).body, sentence)
        XCTAssertNil(QuoteText(sentence).credit)
        XCTAssertNil(QuoteText("Time is life.").credit)
    }

    func testFreshInstallDefaultsToQuotesAndRespectsPreviousQuietChoice() async throws {
        let suite = "CatBreak.Modes." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(SettingsStore(defaults: defaults).breakContentMode, .quotes)
        defaults.set(false, forKey: "quietBreaks")
        XCTAssertEqual(SettingsStore(defaults: defaults).breakContentMode, .quotes)
        defaults.set(true, forKey: "quietBreaks")
        let quiet = SettingsStore(defaults: defaults)
        XCTAssertEqual(quiet.breakContentMode, .quiet)
        quiet.breakContentMode = .quotes
        let restored = SettingsStore(defaults: defaults)
        XCTAssertEqual(restored.breakContentMode, .quotes)
        restored.breakContentMode = .guide
        XCTAssertEqual(SettingsStore(defaults: defaults).breakContentMode, .guide)
    }

    func testFavoritePreservesOriginalAcrossReopenAndCanBeRemoved() async throws {
        let suite = "CatBreak.Favorites." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SettingsStore(defaults: defaults)
        let longText = try XCTUnwrap(QuoteStore.quotes(language: "zh-Hans").first { $0.count == 472 })
        let english = "Time is life."
        settings.toggleFavorite(longText)
        settings.toggleFavorite(english)
        settings.toggleFavorite("  ")
        settings.breakContentMode = .quiet
        let reopened = SettingsStore(defaults: defaults)
        XCTAssertEqual(reopened.favoriteQuotes, [english, longText])
        reopened.toggleFavorite(longText)
        XCTAssertEqual(SettingsStore(defaults: defaults).favoriteQuotes, [english])
        reopened.toggleFavorite(english)
        XCTAssertTrue(SettingsStore(defaults: defaults).favoriteQuotes.isEmpty)
    }

    func testRealLibrariesKeepFullTextAndSelectByLanguage() async throws {
        let chinese = QuoteStore.quotes(language: "zh-Hans")
        let english = QuoteStore.quotes(language: "en")
        XCTAssertTrue(chinese.contains("滥读书的结果是有害于科学研究的。——卢梭"))
        XCTAssertTrue(english.contains("Time is life."))
        XCTAssertTrue(Set(chinese).isDisjoint(with: english))
        XCTAssertEqual(chinese.count, Set(chinese).count)
        XCTAssertEqual(english.count, Set(english).count)
        XCTAssertFalse(chinese.contains { $0.contains("永远不能休息一下") })
        let long = try XCTUnwrap(chinese.first { $0.hasPrefix("读书十诀一心") })
        XCTAssertTrue(long.hasSuffix("——引自《博览群书》1988年第10期"))
        XCTAssertEqual(long.count, 472)
        var deck = QuoteDeck(chinese)
        let cycle = (0..<chinese.count).compactMap { _ in deck.draw(seconds: 300) }
        XCTAssertEqual(Set(cycle), Set(chinese))
        XCTAssertGreaterThanOrEqual(cycle.filter { $0.count > 100 }.count, 37)
    }

    func testDurationPoolsIncludeLongTextOnlyWhenTimeAllows() async {
        let medium = String(repeating: "字", count: 65)
        let long = String(repeating: "读", count: 472)
        var deck = QuoteDeck(["甲", "乙", medium, long])
        XCTAssertEqual(Set([10, 30].compactMap { deck.draw(seconds: $0) }), ["甲", "乙"])
        XCTAssertEqual(Set([31, 90, 179].compactMap { deck.draw(seconds: $0) }), ["甲", "乙", medium])
        XCTAssertEqual(Set([180, 181, 300, 600].compactMap { deck.draw(seconds: $0) }),
                       ["甲", "乙", medium, long])
    }

    func testNoAdjacentRepeatEvenAcrossShufflesAndDurationChanges() async throws {
        var deck = QuoteDeck(["甲", "乙"])
        var previous = ""
        for seconds in [10, 30, 10, 60, 60, 180, 300, 25, 25, 25, 180, 180] {
            let next = try XCTUnwrap(deck.draw(seconds: seconds))
            XCTAssertNotEqual(previous, next)
            previous = next
        }
    }

    func testEmptyDeckAndSingleLongEntryFallback() async {
        var empty = QuoteDeck([])
        XCTAssertNil(empty.draw(seconds: 300))
        let long = String(repeating: "文", count: 472)
        var one = QuoteDeck([long])
        XCTAssertEqual(one.draw(seconds: 10), long)
        XCTAssertEqual(one.draw(seconds: 300), long)
    }

    func testBothQuoteLibrariesAreBundled() async {
        for name in ["catbreak", "catbreak-en"] {
            XCTAssertNotNil(L10n.resources.url(forResource: name, withExtension: "txt"), name)
        }
    }
}
