import XCTest
@testable import TomatoCore

final class LanguageTests: XCTestCase {
    func testSystemChoiceMatchesWindowsChineseFallback() {
        for languages in [["zh-CN"], ["zh-Hant-HK", "en-US"], ["zh_TW"], ["ZH-hans"]] {
            XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: languages), .simplifiedChinese)
        }
        for languages in [[String](), ["en-US", "zh-CN"], ["fr-FR"], [""], ["zhuang"]] {
            XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: languages), .english)
        }
    }

    func testExplicitSelectionOverridesSystemLanguage() {
        XCTAssertEqual(AppLanguage.english.text("Ready", "就绪", preferredLanguages: ["zh-CN"]), "Ready")
        XCTAssertEqual(AppLanguage.simplifiedChinese.text("Ready", "就绪", preferredLanguages: ["en-US"]), "就绪")
        XCTAssertEqual(AppLanguage.system.text("Ready", "就绪", preferredLanguages: ["zh-TW"]), "就绪")
    }

    func testLegacyAndUnknownChoicesKeepSystemDefault() throws {
        for json in ["{}", "{\"language\":null}", "{\"language\":\"de\"}", "{\"language\":7}"] {
            XCTAssertEqual(try JSONDecoder().decode(TimerState.self, from: Data(json.utf8)).language, .system)
        }
        for choice in [nil, "EN", "zh", "unsupported"] {
            XCTAssertEqual(AppLanguage(preference: choice), .system)
        }
    }

    func testLanguageSelectionPersistsWithoutChangingActiveSession() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = StateStore(url: directory.appendingPathComponent("state.json"))
        var state = TimerState()
        state.duration = 1517
        state.start(at: Date(timeIntervalSince1970: 1797200000.123456))
        state.x = -1300.5; state.y = 317.25
        state.wheelSound = false; state.effectsSound = false; state.launchAtLogin = false
        let original = state
        for choice in AppLanguage.allCases {
            state.language = choice
            try store.save(state)
            let restored = try store.load()
            XCTAssertEqual(restored, state)
            var withoutLanguageChange = restored
            withoutLanguageChange.language = original.language
            XCTAssertEqual(withoutLanguageChange, original)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: store.url)) as? [String: Any])
            XCTAssertEqual(json["language"] as? String, choice.rawValue)
        }
    }
}
