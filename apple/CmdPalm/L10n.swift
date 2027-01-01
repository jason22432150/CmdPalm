import Foundation
import Observation
import SwiftUI

/// UI preference only. Never changes the host configuration, paired devices or wire locale.
enum InterfaceLanguage: String, CaseIterable, Identifiable {
    case system
    case traditionalChinese = "zh-Hant-TW"
    case english = "en"

    var id: Self { self }

    static func resolve(_ preference: Self, preferredLanguages: [String]) -> Self {
        guard preference == .system else { return preference }
        guard let first = preferredLanguages.first else { return .english }
        let parts = first.replacingOccurrences(of: "_", with: "-").lowercased().split(separator: "-")
        guard parts.first == "zh" else { return .english }
        if parts.contains("hans") { return .english }
        return parts.contains("hant") || parts.contains("tw") || parts.contains("hk") || parts.contains("mo")
            ? .traditionalChinese : .english
    }

    var locale: Locale {
        Locale(identifier: self == .traditionalChinese ? "zh-Hant-TW" : "en")
    }

    var resourceName: String {
        self == .traditionalChinese ? "zh-Hant" : "en"
    }
}

@MainActor @Observable
final class LanguageSettings {
    static let key = "interfaceLanguage"
    @ObservationIgnored private let defaults: UserDefaults
    var selection: InterfaceLanguage {
        didSet { defaults.set(selection.rawValue, forKey: Self.key) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        selection = InterfaceLanguage(rawValue: defaults.string(forKey: Self.key) ?? "") ?? .system
    }

    var effective: InterfaceLanguage { InterfaceLanguage.resolve(selection, preferredLanguages: Locale.preferredLanguages) }
}

/// Explicit native resources for both SwiftUI and AppKit; selecting the app
/// language never overrides the Mac's system permission dialogs or phone locale.
enum L10n {
    @MainActor static let settings = LanguageSettings()
    @MainActor static var language: InterfaceLanguage { settings.effective }
    @MainActor static var locale: Locale { language.locale }

    static func translated(_ key: String, language: InterfaceLanguage, arguments: [String] = [], bundle: Bundle = .main) -> String {
        let resolved = InterfaceLanguage.resolve(language, preferredLanguages: Locale.preferredLanguages)
        let localized = bundle.url(forResource: resolved.resourceName, withExtension: "lproj").flatMap(Bundle.init(url:))
        let template = localized?.localizedString(forKey: key, value: key, table: nil) ?? key
        return arguments.isEmpty ? template : String(format: template, locale: resolved.locale, arguments: arguments.map { $0 as CVarArg })
    }

    @MainActor static func text(_ key: String, _ arguments: String...) -> String {
        translated(key, language: language, arguments: arguments)
    }

    /// The browser sends these stable, app-authored deviceModel() categories.
    /// Display only: never translate device names or arbitrary/unknown model text.
    static func deviceModel(_ raw: String, language: InterfaceLanguage) -> String {
        switch raw {
        case "Android phone", "Android tablet", "Windows PC", "Browser":
            translated(raw, language: language)
        default:
            raw
        }
    }

    @MainActor static func deviceModel(_ raw: String) -> String {
        deviceModel(raw, language: language)
    }

    /// Raw host failures and notices are not UI keys. Only known messages are
    /// translated; unfamiliar details remain verbatim after a localized prefix.
    @MainActor static func diagnostic(_ raw: String) -> String {
        diagnostic(raw, language: language)
    }

