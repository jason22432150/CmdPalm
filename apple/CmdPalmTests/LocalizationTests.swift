import AppKit
import SwiftUI
import Testing
@testable import CmdPalm

@Suite struct LocalizationCatalogTests {
    @Test func shipsBothNativeCatalogs() throws {
        let en = try #require(Bundle.main.url(forResource: "en", withExtension: "lproj"))
        let zh = try #require(Bundle.main.url(forResource: "zh-Hant", withExtension: "lproj"))
        let enBundle = try #require(Bundle(url: en))
        let zhBundle = try #require(Bundle(url: zh))
        #expect(enBundle.localizedString(forKey: "Settings…", value: nil, table: nil) == "Settings…")
        #expect(zhBundle.localizedString(forKey: "Settings…", value: nil, table: nil) == "設定…")
        #expect(zhBundle.localizedString(forKey: "Trackpad", value: nil, table: nil) == "觸控板")
        #expect(zhBundle.localizedString(forKey: "NSLocalNetworkUsageDescription", value: nil, table: "InfoPlist").contains("區域網路"))
    }
}

@Suite @MainActor struct LanguagePreferencesTests {
    @Test func resolvesSystemAndManualOverrides() {
        for tag in ["zh-Hant", "zh-Hant-TW", "zh-TW", "zh_HK", "zh-MO"] {
            #expect(InterfaceLanguage.resolve(.system, preferredLanguages: [tag]) == .traditionalChinese)
        }
        for tag in ["zh-Hans", "zh-CN", "zh-Hans-HK", "en-US", "ja-JP", "de"] {
            #expect(InterfaceLanguage.resolve(.system, preferredLanguages: [tag]) == .english)
        }
        #expect(InterfaceLanguage.resolve(.system, preferredLanguages: []) == .english)
        #expect(InterfaceLanguage.resolve(.english, preferredLanguages: ["zh-TW"]) == .english)
        #expect(InterfaceLanguage.resolve(.traditionalChinese, preferredLanguages: ["en-US"]) == .traditionalChinese)
    }

    @Test func remembersChoiceWithoutChangingHostPreferences() throws {
        let suite = "app.cmdpalm.language.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let host = Preferences(defaults: defaults)
        host.allowShell = true
        host.customLinkAddress = "example.test"
        host.port = 8877
        let settings = LanguageSettings(defaults: defaults)
        #expect(settings.selection == .system)
        settings.selection = .traditionalChinese
        #expect(LanguageSettings(defaults: defaults).selection == .traditionalChinese)
        settings.selection = .english
        #expect(LanguageSettings(defaults: defaults).selection == .english)
        let reopened = Preferences(defaults: defaults)
        #expect(reopened.allowShell && reopened.customLinkAddress == "example.test" && reopened.port == 8877)
        defaults.set("invalid-language", forKey: LanguageSettings.key)
        #expect(LanguageSettings(defaults: defaults).selection == .system)
    }

    @Test func actualAppKitMenuChangesLanguageAndPreservesActions() {
        var pauseCount = 0
        let english = StatusMenu.makeMenu(status: "Fixture", paused: false, updatesEnabled: true, pause: { pauseCount += 1 }, settings: {}, updates: {}, quit: {}, language: .english)
        let chinese = StatusMenu.makeMenu(status: "Fixture", paused: false, updatesEnabled: true, pause: { pauseCount += 1 }, settings: {}, updates: {}, quit: {}, language: .traditionalChinese)
        #expect(english.items[1].title == "Pause Control and Viewing")
        #expect(chinese.items[1].title == "暫停控制與螢幕觀看")
        #expect(chinese.items[3].title == "設定…")
        #expect(chinese.items[6].title == "結束 CmdPalm")
        #expect(english.items.map(\.keyEquivalent) == chinese.items.map(\.keyEquivalent))
        chinese.performActionForItem(at: 1)
        #expect(pauseCount == 1)
    }

    @Test func interpolationKeepsUserIdentityAndDiagnosticDetails() {
        let name = "Studio %@ / 使用者 iPhone"
        #expect(L10n.translated("Allow “%@” to control this Mac?", language: .traditionalChinese, arguments: [name]) == "允許「\(name)」控制此 Mac 嗎？")
        #expect(L10n.translated("Port %@ is in use by another app, so CmdPalm is using %@.", language: .traditionalChinese, arguments: ["8790", "8791"]) == "連接埠 8790 正由其他應用程式使用，因此 CmdPalm 改用 8791。")
        #expect(Preferences.LinkAddress.custom.label(hostName: "", addresses: [], custom: name, language: .traditionalChinese) == "自訂 (\(name))")
        let raw = "Unknown system failure %@"
        #expect(L10n.diagnostic(raw, language: .english) == raw)
        #expect(L10n.diagnostic(raw, language: .traditionalChinese) == "技術詳細資料：\(raw)")
        #expect(L10n.diagnostic("could not listen on port 8790: EADDRINUSE", language: .traditionalChinese) == "無法在連接埠 8790 監聽：EADDRINUSE")
        #expect(L10n.diagnostic("Pages can have 1 to 8 columns. Check the page “\(name)”.", language: .traditionalChinese).contains(name))
    }
}

