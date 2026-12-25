import SwiftUI
import UserNotifications

private struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 5) {
                configuration.icon
                configuration.title
            }.fixedSize()
            configuration.title
        }
    }
}

private struct PanelButtonStyle: ButtonStyle {
    var tint: Color = .primary
    var emphasis = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .lineLimit(1).minimumScaleFactor(0.86)
            .foregroundStyle(tint)
            .padding(.horizontal, 5)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(tint.opacity(configuration.isPressed ? 0.18 : (emphasis ? 0.11 : 0.045)),
                        in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(tint.opacity(emphasis ? 0.22 : 0.08)))
            .contentShape(Rectangle())
    }
}

private struct Brand: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: NSImage(systemSymbolName: "cat.fill", accessibilityDescription: nil) == nil
                  ? "pawprint.fill" : "cat.fill")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Color.orange.gradient, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("CatBreak").font(.system(size: 18, weight: .bold, design: .rounded))
                Text(L10n.tr("app.tagline")).font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }
}

private struct SettingsButton: View {
    @ObservedObject var panel: PanelModel

    var body: some View {
        Button { panel.page = .settings } label: {
            Label(L10n.tr("action.settings"), systemImage: "gearshape")
        }
        .keyboardShortcut(",", modifiers: .command)
    }
}

private struct FavoritesButton: View {
    @ObservedObject var panel: PanelModel

    var body: some View {
        Button { panel.page = .favorites } label: {
            Label(L10n.tr("action.favorites"), systemImage: "heart")
        }
    }
}

@MainActor final class PanelModel: ObservableObject {
    enum Page: Equatable { case home, settings, favorites, about(fromSettings: Bool) }
    @Published var page: Page = .home
    @Published var authorization: UNAuthorizationStatus = .notDetermined
    var onStart: () -> Void = {}
    var onPreview: () -> Void = {}
    var onNotifications: () -> Void = {}
    var onClose: () -> Void = {}

    func goBack() {
        page = page == .about(fromSettings: true) ? .settings : .home
    }
}

struct ContentView: View {
    @ObservedObject var timerManager: TimerManager
    @ObservedObject var settingsStore: SettingsStore
    @ObservedObject var panel: PanelModel
    @ObservedObject private var language = LanguageManager.shared

    private var title: String {
        switch panel.page {
        case .home: return "CatBreak"
        case .settings: return L10n.tr("action.settings")
        case .favorites: return L10n.tr("action.favorites")
        case .about: return L10n.tr("menu.about")
        }
    }

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            if panel.page != .home {
                HStack(spacing: 12) {
                    Button(action: panel.goBack) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(width: 32, height: 32)
                            .background(Color.secondary.opacity(0.1), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.tr("action.back"))
                    Text(title).font(.system(size: 18, weight: .bold, design: .rounded))
                    Spacer()
                    if panel.page == .favorites {
                        Text("\(settingsStore.favoriteQuotes.count)").foregroundStyle(.secondary)
                    }
                }.padding(.horizontal, 16).frame(height: 54)
                Divider().padding(.horizontal, 16)
            }
            switch panel.page {
            case .settings:
                SettingsView(timer: timerManager, settings: settingsStore, panel: panel)
            case .favorites:
                FavoritesView(settings: settingsStore).frame(maxHeight: .infinity)
            case .about:
                AboutView().frame(maxHeight: .infinity)
            case .home where settingsStore.hasStarted:
                MainView(timer: timerManager, settings: settingsStore, panel: panel)
            case .home:
                WelcomeView(settings: settingsStore, panel: panel)
            }
        }
        .frame(width: 344, height: 550)
        .background(scheme == .dark
            ? Color(red: 0.11, green: 0.11, blue: 0.13)
            : Color(red: 0.98, green: 0.98, blue: 0.99))
        .onExitCommand { panel.onClose() }
    }
}

