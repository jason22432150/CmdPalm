import Foundation
import XCTest
@testable import CmdPalm

final class LocalizationTests: XCTestCase {
    func testAppLanguagePreferencePersistsWithoutChangingOtherSettings() throws {
        let domain = "CmdPalmTests.language." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        defaults.set(8790, forKey: "port")

        XCTAssertEqual(AppLanguage.read(in: defaults, domain: domain), .system)
        AppLanguage.traditionalChinese.save(in: defaults)
        XCTAssertEqual(defaults.persistentDomain(forName: domain)?["AppleLanguages"] as? [String], ["zh-Hant"])
        XCTAssertEqual(AppLanguage.read(in: defaults, domain: domain), .traditionalChinese)
        AppLanguage.english.save(in: defaults)
        XCTAssertEqual(AppLanguage.read(in: defaults, domain: domain), .english)
        AppLanguage.system.save(in: defaults)
        XCTAssertNil(defaults.persistentDomain(forName: domain)?["AppleLanguages"])
        XCTAssertEqual(AppLanguage.read(in: defaults, domain: domain), .system)
        XCTAssertEqual(defaults.integer(forKey: "port"), 8790)
    }

    func testRecognizesMacOSPerAppLanguageVariants() throws {
        let domain = "CmdPalmTests.language." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        for identifier in ["zh-TW", "zh-Hant-TW", "zh-HK", "zh_Hant"] {
            defaults.set([identifier], forKey: "AppleLanguages")
            XCTAssertEqual(AppLanguage.read(in: defaults, domain: domain), .traditionalChinese)
        }
        defaults.set(["en-US"], forKey: "AppleLanguages")
        XCTAssertEqual(AppLanguage.read(in: defaults, domain: domain), .english)
        defaults.set(["zh-Hans"], forKey: "AppleLanguages")
        XCTAssertEqual(AppLanguage.read(in: defaults, domain: domain), .system)
    }

    func testTranslationTablesHaveMatchingKeysAndFormatParameters() throws {
        func table(_ locale: String) throws -> [String: String] {
            let folder = try XCTUnwrap(Bundle.main.url(forResource: locale, withExtension: "lproj"))
            let data = try Data(contentsOf: folder.appendingPathComponent("Localizable.strings"))
            let value = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
            return try XCTUnwrap(value as? [String: String])
        }
        let english = try table("en")
        let chinese = try table("zh-Hant")
        XCTAssertFalse(english.isEmpty)
        XCTAssertEqual(Set(english.keys), Set(chinese.keys))
        let pattern = try NSRegularExpression(pattern: "%(?:@|d|ld|lld)")
        func parameters(_ value: String) -> [String] {
            pattern.matches(in: value, range: NSRange(value.startIndex..., in: value)).compactMap {
                Range($0.range, in: value).map { String(value[$0]) }
            }.sorted()
        }
        for (key, translation) in chinese {
            XCTAssertFalse(translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, key)
            XCTAssertEqual(parameters(key), parameters(translation), key)
        }
    }

    func testTraditionalChineseResources() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "zh-Hant", ofType: "lproj"))
        let bundle = try XCTUnwrap(Bundle(path: path))
        XCTAssertEqual(bundle.localizedString(forKey: "Settings…", value: nil, table: nil), "設定…")
        XCTAssertEqual(bundle.localizedString(forKey: "Trackpad", value: nil, table: nil), "觸控板")
    }
}
