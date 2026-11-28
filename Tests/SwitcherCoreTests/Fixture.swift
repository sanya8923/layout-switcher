@testable import SwitcherCore

/// Раскладки, на которых написаны тесты: маковская «ABC» и маковская «Russian» (не «Russian – PC»).
/// Выписано из самих раскладок (UCKeyTranslate) 29.11.2026; совпадение с системой проверяет SystemLayoutTests.
enum Fixture {
    static let codes: [UInt16] = Array(0...35) + Array(37...47) + [50]
    static let latin = Array(#"asdfhgzxcv§bqweryt123465=97-80]ou[iplj'k;\,/nm.`"#)
    static let latinShift = Array(#"ASDFHGZXCV±BQWERYT!@#$^%+(&_*)}OU{IPLJ"K:|<?NM>~"#)
    static let cyrillic = Array("фыварпячсм>ийцукне123465=97-80ъщгхшздоэлжёб/тью]")
    static let cyrillicShift = Array(#"ФЫВАРПЯЧСМ<ИЙЦУКНЕ!"№%,:+(._;)ЪЩГХШЗДОЭЛЖЁБ?ТЬЮ["#)

    static func character(_ s: KeyStroke, _ layout: Layout) -> String? {
        if s.keyCode == KeyCodes.space { return " " }
        guard let i = codes.firstIndex(of: s.keyCode) else { return nil }
        let plain = layout == .latin ? latin[i] : cyrillic[i]
        let shifted = layout == .latin ? latinShift[i] : cyrillicShift[i]
        if s.shift { return String(shifted) }
        if s.caps && plain.isLetter { return plain.uppercased() }
        return String(plain)
    }

    static let keyTable = KeyTable.build { s, l in
        KeyCodes.mainBlock.contains(s.keyCode) || s.keyCode == KeyCodes.space ? character(s, l) : nil
    }

    static let letterCodes: [Character: UInt16] = {
        var m: [Character: UInt16] = [:]
        for (i, c) in latin.enumerated() { m[c] = codes[i] }
        return m
    }()

    /// Нажатия для строки так, как её набирают на латинской раскладке (заглавные — с Shift).
    static func strokes(latinTyping text: String) -> [KeyStroke] {
        text.map { ch in
            if ch == " " { return KeyStroke(KeyCodes.space) }
            if let i = latin.firstIndex(of: ch) { return KeyStroke(codes[i]) }
            if let i = latinShift.firstIndex(of: ch) { return KeyStroke(codes[i], shift: true) }
            fatalError("нет клавиши для \(ch)")
        }
    }
}

extension SwitcherEngine {
    /// Набрать строку так, как её напечатала бы система в раскладке `layout`.
    func type(latinKeys text: String, in layout: Layout = .latin) {
        for s in Fixture.strokes(latinTyping: text) {
            keyDown(s, modifiers: s.shift ? .shift : [], characters: keyTable.character(s, in: layout) ?? "",
                    currentLayout: layout)
        }
    }

    func press(_ code: UInt16, _ modifiers: Modifiers = [], repeat isRepeat: Bool = false, layout: Layout = .latin) {
        let s = KeyStroke(code, shift: modifiers.contains(.shift))
        keyDown(s, modifiers: modifiers, characters: keyTable.character(s, in: layout) ?? "",
                currentLayout: layout, isRepeat: isRepeat)
    }

    func tapOption(at t: Double = 100) -> Bool {
        optionDown(at: t, otherModifiersHeld: false)
        return optionUp(at: t + 0.1)
    }
}
