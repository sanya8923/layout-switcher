import Testing
@testable import SwitcherCore

/// Логика буфера последнего слова и одиночного Option.
@Suite struct EngineTests {
    func engine() -> SwitcherEngine { SwitcherEngine(keyTable: Fixture.keyTable) }

    // MARK: Перевод последнего слова

    @Test func convertsLastWord() {
        let e = engine()
        e.type(latinKeys: "ghbdtn")
        let r = e.convertBuffer(currentLayout: .latin)
        #expect(r?.deleteCount == 6)
        #expect(r?.text == "привет")
        #expect(r?.target == .cyrillic)
        #expect(r?.expectedOnScreen == "ghbdtn")
    }

    @Test func convertsRussianToLatin() {
        let e = engine()
        e.type(latinKeys: "hello", in: .cyrillic)  // те же клавиши в русской раскладке — «руддщ»
        #expect(e.displayedText == "руддщ")
        let r = e.convertBuffer(currentLayout: .cyrillic)
        #expect(r?.text == "hello")
        #expect(r?.target == .latin)
    }

    @Test func keepsCaseAndPunctuationKeys() {
        let e = engine()
        e.type(latinKeys: "Ghbdtn,")
        #expect(e.convertBuffer(currentLayout: .latin)?.text == "Приветб")
    }

    @Test func capsLockLetters() {
        let e = engine()
        for code: UInt16 in [5, 4, 11] {  // g h b при включённом Caps Lock
            let s = KeyStroke(code, caps: true)
            e.keyDown(s, modifiers: [], characters: Fixture.keyTable.character(s, in: .latin)!, currentLayout: .latin)
        }
        #expect(e.displayedText == "GHB")
        #expect(e.convertBuffer(currentLayout: .latin)?.text == "ПРИ")
    }

    @Test func trailingSpaceIsKept() {
        let e = engine()
        e.type(latinKeys: "ghbdtn ")
        let r = e.convertBuffer(currentLayout: .latin)
        #expect(r?.deleteCount == 7)
        #expect(r?.text == "привет ")
    }

    @Test func onlyTheLastWord() {
        let e = engine()
        e.type(latinKeys: "ghbdtn vbh")
        let r = e.convertBuffer(currentLayout: .latin)
        #expect(r?.deleteCount == 3)
        #expect(r?.text == "мир")
    }

    @Test func digitsInsideWord() {
        let e = engine()
        e.type(latinKeys: "rjl2")
        #expect(e.convertBuffer(currentLayout: .latin)?.text == "код2")
    }

    @Test func onlyDigitsJustSwitchesLayout() {
        let e = engine()
        e.type(latinKeys: "2026")
        let r = e.convertBuffer(currentLayout: .latin)
        #expect(r?.isLayoutSwitchOnly == true)
        #expect(r?.target == .cyrillic)
    }

    @Test func emptyBufferGivesNothing() {
        #expect(engine().convertBuffer(currentLayout: .latin) == nil)
    }

    // MARK: Двойное нажатие — откат

    @Test func secondConversionRestoresOriginal() {
        let e = engine()
        e.type(latinKeys: "ghbdtn")
        let first = e.convertBuffer(currentLayout: .latin)
        let second = e.convertBuffer(currentLayout: .cyrillic)
        #expect(first?.text == "привет")
        #expect(second?.text == "ghbdtn")
        #expect(second?.deleteCount == 6)
        #expect(second?.expectedOnScreen == "привет")
        #expect(second?.target == .latin)
    }

    @Test func undoWorksEvenIfSystemLayoutDidNotSwitch() {
        let e = engine()
        e.type(latinKeys: "ghbdtn")
        _ = e.convertBuffer(currentLayout: .latin)
        // Система не переключилась и всё ещё говорит «латиница» — откат всё равно в латиницу.
        #expect(e.convertBuffer(currentLayout: .latin)?.text == "ghbdtn")
    }

    @Test func typingContinuesAfterConversion() {
        let e = engine()
        e.type(latinKeys: "ghbdt")
        _ = e.convertBuffer(currentLayout: .latin)  // «приве», раскладка теперь русская
        e.type(latinKeys: "n", in: .cyrillic)        // «т»
        #expect(e.displayedText == "привет")
        #expect(e.convertBuffer(currentLayout: .cyrillic)?.text == "ghbdtn")
    }

    // MARK: Backspace и автоповтор

