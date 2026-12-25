import Foundation

enum L10n {
    static var resources: Bundle {
        #if SWIFT_PACKAGE
        return .module
        #else
        return .main
        #endif
    }

    static func localized(_ key: String, language: String) -> String {
        guard let path = resources.path(forResource: language, ofType: "lproj")
                ?? resources.path(forResource: language.lowercased(), ofType: "lproj"),
              let bundle = Bundle(path: path) else { return resources.localizedString(forKey: key, value: nil, table: nil) }
        return bundle.localizedString(forKey: key, value: nil, table: nil)
    }

    @MainActor static func tr(_ key: String) -> String {
        localized(key, language: LanguageManager.shared.resolvedCode)
    }

    static func version(info: [String: Any], language: String) -> String {
        guard let version = info["CFBundleShortVersionString"] as? String, !version.isEmpty else {
            return localized("about.development", language: language)
        }
        let label = String(format: localized("about.version", language: language), version)
        guard let build = info["CFBundleVersion"] as? String, !build.isEmpty else { return label }
        return "\(label) (\(build))"
    }

    static func clock(_ seconds: Int) -> String {
        String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    static func endTime(_ date: Date) -> String {
        let time = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        return String(format: "%02d:%02d:%02d", time.hour ?? 0, time.minute ?? 0, time.second ?? 0)
    }

    @MainActor static func duration(_ seconds: Int) -> String {
        let minutes = seconds / 60, rest = seconds % 60
        let english = LanguageManager.shared.current == .en
        let m = english ? "\(minutes) min" : "\(minutes) 分钟"
        let s = english ? "\(rest) sec" : "\(rest) 秒"
        if minutes == 0 { return s }
        if rest == 0 { return m }
        return english ? "\(minutes)m \(rest)s" : "\(minutes) 分 \(rest) 秒"
    }

    @MainActor static func reminder(remaining: Int, duration: Int) -> String {
        String(format: tr("warning.body"), self.duration(remaining), self.duration(duration))
    }
}