    static func diagnostic(_ raw: String, language: InterfaceLanguage) -> String {
        guard InterfaceLanguage.resolve(language, preferredLanguages: Locale.preferredLanguages) == .traditionalChinese else { return raw }
        // Known core diagnostics are matched by complete text or a bounded pattern.
        // Never substitute inside arbitrary device names or technical diagnostics.
        func render(_ key: String, _ args: String...) -> String {
            translated(key, language: language, arguments: args)
        }
        if diagnosticKeys.contains(raw) { return render(raw) }
        let patterns: [(String, String)] = [
            (#"^could not start the network runtime: (.+)$"#, "Could not start the network runtime: %@"),
            (#"^could not listen on port ([0-9]+): (.+)$"#, "Could not listen on port %@: %@"),
            (#"^could not save the deck: (.+)$"#, "Could not save the deck: %@"),
            (#"^This deck is too large to save: it’s ([0-9]+) KB over the limit\. Remove some buttons, or shorten long text and sequences\.$"#, "This deck is too large to save: it’s %@ KB over the limit. Remove some buttons, or shorten long text and sequences."),
        ]
        for (pattern, key) in patterns {
            if let match = try? NSRegularExpression(pattern: pattern).firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw)) {
                let arguments = (1..<match.numberOfRanges).compactMap { Range(match.range(at: $0), in: raw).map { String(raw[$0]) } }
                return translated(key, language: language, arguments: arguments)
            }
        }
        if let marker = raw.range(of: " Check "), raw.hasSuffix(".") {
            let reason = String(raw[..<marker.lowerBound])
            let context = String(raw[marker.upperBound..<raw.index(before: raw.endIndex)])
            if diagnosticKeys.contains(reason) {
                // Keep the exact contextual name/message from the core; never invent a device or page.
                let pagePrefix = "the page "
                let buttonPrefix = "the button "
                func pageName(_ name: String) -> String {
                    name == "an unnamed page" ? render("Unnamed page") : name
                }
                let localizedContext: String
                if context.hasPrefix(pagePrefix) {
                    localizedContext = render("Page %@", pageName(String(context.dropFirst(pagePrefix.count))))
                } else if context.hasPrefix(buttonPrefix) {
                    let parts = String(context.dropFirst(buttonPrefix.count)).components(separatedBy: " on the page ")
                    if parts.count == 2 {
                        let button = parts[0] == "without a label" ? render("Unlabeled button") : parts[0]
                        localizedContext = render("Button %@ on page %@", button, pageName(parts[1]))
                    } else { localizedContext = context }
                } else { localizedContext = context }
                return render("%@ Check: %@.", render(reason), localizedContext)
            }
        }
        return render("Technical details: %@", raw)
    }
    private static let diagnosticKeys: Set<String> = [
        "CmdPalm needs Accessibility permission on the Mac to control it.",
        "CmdPalm couldn’t read its list of paired devices, so they can’t connect. Quit and reopen CmdPalm. If a device asks to pair again, its phone settings come back once it’s paired.",
        "Move CmdPalm to your Applications folder and open it from there, then turn this on.",
        "That file isn’t a CmdPalm deck, or it’s damaged.",
        "This deck has something this version of CmdPalm can’t read. If it came from a newer CmdPalm, update CmdPalm on this Mac and try again.",
        "A deck can have up to 24 pages, each with up to 64 buttons.",
        "This deck was made by a newer version of CmdPalm. Update CmdPalm on this Mac, then try again.",
        "That file isn’t a deck this version of CmdPalm can read.",
        "The deck needs at least one page.",
        "Two pages have the same ID, so CmdPalm can’t tell them apart.",
        "Pages can have 1 to 8 columns.",
        "Choose a valid Mac app for this page.",
        "Two buttons on one page have the same ID, so CmdPalm can’t tell them apart.",
        "Button colors must be hex colors, like #3b82f6.",
        "Names and labels can be up to 80 characters.",
        "Every page and button needs an ID.",
        "Page and button IDs can be up to 128 characters.",
        "The button’s icon is too long. Choose another icon.",
        "The shortcut uses a key or modifier CmdPalm doesn’t know. Choose the keys again.",
        "Text to type and shell commands can be up to 4 KB.",
        "Links can be up to 4 KB.",
        "Enter a full link, like https://example.com.",
        "Choose an app for the button to use.",
        "Enter the name of a shortcut from the Shortcuts app.",
        "The shortcut name is too long.",
        "Waits can be up to 10 seconds.",
        "Clicks can be single, double or triple.",
        "Sequences can have up to 64 steps.",
        "Sequences can be nested up to 3 levels deep.",
        "The deck changed on another device. Review your edit and save again.",
    ]
}

struct InterfaceLanguagePicker: View {
    @Bindable var settings: LanguageSettings = L10n.settings

    var title: String { L10n.translated("Language", language: settings.effective) }
    var systemTitle: String { L10n.translated("Follow System", language: settings.effective) }

    var body: some View {
        Picker(title, selection: $settings.selection) {
            Text(systemTitle).tag(InterfaceLanguage.system)
            Text(verbatim: "繁體中文（台灣）").tag(InterfaceLanguage.traditionalChinese)
            Text(verbatim: "English").tag(InterfaceLanguage.english)
        }
        .onChange(of: settings.selection) { _, _ in
            if settings === L10n.settings {
                SettingsWindowController.refreshLanguage()
                WelcomeWindowController.refreshLanguage()
            }
        }
    }
}

struct LocalizedRoot<Content: View>: View {
    let content: Content
    var body: some View { content.environment(\.locale, L10n.locale) }
}

/// Keep error state independent of the currently selected language.
struct LocalizedNativeMessage {
    let key: String
    let argument: String?
    let containsDiagnostic: Bool

    init(_ key: String, argument: String? = nil) {
        self.key = key; self.argument = argument; containsDiagnostic = false
    }
    init(_ key: String, diagnostic: String) {
        self.key = key; argument = diagnostic; containsDiagnostic = true
    }
    @MainActor var text: String {
        guard let argument else { return L10n.text(key) }
        return L10n.text(key, containsDiagnostic ? L10n.diagnostic(argument) : argument)
    }
}
