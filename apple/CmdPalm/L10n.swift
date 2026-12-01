import Foundation

/// Localize labels passed as String instead of SwiftUI's LocalizedStringKey.
enum L10n {
    static func text(_ key: String) -> String {
        Bundle.main.localizedString(forKey: key, value: key, table: nil)
    }
}