private struct AboutView: View {
    private static let project = URL(string: "https://github.com/bbly-oneday/CatBreak")!

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 5) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable().scaledToFit().frame(width: 76, height: 76)
                    .accessibilityHidden(true)
                Text("CatBreak").font(.system(size: 23, weight: .semibold, design: .rounded))
                Text(L10n.version(info: Bundle.main.infoDictionary ?? [:],
                                  language: LanguageManager.shared.resolvedCode))
                    .foregroundStyle(.secondary).textSelection(.enabled)
            }
            Text(L10n.tr("about.description"))
                .lineSpacing(3).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Label(L10n.tr("about.privacy"), systemImage: "lock.shield")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Divider()
            HStack {
                Link(destination: Self.project) {
                    Label(L10n.tr("about.github"), systemImage: "arrow.up.right.square")
                }
                Spacer()
                Link(destination: Self.project.appendingPathComponent("issues")) {
                    Label(L10n.tr("about.feedback"), systemImage: "bubble.left")
                }
            }
        }
        .padding(22)
    }
}

private struct FavoritesView: View {
    @ObservedObject var settings: SettingsStore
    @State private var pendingRemoval: String?

    var body: some View {
        if settings.favoriteQuotes.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "heart").font(.largeTitle).foregroundStyle(.orange)
                Text(L10n.tr("favorites.empty")).font(.headline)
                Text(L10n.tr("favorites.hint"))
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }.padding(32)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(settings.favoriteQuotes, id: \.self) { text in
                        let quote = QuoteText(text)
                        VStack(alignment: .leading, spacing: 10) {
                            Text(verbatim: quote.body)
                                .font(.system(size: 15, design: .serif))
                                .lineSpacing(5)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                            if let credit = quote.credit {
                                Text(verbatim: credit).foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                            }
                            HStack {
                                Spacer()
                                if pendingRemoval == text {
                                    Button(L10n.tr("quote.keep")) { pendingRemoval = nil }
                                    Button(L10n.tr("quote.remove"), role: .destructive) {
                                        pendingRemoval = nil
                                        settings.toggleFavorite(text)
                                    }
                                } else {
                                    Button { pendingRemoval = text } label: {
                                        Label(L10n.tr("quote.remove"), systemImage: "heart.fill")
                                            .font(.callout)
                                    }.buttonStyle(.plain).foregroundStyle(.secondary)
                                }
                            }
                        }
                        Divider()
                    }
                }.padding(20)
            }
        }
    }
}

private struct WelcomeView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var panel: PanelModel
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Brand()
            Divider()
            Spacer()
            Text(L10n.tr("intro.title")).font(.title2.bold())
            Text(String(format: L10n.tr("status.plan"), L10n.duration(settings.usageLimitSeconds),
                        L10n.duration(settings.breakDurationSeconds))).font(.headline)
            Text(L10n.tr("intro.detail")).fixedSize(horizontal: false, vertical: true)
            if panel.authorization != .authorized {
                Text(L10n.tr("intro.notification")).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                NotificationButton(panel: panel)
            }
            Spacer()
            HStack(spacing: 8) {
                Button(action: panel.onPreview) {
                    Label(L10n.tr("action.preview"), systemImage: "play.circle")
                }
                FavoritesButton(panel: panel).frame(width: 88)
                SettingsButton(panel: panel).frame(width: 88)
            }
            .labelStyle(CompactLabelStyle())
            .buttonStyle(PanelButtonStyle())
            Button(action: panel.onStart) {
                Text(L10n.tr("action.start")).frame(maxWidth: .infinity)
            }.buttonStyle(PanelButtonStyle(tint: .blue, emphasis: true))
        }.padding(16)
    }
}

private struct MainView: View {
    @ObservedObject var timer: TimerManager
    @ObservedObject var settings: SettingsStore
    @ObservedObject var panel: PanelModel
    @Environment(\.colorScheme) private var scheme

    private var badge: (text: String, color: Color) {
        if timer.isProtected { return ("badge.protected", .blue) }
        switch timer.state {
        case .idle: return ("badge.idle", .secondary)
        case .monitoring: return ("badge.running", .green)
        case .warning: return ("badge.warning", .orange)
        case .paused: return ("badge.paused", .gray)
        case .breaking: return ("status.breaking", .mint)
        }
    }

