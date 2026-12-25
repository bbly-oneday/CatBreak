import Foundation

/// Split only a trailing credit for layout. The original, unsplit text is saved.
struct QuoteText {
    let body: String
    let credit: String?

    init(_ text: String) {
        if let divider = text.range(of: "——", options: .backwards),
           divider.lowerBound > text.startIndex, divider.upperBound < text.endIndex,
           !text[divider.upperBound...].contains(where: { "，。；？！：".contains($0) }) {
            body = String(text[..<divider.lowerBound])
            credit = String(text[divider.lowerBound...])
        } else {
            body = text
            credit = nil
        }
    }
}

/// Deal without replacement within each duration band. The same deck is
/// reused when the user switches back to a previously selected language.
struct QuoteDeck {
    private let quotes: [String]
    private var remaining: [Int: [String]] = [:]
    private var previous: String?

    init(_ quotes: [String]) {
        self.quotes = quotes
    }

    mutating func draw(seconds: Int) -> String? {
        let limit = seconds <= 30 ? 32 : (seconds < 180 ? 100 : Int.max)
        // A switch of bands can leave just the last displayed quote in this bag.
        if remaining[limit]?.count == 1, remaining[limit]?.last == previous {
            remaining[limit] = nil
        }
        if remaining[limit]?.isEmpty != false {
            let eligible = limit == Int.max ? quotes : quotes.filter { $0.count <= limit }
            remaining[limit] = (eligible.isEmpty ? quotes : eligible).shuffled()
        }
        if let count = remaining[limit]?.count, count > 1, remaining[limit]?.last == previous {
            remaining[limit]?.swapAt(0, count - 1)
        }
        previous = remaining[limit]?.popLast()
        return previous
    }
}

@MainActor enum QuoteStore {
    private static var decks: [String: QuoteDeck] = [:]
    private static var previous: [String: Int] = [:]

    static func quotes(language: String) -> [String] {
        let file = language == "en" ? "catbreak-en" : "catbreak"
        guard let url = L10n.resources.url(forResource: file, withExtension: "txt"),
              let source = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        // Skip specific anti-rest and stigmatizing lines, not whole subjects or long texts.
        let unsuitable = ["永远不能休息一下", "懒人无法享受休息之乐", "凡自杀的人都是心灵薄弱的人", "对时间的慷慨，就等于慢性自杀"]
        var seen = Set<String>()
        return source.split(whereSeparator: \.isNewline).compactMap { line in
            let entry = line.trimmingCharacters(in: .whitespaces)
            let suffix = entry.drop(while: \.isNumber)
            guard suffix.startIndex != entry.startIndex, suffix.first == "、" || suffix.first == "." else { return nil }
            let text = suffix.dropFirst().trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty, !unsuitable.contains(where: { text.contains($0) }),
                  seen.insert(text).inserted else { return nil }
            return text
        }
    }

    static func random(seconds: Int, language: String) -> String? {
        decks[language, default: QuoteDeck(quotes(language: language))].draw(seconds: seconds)
    }

    static func prompt(seconds: Int) -> String {
        let group = seconds <= 30 ? "short" : (seconds < 180 ? "medium" : "long")
        let last = previous[group] ?? -1
        let index: Int = (0..<3).filter { $0 != last }.randomElement() ?? 0
        previous[group] = index
        return L10n.tr("break.\(group).\(index)")
    }
}
