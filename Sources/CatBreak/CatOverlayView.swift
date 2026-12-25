import SwiftUI

struct CatOverlayView: View {
    @ObservedObject var state: BreakOverlayState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showPrompt = true

    private static let backgroundImage: NSImage? = {
        guard let url = L10n.resources.url(forResource: "catbreak", withExtension: "jpg") else { return nil }
        return NSImage(contentsOf: url)
    }()

    private var closingText: String {
        if state.initialSeconds < 60 || state.isPreview {
            return String(format: L10n.tr("break.seconds"), L10n.duration(state.remainingSeconds))
        }
        return String(format: L10n.tr("break.until"), L10n.endTime(state.endTime))
    }

    @ViewBuilder private var message: some View {
        switch state.content {
        case .quote(let text):
            QuoteView(text: text, settings: state.settings, toggle: state.toggleFavorite)
        case .guide(let prompt):
            Text(prompt)
                .font(.system(size: 32, weight: .medium, design: .rounded))
                .multilineTextAlignment(.center)
                .opacity(showPrompt ? 1 : 0)
                .accessibilityHidden(!showPrompt)
        case .quiet:
            EmptyView()
        }
    }

    var body: some View {
        ZStack {
            if let image = Self.backgroundImage {
                GeometryReader { geometry in
                    Image(nsImage: image).resizable().scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped().accessibilityHidden(true)
                }
            }
            Color.black.opacity(0.62)
            VStack(spacing: 12) {
                VStack(spacing: 18) {
                    if state.isPreview { Text(L10n.tr("break.preview")).font(.title3) }
                    message
                    Text(closingText).font(.title2.monospacedDigit())
                }
                .foregroundStyle(.white)
                .frame(maxWidth: 780, maxHeight: .infinity)
                .padding(.horizontal, 16)
                if state.confirmingReturn {
                    Text(L10n.tr("break.confirm")).foregroundStyle(.white).font(.headline)
                    HStack {
                        Button(L10n.tr("break.stay")) { state.confirmingReturn = false }
                            .keyboardShortcut(.defaultAction)
                        Button(L10n.tr("break.return"), action: state.onReturn)
                    }.controlSize(.large)
                } else {
                    Button(L10n.tr(state.isPreview ? "break.dismiss" : "break.emergency")) {
                        state.requestReturn()
                    }.controlSize(.large)
                }
            }.padding(28).environment(\.colorScheme, .dark)
        }
        .background(Color.black)
        .ignoresSafeArea()
        .task {
            guard state.shouldFade else { return }
            do { try await Task.sleep(nanoseconds: 8_000_000_000) } catch { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 1)) { showPrompt = false }
        }
    }
}

private struct QuoteView: View {
    let text: String
    @ObservedObject var settings: SettingsStore
    let toggle: () -> Void

    private var saved: Bool { settings.favoriteQuotes.contains(text) }

    private var fullText: some View {
        let length = text.count
        let quote = QuoteText(text)
        return VStack(alignment: length > 80 ? .trailing : .center, spacing: 14) {
            Text(verbatim: quote.body)
                .font(.system(size: 20, weight: .medium, design: .serif))
                .lineSpacing(6)
                .multilineTextAlignment(length > 80 ? .leading : .center)
            if let credit = quote.credit {
                Text(verbatim: credit)
                    .font(.system(size: 18, design: .serif))
                    .foregroundStyle(.white.opacity(0.9))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .shadow(color: .black.opacity(0.55), radius: 3, y: 1)
        .padding(.horizontal, 14)
    }

    var body: some View {
        VStack(spacing: 18) {
            ViewThatFits(in: .vertical) {
                fullText
                VStack(spacing: 8) {
                    ScrollView { fullText }
                    Label(L10n.tr("quote.scroll"), systemImage: "arrow.up.arrow.down")
                        .font(.callout).foregroundStyle(.white.opacity(0.85))
                }
            }
            Button(action: toggle) {
                Label(L10n.tr(saved ? "quote.saved" : "quote.save"),
                      systemImage: saved ? "heart.fill" : "heart")
                    .font(.headline)
                    .foregroundStyle(saved ? Color.orange : .white)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(.black.opacity(0.35), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help(L10n.tr(saved ? "quote.remove" : "quote.save"))
            .accessibilityLabel(L10n.tr(saved ? "quote.remove" : "quote.save"))
        }
    }
}
