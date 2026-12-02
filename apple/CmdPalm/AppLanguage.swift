import Foundation

/// Use the same app-specific preference as macOS Language & Region.
/// Bundle localization is chosen when the process starts; never replace the
/// running bundle or change the user's system-wide language preferences.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case english = "en"
    case traditionalChinese = "zh-Hant"

    var id: Self { self }

    var title: String {
        switch self {
        case .system: L10n.text("Follow System")
        case .english: "English"
        case .traditionalChinese: "繁體中文（台灣）"
        }
    }

    private static let key = "AppleLanguages"

    static func read(in defaults: UserDefaults = .standard, domain: String? = Bundle.main.bundleIdentifier) -> Self {
        // Reading the effective default would also read global preferences or
        // Xcode's launch arguments, neither of which is an app override.
        guard let domain,
              let languages = defaults.persistentDomain(forName: domain)?[key] as? [String],
              let first = languages.first?.lowercased() else { return .system }
        let parts = first.replacingOccurrences(of: "_", with: "-").split(separator: "-")
        guard let primary = parts.first else { return .system }
        if primary == "en" { return .english }
        if primary == "zh", !parts.contains("hans"),
           parts.contains("hant") || parts.contains("tw") || parts.contains("hk") || parts.contains("mo") {
            return .traditionalChinese
        }
        return .system
    }

    /// Persist the choice for the next launch, without touching other settings.
    func save(in defaults: UserDefaults = .standard) {
        if self == .system {
            defaults.removeObject(forKey: Self.key)
        } else {
            defaults.set([rawValue], forKey: Self.key)
        }
    }
}
