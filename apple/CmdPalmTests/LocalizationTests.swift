import Foundation
import XCTest
@testable import CmdPalm

final class LocalizationTests: XCTestCase {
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