    @Test func backspaceEditsBuffer() {
        let e = engine()
        e.type(latinKeys: "ghbdtnn")
        e.press(KeyCodes.backspace)
        #expect(e.convertBuffer(currentLayout: .latin)?.text == "привет")
    }

    @Test func backspaceAfterSpaceReturnsToWord() {
        let e = engine()
        e.type(latinKeys: "ghbdtn ")
        e.press(KeyCodes.backspace)
        e.type(latinKeys: "s")
        #expect(e.convertBuffer(currentLayout: .latin)?.text == "приветы")
    }

    @Test func backspaceBeyondBufferEmptiesIt() {
        let e = engine()
        e.type(latinKeys: "ab")
        for _ in 0..<5 { e.press(KeyCodes.backspace, repeat: true) }
        #expect(e.tokens.isEmpty)
        #expect(e.convertBuffer(currentLayout: .latin) == nil)
    }

    @Test func letterAutorepeatWithPressAndHoldForgetsWord() {
        let e = engine()
        e.type(latinKeys: "ghbd")
        e.press(17, repeat: true)  // удерживают «t» — система показывает буквы с акцентами, повтор не печатается
        #expect(e.tokens.isEmpty)
        e.type(latinKeys: "n")     // эта буква не запоминается, пока не будет пробела
        #expect(e.tokens.isEmpty)
        e.type(latinKeys: " ghbdtn")
        #expect(e.convertBuffer(currentLayout: .latin)?.text == "привет")
    }

    @Test func letterAutorepeatWithoutPressAndHoldCounts() {
        let e = engine()
        e.pressAndHoldEnabled = false
        e.type(latinKeys: "f")
        e.press(3, repeat: true)
        e.press(3, repeat: true)
        #expect(e.convertBuffer(currentLayout: .latin)?.text == "ааа")
    }

    @Test func spaceAutorepeatCounts() {
        let e = engine()
        e.type(latinKeys: "ghbdtn")
        e.press(KeyCodes.space)
        e.press(KeyCodes.space, repeat: true)
        let r = e.convertBuffer(currentLayout: .latin)
        #expect(r?.deleteCount == 8)
        #expect(r?.text == "привет  ")
    }

    // MARK: Сбросы

    @Test(arguments: [KeyCodes.returnKey, KeyCodes.keypadEnter, KeyCodes.tab, KeyCodes.escape, 123, 124, 125, 126, 115, 119, 122])
    func navigationAndEnterReset(code: UInt16) {
        let e = engine()
        e.type(latinKeys: "ghbdtn")
        e.press(code)
        #expect(e.tokens.isEmpty)
    }

    @Test func shortcutsReset() {
        for mods: Modifiers in [.command, .control, .option, [.option, .shift]] {
            let e = engine()
            e.type(latinKeys: "ghbdtn")
            e.press(9, mods)
            #expect(e.tokens.isEmpty, "\(mods)")
        }
    }

    @Test func mouseAndFocusReset() {
        let e = engine()
        e.type(latinKeys: "ghbdtn")
        e.mouseDown(clickCount: 1, shift: false)
        #expect(e.tokens.isEmpty)
        e.type(latinKeys: "ghbdtn")
        e.focusChanged()
        #expect(e.tokens.isEmpty)
    }

    @Test func forwardDeleteKeepsBuffer() {
        let e = engine()
        e.type(latinKeys: "ghbdtn")
        e.press(KeyCodes.forwardDelete)
        #expect(e.convertBuffer(currentLayout: .latin)?.text == "привет")
    }

    @Test func unknownCharacterResets() {
        let e = engine()
        e.type(latinKeys: "ghb")
        // Система напечатала символ не из наших раскладок (другая раскладка, эмодзи) — слово не наше.
        e.keyDown(KeyStroke(2), modifiers: [], characters: "δ", currentLayout: nil)
        #expect(e.tokens.isEmpty)
    }

    @Test func layoutIsTakenFromPrintedCharacters() {
        let e = engine()
        // Кэш раскладки устарел и говорит «латиница», но система напечатала «р» — значит, кириллица.
        e.keyDown(KeyStroke(4), modifiers: [], characters: "р", currentLayout: .latin)
        #expect(e.displayedText == "р")
        #expect(e.convertBuffer(currentLayout: .latin)?.text == "h")
    }

