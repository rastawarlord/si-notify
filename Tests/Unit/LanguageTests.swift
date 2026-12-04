import XCTest
@testable import SINotify

// English and Simplified Chinese. The tests run with the device in English; the Chinese words are read
// straight from the app's zh-Hans folder. scripts/strings.py --audit checks that nothing is missing.
final class LanguageTests: XCTestCase {
    private func chinese(_ key: String) throws -> String {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "zh-Hans", ofType: "lproj"), "no Chinese in the app")
        return try XCTUnwrap(Bundle(path: path)).localizedString(forKey: key, value: "missing", table: nil)
    }

    func testTheAppCarriesChinese() throws {
        XCTAssertTrue(Bundle.main.localizations.contains("zh-Hans"))
        XCTAssertEqual(try chinese("Messages"), "消息")
        XCTAssertEqual(try chinese("Clear all"), "全部清除")
        XCTAssertEqual(try chinese("Delete forever"), "永久删除")
        XCTAssertEqual(try chinese("%lld days left"), "剩余 %lld 天")
    }

    func testThePermissionQuestionIsInChinese() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "zh-Hans", ofType: "lproj"))
        let text = try XCTUnwrap(Bundle(path: path))
            .localizedString(forKey: "NSLocalNetworkUsageDescription", value: "missing", table: "InfoPlist")
        XCTAssertTrue(text.contains("本地网络"), text)
    }

    func testSentencesJoinWithoutSpacesInChinese() {
        XCTAssertEqual(joinSentences(["One.", "Two."], language: "en"), "One. Two.")
        XCTAssertEqual(joinSentences(["一。", "二。"], language: "zh-Hans"), "一。二。")
    }

    // Chinese is written without spaces, so a search has to find words inside a sentence.
    func testSearchFindsChineseInsideASentence() {
        let list = [ServerMessage(id: "1", title: "构建完成", body: "所有检查都通过了", createdAt: "", acked: false, source: "电脑 - 小明"),
                    ServerMessage(id: "2", title: "Build finished", body: "", createdAt: "", acked: false)]
        func found(_ text: String) -> [String] { MessageFilter(text: text).apply(list).map(\.id) }
        XCTAssertEqual(found("完成"), ["1"])
        XCTAssertEqual(found("检查 小明"), ["1"])
        XCTAssertEqual(found("检查　通过"), ["1"], "the wide space Chinese keyboards type")
        XCTAssertEqual(found("失败"), [])
    }
}
