import Testing
@testable import SwitcherCore

/// Перевод строк RU↔EN по таблице раскладок.
@Suite struct ConversionTests {
    let map = Fixture.keyTable

    @Test func lettersBothWays() {
        #expect(map.convert("ghbdtn", from: .latin, to: .cyrillic) == "привет")
        #expect(map.convert("привет", from: .cyrillic, to: .latin) == "ghbdtn")
        #expect(map.convert("qwertyuiopasdfghjklzxcvbnm", from: .latin, to: .cyrillic) == "йцукенгшщзфывапролдячсмить")
    }

    @Test func caseIsKept() {
        #expect(map.convert("Ghbdtn", from: .latin, to: .cyrillic) == "Привет")
        #expect(map.convert("GHBDTN", from: .latin, to: .cyrillic) == "ПРИВЕТ")
        #expect(map.convert("ПрИвЕт", from: .cyrillic, to: .latin) == "GhBdTn")
    }

    @Test func punctuationKeysThatAreLettersInRussian() {
        // , . ; ' [ ] ` \ на латинице — это б ю ж э х ъ ] ё в маковской «Russian».
        #expect(map.convert(",.;'[]", from: .latin, to: .cyrillic) == "бюжэхъ")
        #expect(map.convert("<>:\"{}", from: .latin, to: .cyrillic) == "БЮЖЭХЪ")
        #expect(map.convert("\\", from: .latin, to: .cyrillic) == "ё")
        #expect(map.convert("|", from: .latin, to: .cyrillic) == "Ё")
        #expect(map.convert("ёЁ", from: .cyrillic, to: .latin) == "\\|")
        #expect(map.convert("`~", from: .latin, to: .cyrillic) == "][")
        #expect(map.convert("ещё", from: .cyrillic, to: .latin) == "to\\")
    }

    @Test func digitsStayAndShiftDigitsFollowLayout() {
        #expect(map.convert("1234567890", from: .latin, to: .cyrillic) == "1234567890")
        #expect(map.convert("1234567890", from: .cyrillic, to: .latin) == "1234567890")
        // Shift+цифры в маковской «Russian»: ! " № % , : . ; ( )
        #expect(map.convert("!@#$%^&*()", from: .latin, to: .cyrillic) == "!\"№%:,.;()")
        #expect(map.convert("!\"№%:,.;()", from: .cyrillic, to: .latin) == "!@#$%^&*()")
    }

    @Test func russianPunctuationRoundTrip() {
        // Запятая и точка в маковской «Russian» — Shift+6 и Shift+7; на латинице это ^ и &.
        #expect(map.convert("Привет, мир.", from: .cyrillic, to: .latin) == "Ghbdtn^ vbh&")
        #expect(map.convert("Ghbdtn^ vbh&", from: .latin, to: .cyrillic) == "Привет, мир.")
        #expect(map.convert("Что?", from: .cyrillic, to: .latin) == "Xnj?")
    }

    @Test func unknownCharactersStay() {
        #expect(map.convert("ghbdtn 🙂 — «ок»", from: .latin, to: .cyrillic) == "привет 🙂 — «ок»")
    }

    @Test func everyKeyRoundTrips() {
        for code in Fixture.codes {
            for shift in [false, true] {
                let s = KeyStroke(code, shift: shift)
                let lat = map.character(s, in: .latin)!
                let cyr = map.character(s, in: .cyrillic)!
                let back = map.convert(map.convert(lat, from: .latin, to: .cyrillic), from: .cyrillic, to: .latin)
                // Символ, который в одной раскладке стоит на двух клавишах (цифры, / ?), может уйти на другую клавишу;
                // буквы обязаны вернуться точно.
                if lat.first!.isLetter || cyr.first!.isLetter {
                    #expect(back == lat, "клавиша \(s): \(lat) → \(cyr) → \(back)")
                }
            }
        }
    }
}