    @Test func bufferIsCapped() {
        let e = engine()
        e.maxTokens = 5
        e.type(latinKeys: "ghbdtnghbdtn")
        #expect(e.tokens.count == 5)
        #expect(e.convertBuffer(currentLayout: .latin)?.deleteCount == 5)
    }

    // MARK: Одиночный Option

    @Test func singleTap() {
        #expect(engine().tapOption())
    }

    @Test func keyBetweenCancelsTap() {
        let e = engine()
        e.optionDown(at: 1, otherModifiersHeld: false)
        e.press(0, .option)
        #expect(!e.optionUp(at: 1.1))
    }

    @Test func otherModifierCancelsTap() {
        let e = engine()
        e.optionDown(at: 1, otherModifiersHeld: true)
        #expect(!e.optionUp(at: 1.1))
        e.optionDown(at: 2, otherModifiersHeld: false)
        e.modifiersChanged()
        #expect(!e.optionUp(at: 2.1))
    }

    @Test func longHoldIsNotTap() {
        let e = engine()
        e.optionDown(at: 1, otherModifiersHeld: false)
        #expect(!e.optionUp(at: 2))
    }

    @Test func mouseCancelsTap() {
        let e = engine()
        e.optionDown(at: 1, otherModifiersHeld: false)
        e.mouseDown(clickCount: 1, shift: false)
        #expect(!e.optionUp(at: 1.1))
        e.optionDown(at: 2, otherModifiersHeld: false)
        e.scrolled()
        #expect(!e.optionUp(at: 2.1))
    }

    @Test func tapDoesNotTouchBuffer() {
        let e = engine()
        e.type(latinKeys: "ghbdtn")
        #expect(e.tapOption())
        #expect(e.displayedText == "ghbdtn")
    }

    @Test func upWithoutDownIsNotTap() {
        #expect(!engine().optionUp(at: 1))
    }

    // MARK: Выделение

    @Test func selectionHints() {
        let e = engine()
        e.mouseDragged()
        #expect(e.possibleSelection)
        e.mouseDown(clickCount: 1, shift: false)
        #expect(!e.possibleSelection)
        e.mouseDown(clickCount: 2, shift: false)
        #expect(e.possibleSelection)
        e.type(latinKeys: "a")
        #expect(!e.possibleSelection)
        e.press(123, .shift)
        #expect(e.possibleSelection)
        e.press(123)
        #expect(!e.possibleSelection)
        e.press(KeyCodes.a, .command)
        #expect(e.possibleSelection)
        e.press(KeyCodes.a, [.command, .shift, .option])
        #expect(!e.possibleSelection)
        e.press(124, [.option, .shift])
        #expect(e.possibleSelection)
    }

    @Test func selectionLatinToCyrillic() {
        let e = engine()
        let r = e.convertSelection("Ghbdtn vbh", currentLayout: .latin)
        #expect(r?.text == "Привет мир")
        #expect(r?.target == .cyrillic)
        #expect(r?.deleteCount == 0)
        #expect(r?.needsPaste == false)
    }

    @Test func selectionCyrillicToLatin() {
        let e = engine()
        let r = e.convertSelection("Руддщ, цщкдв!", currentLayout: .latin)
        #expect(r?.text == "Hello^ world!")
        #expect(r?.target == .latin)
    }

    @Test func selectionDirectionByMajority() {
        let e = engine()
        #expect(e.convertSelection("ghbdtn, мир", currentLayout: .cyrillic)?.target == .cyrillic)
    }

    @Test func selectionCanBeUndoneBySecondTap() {
        let e = engine()
        _ = e.convertSelection("ghbdtn vbh", currentLayout: .latin)
        let back = e.convertBuffer(currentLayout: .cyrillic)
        #expect(back?.expectedOnScreen == "привет мир")
        #expect(back?.deleteCount == 10)
        #expect(back?.text == "ghbdtn vbh")
    }

    @Test func multilineSelectionIsPastedAndNotRemembered() {
        let e = engine()
        let r = e.convertSelection("ghbdtn\nvbh", currentLayout: .latin)
        #expect(r?.text == "привет\nмир")
        #expect(r?.needsPaste == true)
        #expect(e.tokens.isEmpty)
    }

    @Test func selectionWithNothingToConvert() {
        let e = engine()
        #expect(e.convertSelection("2026", currentLayout: .latin)?.isLayoutSwitchOnly == true)
        #expect(e.convertSelection("", currentLayout: .latin) == nil)
    }
}
