import Testing
@testable import SwitcherCore
import SwitcherKit

/// Таблица программы строится из раскладок macOS. Проверяем, что на этом маке она совпадает с выписанной в тестах.
@Suite struct SystemLayoutTests {
    @Test func systemTablesMatchFixture() throws {
        let lat = try #require(InputSources.source(id: "com.apple.keylayout.ABC").flatMap(InputSources.layoutData))
        let cyr = try #require(InputSources.source(id: "com.apple.keylayout.Russian").flatMap(InputSources.layoutData))
        for code in Fixture.codes {
            for (shift, caps) in [(false, false), (true, false), (false, true)] {
                let s = KeyStroke(code, shift: shift, caps: caps)
                #expect(InputSources.translate(s, data: lat) == Fixture.character(s, .latin), "ABC \(s)")
                #expect(InputSources.translate(s, data: cyr) == Fixture.character(s, .cyrillic), "Russian \(s)")
            }
        }
        #expect(InputSources.translate(KeyStroke(KeyCodes.space), data: cyr) == " ")
        #expect(InputSources.translate(KeyStroke(KeyCodes.escape), data: lat) == nil)
        #expect(InputSources.translate(KeyStroke(KeyCodes.backspace), data: lat) == nil)
    }

    @Test func enabledLayoutsArePaired() {
        let sources = InputSources()
        #expect(sources.latinID == "com.apple.keylayout.ABC")
        #expect(sources.cyrillicID == "com.apple.keylayout.Russian")
        #expect(sources.buildKeyTable()?.character(KeyStroke(5), in: .cyrillic) == "п")
    }
}
