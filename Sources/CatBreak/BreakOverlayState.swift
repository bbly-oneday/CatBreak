import Foundation
import Combine

/// Shared across displays, including confirmation state after a display change.
@MainActor final class BreakOverlayState: ObservableObject {
    enum Content: Equatable {
        case quote(String), guide(String), quiet
    }

    let settings: SettingsStore
    @Published var remainingSeconds = 0
    @Published var confirmingReturn = false
    private(set) var content: Content = .quiet
    var isPreview = false
    var initialSeconds = 0
    var endTime = Date()
    var onReturn: () -> Void = {}

    init(settings: SettingsStore) {
        self.settings = settings
    }

    func prepare(seconds: Int, preview: Bool) {
        isPreview = preview
        initialSeconds = seconds
        remainingSeconds = seconds
        endTime = Date().addingTimeInterval(Double(seconds))
        confirmingReturn = false
        let duration = preview ? settings.breakDurationSeconds : seconds
        switch settings.breakContentMode {
        case .quotes:
            if let quote = QuoteStore.random(seconds: duration, language: LanguageManager.shared.resolvedCode) {
                content = .quote(quote)
                return
            }
            fallthrough // If the file can't be read, show a guide, never save it as a quote.
        case .guide:
            content = .guide(QuoteStore.prompt(seconds: duration))
        case .quiet:
            content = .quiet
        }
    }

    var shouldFade: Bool {
        guard case .guide = content else { return false }
        return !isPreview && initialSeconds > 30
    }

    func toggleFavorite() {
        guard case .quote(let text) = content else { return }
        settings.toggleFavorite(text)
    }

    func requestReturn() {
        if isPreview { onReturn() }
        else { confirmingReturn = true }
    }

    func escape() {
        if confirmingReturn { confirmingReturn = false }
        else { requestReturn() }
    }
}