    private var heading: String {
        if timer.isDeferred { return "status.deferred" }
        if timer.isUserAway { return "status.paused" }
        if timer.isInterrupted { return "status.resumeSoon" }
        if timer.inGrace { return "status.grace" }
        if timer.isWarning { return "status.soon" }
        return timer.state == .idle ? "status.idleHint" : "status.work"
    }

    private var pending: Bool {
        timer.state != .idle && (timer.cycleLimit != settings.usageLimitSeconds ||
                                timer.cycleBreak != settings.breakDurationSeconds)
    }

    private var header: some View {
        HStack {
            Brand()
            Spacer()
            HStack(spacing: 6) {
                Circle().fill(badge.color).frame(width: 9, height: 9)
                    .overlay(Circle().stroke(badge.color.opacity(0.28), lineWidth: 2).padding(-2))
                Text(L10n.tr(badge.text)).font(.system(size: 12, weight: .semibold))
            }
            .padding(.horizontal, 12).frame(height: 28)
            .background(badge.color.opacity(0.11), in: Capsule())
            .overlay(Capsule(style: .circular).strokeBorder(badge.color.opacity(0.3)))
        }
    }

    private var progress: some View {
        let elapsed = timer.elapsedSeconds
        let fraction = Double(elapsed) / Double(max(1, elapsed + timer.secondsToLimit))
        let color: Color = timer.isWarning ? .orange : (timer.isUserAway ? .gray : .blue)
        let opacity = 0.4 + fraction * 0.5
        return VStack(spacing: 6) {
            GeometryReader { geo in
                Capsule().fill(Color.secondary.opacity(0.14))
                    .overlay(alignment: .leading) {
                        Capsule().fill(LinearGradient(
                            colors: [color.opacity(opacity * 0.7), color.opacity(opacity)],
                            startPoint: .leading, endPoint: .trailing
                        )).frame(width: geo.size.width * fraction)
                    }
            }.frame(height: 12)
            HStack {
                Text("\(Int(fraction * 100))%")
                Spacer()
                if timer.isInterrupted || pending {
                    Text(String(format: L10n.tr(timer.isInterrupted ? "status.interrupted" : "status.nextBreak"),
                                L10n.duration(timer.breakLength)))
                        .lineLimit(1).minimumScaleFactor(0.85)
                    Spacer()
                }
                Label(String(format: L10n.tr("status.worked"), L10n.clock(elapsed)),
                      systemImage: "clock").fixedSize()
            }
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .monospacedDigit().foregroundStyle(.secondary)
        }
    }

    private var timerSection: some View {
        let color: Color = timer.isWarning ? .orange : .primary
        return VStack(spacing: 8) {
            Text(L10n.tr(heading)).font(.system(size: 13, weight: .medium))
            Group {
                if timer.isDeferred {
                    Label(L10n.tr("status.shield"), systemImage: "shield.fill")
                        .font(.headline).foregroundStyle(.blue)
                } else {
                    Text(L10n.clock(timer.secondsToLimit))
                        .font(.system(size: 42, weight: .bold, design: .rounded))
                        .monospacedDigit().foregroundStyle(color)
                        .accessibilityLabel(L10n.duration(timer.secondsToLimit))
                }
            }
            .frame(minWidth: 166, minHeight: 66)
            .padding(.horizontal, 6)
            .background(color.opacity(0.085), in: RoundedRectangle(cornerRadius: 14))
            progress
        }
    }

