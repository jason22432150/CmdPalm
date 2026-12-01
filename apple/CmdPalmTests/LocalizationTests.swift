import Foundation
import XCTest
@testable import CmdPalm

final class LocalizationTests: XCTestCase {
    func testTraditionalChineseResources() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "zh-Hant", ofType: "lproj"))
        let bundle = try XCTUnwrap(Bundle(path: path))
        XCTAssertEqual(bundle.localizedString(forKey: "Settings…", value: nil, table: nil), "設定…")
        XCTAssertEqual(bundle.localizedString(forKey: "Trackpad", value: nil, table: nil), "觸控板")
    }
}