extension LocalizationCatalogTests {
    @Test func nativeCatalogParityFormatArgumentsAndSourceUsage() throws {
        func read(_ locale: String, _ table: String) throws -> [String: String] {
            let url = try #require(Bundle.main.url(forResource: table, withExtension: "strings", subdirectory: nil, localization: locale))
            let data = try Data(contentsOf: url)
            return try #require(PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: String])
        }
        let english = try read("en", "Localizable")
        let chinese = try read("zh-Hant", "Localizable")
        #expect(english.count >= 350)
        #expect(Set(english.keys) == Set(chinese.keys))
        let placeholders = try NSRegularExpression(pattern: #"%(?:([1-9][0-9]*)\$)?@"#)
        func indexes(_ value: String) -> [Int] {
            placeholders.matches(in: value, range: NSRange(value.startIndex..., in: value)).enumerated().map { offset, match in
                Range(match.range(at: 1), in: value).flatMap { Int(value[$0]) } ?? offset + 1
            }.sorted()
        }
        for (key, value) in english {
            #expect(key == value, "English source changed: \(key)")
            let translated = try #require(chinese[key])
            #expect(indexes(value) == indexes(translated), "Format arguments mismatch: \(key)")
            if key == "%@, %@" {
                #expect(translated == "%@、%@", "Chinese enumeration punctuation")
            } else {
                #expect(translated.range(of: #"\p{Han}"#, options: .regularExpression) != nil, "Missing Traditional Chinese text: \(key)")
            }
        }
        let permissionEnglish = try read("en", "InfoPlist")
        let permissionChinese = try read("zh-Hant", "InfoPlist")
        #expect(Set(permissionEnglish.keys) == Set(permissionChinese.keys))
        let sourceDirectory = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "CmdPalm")
        let plist = try Data(contentsOf: sourceDirectory.appending(path: "Info.plist"))
        let source = try #require(PropertyListSerialization.propertyList(from: plist, options: [], format: nil) as? [String: Any])
        #expect(Set(source.keys.filter { $0.hasSuffix("UsageDescription") }) == Set(permissionChinese.keys.filter { $0.hasSuffix("UsageDescription") }))
        let declarationRegex = try NSRegularExpression(pattern: #"(?m)^\"((?:[^\"\\]|\\.)+)\"\s*="#)
        for language in ["en", "zh-Hant"] {
            for table in ["Localizable", "InfoPlist"] {
                let resource = sourceDirectory.appending(path: "\(language).lproj/\(table).strings")
                let text = try String(contentsOf: resource, encoding: .utf8)
                let declarations = declarationRegex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range(at: 1), in: text).map { String(text[$0]) } }
                #expect(declarations.count == Set(declarations).count, "Duplicate catalog keys: \(language)/\(table)")
            }
        }
        let keyRegex = try NSRegularExpression(pattern: #"(?:L10n\.(?:text|translated)|LocalizedNativeMessage|\brender|\btitle)\(\"([^\"]+)\""#)
        let rawUIRegex = try NSRegularExpression(pattern: #"(?:\bText|\bLabel|\bButton|\bSection|\bPicker|\bToggle|\bTextField|\.help|\.accessibilityLabel|\.confirmationDialog)\(\s*\"([^\"]+)\""#)
        let intentionalVerbatim: Set<String> = ["CmdPalm", "Android", #"\(number)"#]
        let enumerator = try #require(FileManager.default.enumerator(at: sourceDirectory, includingPropertiesForKeys: nil))
        var sourceKeys = Set<String>()
        for case let file as URL in enumerator where file.pathExtension == "swift" {
            let content = try String(contentsOf: file, encoding: .utf8)
            for match in keyRegex.matches(in: content, range: NSRange(content.startIndex..., in: content)) {
                if let range = Range(match.range(at: 1), in: content) { sourceKeys.insert(String(content[range])) }
            }
            if file.path.contains("/UI/") {
                for match in rawUIRegex.matches(in: content, range: NSRange(content.startIndex..., in: content)) {
                    if let range = Range(match.range(at: 1), in: content) {
                        let key = String(content[range])
                        #expect(intentionalVerbatim.contains(key), "Unlocalized raw control label in \(file.lastPathComponent): \(key)")
                    }
                }
            }
        }
        #expect(sourceKeys.count >= 315)
        #expect(sourceKeys.subtracting(english.keys).isEmpty, "Missing source keys: \(sourceKeys.subtracting(english.keys))")
    }
}

extension LanguagePreferencesTests {
    @Test func actualSwiftUIPickerReflectsManualChoice() throws {
        let suite = "app.cmdpalm.picker.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = LanguageSettings(defaults: defaults)
        settings.selection = .english
        let view = InterfaceLanguagePicker(settings: settings)
        #expect(view.title == "Language" && view.systemTitle == "Follow System")
        let host = NSHostingView(rootView: view)
        #expect(host.fittingSize.width > 0 && host.fittingSize.height > 0)
        settings.selection = .traditionalChinese
        #expect(view.title == "語言" && view.systemTitle == "跟隨系統")
        host.rootView = InterfaceLanguagePicker(settings: settings)
        #expect(host.fittingSize.width > 0 && host.fittingSize.height > 0)
        #expect(LanguageSettings(defaults: defaults).selection == .traditionalChinese)
    }
}

extension LocalizationCatalogTests {
    @Test func canonicalDeviceModelsUseTraditionalChineseResources() {
        let models = ["Android phone": "Android 手機", "Android tablet": "Android 平板", "Windows PC": "Windows 電腦", "Browser": "瀏覽器"]
        for (model, translated) in models {
            #expect(L10n.translated(model, language: .traditionalChinese) == translated)
            #expect(L10n.translated(model, language: .english) == model)
            #expect(L10n.deviceModel(model, language: .traditionalChinese) == translated)
            #expect(L10n.deviceModel(model, language: .english) == model)
        }
        for name in ["iPhone", "iPad", "iPod touch", "Mac", "Studio Android phone", "android phone", "Browser 2", "", "自訂裝置"] {
            #expect(L10n.deviceModel(name, language: .traditionalChinese) == name)
        }
    }
}