    private var protection: some View {
        let presenting = timer.presentationRemaining > 0
        let active = timer.isInSensitiveApp
        let automatic = settings.enableSensitiveAppDetection
        let tint: Color = timer.isProtected ? .blue : (automatic ? .green : .gray)
        return HStack(spacing: 9) {
            Image(systemName: presenting ? "display" : "shield.fill")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(tint).frame(width: 32, height: 32)
                .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                if presenting {
                    Text(L10n.tr(active ? "protection.both" : "protection.active"))
                    Text(String(format: L10n.tr("protection.remaining"),
                                L10n.clock(timer.presentationRemaining)))
                        .font(.callout).monospacedDigit().foregroundStyle(.secondary)
                } else {
                    Text(L10n.tr(active ? "status.micWait" : (automatic ? "protection.ready" : "protection.off")))
                }
            }.font(.system(size: 12, weight: .medium))
            Spacer(minLength: 2)
            Button(L10n.tr(presenting ? "action.endProtection" : "action.protect")) {
                timer.togglePresentation()
            }
            .buttonStyle(.plain).font(.system(size: 12, weight: .semibold))
            .foregroundStyle(scheme == .dark ? Color.cyan : Color(red: 0.0, green: 0.35, blue: 0.72))
            .lineLimit(1).fixedSize()
            .padding(.vertical, 6)
        }
        .padding(.horizontal, 12)
        .frame(height: 56)
        .background(tint.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(tint.opacity(0.32)))
    }

    private var actions: some View {
        HStack(spacing: 8) {
            FavoritesButton(panel: panel).frame(width: 92)
            Button { timer.takeBreak() } label: {
                Label(L10n.tr(timer.isInterrupted ? "action.resume" : "action.take"),
                      systemImage: "cup.and.saucer.fill")
            }
            .buttonStyle(PanelButtonStyle(tint: scheme == .dark ? .mint : Color(red: 0.02, green: 0.44, blue: 0.4),
                                          emphasis: true))
            .disabled(timer.isProtected)
            .opacity(timer.isProtected ? 0.5 : 1)
            SettingsButton(panel: panel).frame(width: 92)
        }
        .labelStyle(CompactLabelStyle())
        .buttonStyle(PanelButtonStyle())
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Spacer()
            timerSection
            Spacer()
            Divider()
            Spacer()
            TimeControl(title: L10n.tr("settings.work"), value: $settings.usageLimitSeconds,
                        range: 60...7200, step: 30, tint: .blue)
            Spacer()
            Divider()
            Spacer()
            TimeControl(title: L10n.tr("settings.break"), value: $settings.breakDurationSeconds,
                        range: 10...1200, step: 10, tint: .mint)
            HStack {
                if pending { Text(L10n.tr("status.next")) }
                Spacer(minLength: 4)
                if timer.canSnooze {
                    Button(L10n.tr("action.delay")) { timer.snooze() }
                        .buttonStyle(.plain).foregroundStyle(.blue).fontWeight(.semibold).fixedSize()
                }
            }
            .font(.callout).foregroundStyle(.secondary)
            .frame(height: 24)
            protection
            Spacer()
            Divider()
            Spacer()
            actions
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

private struct NotificationButton: View {
    @ObservedObject var panel: PanelModel
    var body: some View {
        if panel.authorization == .authorized || panel.authorization == .provisional {
            Label(L10n.tr("settings.enabled"), systemImage: "checkmark.circle")
        } else {
            Button(L10n.tr(panel.authorization == .denied ? "action.system" : "action.notifications"),
                   action: panel.onNotifications)
            .buttonStyle(.borderless)
        }
    }
}

struct SettingsView: View {
    @ObservedObject var timer: TimerManager
    @ObservedObject var settings: SettingsStore
    @ObservedObject var panel: PanelModel
    @ObservedObject private var language = LanguageManager.shared

    private func icon(_ name: String, _ tint: Color) -> some View {
        Image(systemName: name)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: 28, height: 28)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            .accessibilityHidden(true)
    }

    private func option(_ title: String, _ symbol: String, _ tint: Color, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            HStack(spacing: 10) {
                icon(symbol, tint)
                Text(L10n.tr(title)).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var presets: some View {
        let choices = [25, 50, 60]
        let selected = choices.first { settings.usageLimitSeconds == $0 * 60 && settings.breakDurationSeconds == 300 }
        return VStack(spacing: 9) {
            HStack {
                Text(L10n.tr("settings.preset")).font(.headline)
                Spacer()
                Text(L10n.tr("settings.unit")).font(.callout).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                ForEach(choices, id: \.self) { minutes in
                    Button {
                        settings.usageLimitSeconds = minutes * 60
                        settings.breakDurationSeconds = 300
                    } label: {
                        HStack(spacing: 4) {
                            if selected == minutes { Image(systemName: "checkmark") }
                            Text("\(minutes) / 5")
                        }
                    }
                    .buttonStyle(PanelButtonStyle(tint: selected == minutes ? .blue : .primary,
                                                  emphasis: selected == minutes))
                    .accessibilityLabel(String(format: L10n.tr("status.plan"),
                                               L10n.duration(minutes * 60), L10n.duration(300)))
                    .accessibilityAddTraits(selected == minutes ? .isSelected : [])
                }
            }
            if settings.hasStarted {
                HStack {
                    if selected == nil {
                        Text(L10n.tr("settings.custom"))
                    }
                    Spacer()
                    Button(L10n.tr("settings.edit"), action: panel.goBack)
                        .buttonStyle(.borderless)
                }.font(.callout)
            } else {
                TimeControl(title: L10n.tr("settings.work"), value: $settings.usageLimitSeconds,
                            range: 60...7200, step: 30, tint: .blue)
                TimeControl(title: L10n.tr("settings.break"), value: $settings.breakDurationSeconds,
                            range: 10...1200, step: 10, tint: .mint)
            }
            if timer.state != .idle && (timer.cycleLimit != settings.usageLimitSeconds ||
                                       timer.cycleBreak != settings.breakDurationSeconds) {
                Text(L10n.tr("settings.next")).font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    presets
                    Divider()
                    VStack(alignment: .leading, spacing: 1) {
                        option("settings.mic", "shield.fill", .blue, $settings.enableSensitiveAppDetection)
                        Text(L10n.tr("settings.micDetail"))
                            .font(.callout).foregroundStyle(.secondary).padding(.leading, 38)
                    }
                    option("settings.snooze", "clock.arrow.circlepath", .orange, $settings.allowSnooze)
                    HStack(spacing: 10) {
                        icon("quote.bubble.fill", .mint)
                        Text(L10n.tr("settings.content"))
                        Spacer()
                        Picker(L10n.tr("settings.content"), selection: $settings.breakContentMode) {
                            ForEach(BreakContentMode.allCases, id: \.self) { mode in
                                Text(L10n.tr("settings.\(mode.rawValue)")).tag(mode)
                            }
                        }.labelsHidden().fixedSize()
                    }
                    if MuteCapability.isSupported {
                        option("settings.mute", "speaker.slash.fill", .purple, $settings.muteOnBreak)
                    }
                    option("settings.login", "power", .indigo, $settings.launchAtLogin)
                    HStack(spacing: 10) {
                        icon("globe", .blue)
                        Text(L10n.tr("settings.language"))
                        Spacer()
                        Picker(L10n.tr("settings.language"), selection: $language.current) {
                            ForEach(LanguageManager.AppLanguage.allCases) { lang in
                                Text(lang.displayName).tag(lang)
                            }
                        }.labelsHidden().fixedSize()
                    }
                    Divider()
                    if panel.authorization == .denied {
                        Text(L10n.tr("settings.denied")).font(.callout).foregroundStyle(.secondary)
                    }
                    HStack {
                        NotificationButton(panel: panel)
                        Spacer()
                        Button(L10n.tr("action.preview"), action: panel.onPreview)
                            .disabled(timer.state == .breaking || timer.isProtected)
                    }
                }
                .toggleStyle(.switch)
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
            Divider().padding(.horizontal, 16)
            HStack(spacing: 14) {
                Button { panel.page = .about(fromSettings: true) } label: {
                    Label(L10n.tr("menu.about"), systemImage: "info.circle")
                }
                .buttonStyle(PanelButtonStyle(tint: .blue, emphasis: true))
                Button { NSApp.terminate(nil) } label: {
                    Label(L10n.tr("menu.quit"), systemImage: "xmark")
                }
                .buttonStyle(PanelButtonStyle(tint: .red, emphasis: true))
            }
            .padding(.vertical, 11).padding(.horizontal, 24)
        }
    }
}
