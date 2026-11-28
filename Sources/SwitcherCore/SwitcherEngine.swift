/// Модификаторы, зажатые при нажатии клавиши.
public struct Modifiers: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let shift = Modifiers(rawValue: 1 << 0)
    public static let control = Modifiers(rawValue: 1 << 1)
    public static let option = Modifiers(rawValue: 1 << 2)
    public static let command = Modifiers(rawValue: 1 << 3)
}

/// Один символ последнего слова на экране.
public enum Token: Equatable, Sendable {
    /// Набран клавишей; на экране — символ этой клавиши в раскладке `Layout`.
    case key(KeyStroke, Layout)
    /// Символ, которого нет ни в одной раскладке (из выделенного текста) — не меняется.
    case literal(String)

    var isSpace: Bool {
        if case .key(let s, _) = self { return s.keyCode == KeyCodes.space }
        return false
    }
}

/// Что напечатать: символ и клавиша, которой он набирается (для программ, которые смотрят на код клавиши).
public struct Output: Equatable, Sendable {
    public var text: String
    public var keyCode: UInt16?
    public var shift = false
    public var caps = false
}

/// Решение по нажатию Option: стереть `deleteCount` символов, напечатать `output`, переключить раскладку на `target`.
public struct Retype: Equatable, Sendable {
    public var deleteCount: Int
    public var output: [Output]
    public var target: Layout
    /// Текст с переводами строк или табуляцией: печатать нельзя (Return отправит сообщение) — только вставкой.
    public var needsPaste: Bool = false
    /// Что сейчас на экране перед курсором — для сверки перед стиранием.
    public var expectedOnScreen: String = ""

    public var text: String { output.map(\.text).joined() }
    public var isLayoutSwitchOnly: Bool { deleteCount == 0 && output.isEmpty }
}

/// Логика без системы: помнит последнее слово (только в памяти), ловит одиночное нажатие Option,
/// решает, что стереть и что напечатать. Не потокобезопасна — вызывающий держит замок.
public final class SwitcherEngine {
    public var keyTable: KeyTable
    /// Сколько символов последнего слова помним.
    public var maxTokens = 64
    /// Option, зажатый дольше, — не нажатие, а удержание (например, Option+клик передумали делать).
    public var maxOptionHold = 0.8
    /// Включено «нажми и удерживай» (всплывающие буквы с акцентами): автоповтор буквы на экран не попадает.
    public var pressAndHoldEnabled = true

    public private(set) var tokens: [Token] = []
    /// Возможно, есть выделение: тянули мышью, двойной клик, Shift+стрелки, Cmd+A.
    public private(set) var possibleSelection = false
    private var afterSeparator = false
    /// После автоповтора буквы не знаем, что на экране: не запоминаем буквы до пробела или сброса.
    private var poisoned = false
    private var optionPressedAt: Double?

    public init(keyTable: KeyTable) {
        self.keyTable = keyTable
    }

    // MARK: - События

    public func keyDown(_ stroke: KeyStroke, modifiers: Modifiers, characters: String,
                        currentLayout: Layout?, isRepeat: Bool = false) {
        optionPressedAt = nil
        let code = stroke.keyCode
        let isNavigation = KeyCodes.navigation.contains(code)

        if modifiers.contains(.command) || modifiers.contains(.control) {
            reset()
            possibleSelection = (modifiers == .command && code == KeyCodes.a)
                || (modifiers.contains(.shift) && isNavigation)
            return
        }
        if modifiers.contains(.option) {
            // Option+буква печатает особый знак, Option+стрелка ходит по словам — слово уже не наше.
            reset()
            possibleSelection = modifiers.contains(.shift) && isNavigation
            return
        }

        switch code {
        case KeyCodes.backspace:
            possibleSelection = false
            if !tokens.isEmpty {
                tokens.removeLast()
                afterSeparator = tokens.last?.isSpace ?? false
            }
        case KeyCodes.forwardDelete:
            // Стирает символ после курсора — то, что перед курсором, не меняется.
            possibleSelection = false
        case KeyCodes.space:
            possibleSelection = false
            if poisoned { poisoned = false; return }
            guard let last = tokens.last else { return }
            let layout: Layout
            if case .key(_, let l) = last { layout = l } else { layout = currentLayout ?? .latin }
            append(.key(stroke, layout))
            afterSeparator = true
        case _ where KeyCodes.characterKeys.contains(code):
            possibleSelection = false
            if isRepeat && pressAndHoldEnabled && KeyCodes.mainBlock.contains(code) {
                reset()
                poisoned = true
                return
            }
            if poisoned { return }
            guard let layout = resolveLayout(stroke, characters: characters, current: currentLayout) else {
                reset()
                return
            }
            if afterSeparator {
                tokens.removeAll()
                afterSeparator = false
            }
            append(.key(stroke, layout))
        default:
            // Return, Tab, Esc, стрелки, F-клавиши: курсор ушёл или строка закончилась.
            reset()
            possibleSelection = modifiers.contains(.shift) && isNavigation
        }
    }

    /// Option нажат. `otherModifiersHeld` — зажат ли ещё Shift, Ctrl, Cmd или второй Option.
    public func optionDown(at time: Double, otherModifiersHeld: Bool) {
        optionPressedAt = otherModifiersHeld ? nil : time
    }

    /// Option отпущен. Возвращает true, если это было одиночное нажатие.
    public func optionUp(at time: Double) -> Bool {
        defer { optionPressedAt = nil }
        guard let start = optionPressedAt else { return false }
        return time - start <= maxOptionHold
    }

    /// Нажали или отпустили другой модификатор (Shift, Ctrl, Cmd, Fn, Caps Lock).
    public func modifiersChanged() {
        optionPressedAt = nil
    }

    public func mouseDown(clickCount: Int, shift: Bool) {
        reset()
        possibleSelection = clickCount >= 2 || shift
    }

    public func mouseDragged() {
        optionPressedAt = nil
        if !tokens.isEmpty { reset() }
        possibleSelection = true
    }

    public func scrolled() {
        optionPressedAt = nil
    }

    /// Сменилась программа или окно.
    public func focusChanged() {
        reset()
    }

    public func reset() {
        tokens.removeAll()
        afterSeparator = false
        poisoned = false
        possibleSelection = false
        optionPressedAt = nil
    }

    // MARK: - Решения

    /// Что сейчас на экране перед курсором, по памяти.
    public var displayedText: String {
        tokens.map { token -> String in
            switch token {
            case .key(let s, let l): return keyTable.character(s, in: l) ?? ""
            case .literal(let t): return t
            }
        }.joined()
    }

    /// Перевести последнее слово. nil — помнить нечего.
    /// Источник — раскладка последней буквы, которая в раскладках различается; цель — другая.
    public func convertBuffer(currentLayout: Layout?) -> Retype? {
        guard !tokens.isEmpty else { return nil }
        var source: Layout?
        for token in tokens.reversed() {
            if case .key(let s, let l) = token, keyTable.differs(s) { source = l; break }
        }
        guard let from = source else {
            // Только цифры и пробелы — переводить нечего, только переключить раскладку.
            return Retype(deleteCount: 0, output: [], target: (currentLayout ?? .latin).other)
        }
        let target = from.other
        let before = displayedText
        var output: [Output] = []
        var converted: [Token] = []
        for token in tokens {
            switch token {
            case .key(let s, let l):
                let text = keyTable.character(s, in: target) ?? keyTable.character(s, in: l) ?? ""
                output.append(Output(text: text, keyCode: s.keyCode, shift: s.shift, caps: s.caps))
                converted.append(.key(s, keyTable.character(s, in: target) == nil ? l : target))
            case .literal(let t):
                output.append(Output(text: t, keyCode: nil))
                converted.append(token)
            }
        }
        tokens = converted
        possibleSelection = false
        return Retype(deleteCount: before.count, output: output, target: target, expectedOnScreen: before)
    }

    /// Перевести выделенный текст. Направление — по буквам: кириллицы больше — в латиницу, и наоборот.
    /// Выделение заменяется набором, стирать не нужно. После перевода текст в памяти — второе нажатие вернёт.
    public func convertSelection(_ text: String, currentLayout: Layout?) -> Retype? {
        guard !text.isEmpty else { return nil }
        var cyr = 0, lat = 0
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x0400...0x04FF: cyr += 1
            case 0x41...0x5A, 0x61...0x7A: lat += 1
            default: break
            }
        }
        let source: Layout = cyr > lat ? .cyrillic : (lat > cyr ? .latin : (currentLayout ?? .latin))
        let target = source.other

        var newTokens: [Token] = []
        var output: [Output] = []
        for ch in text {
            if let s = keyTable.stroke(for: ch, in: source), let t = keyTable.character(s, in: target) {
                newTokens.append(.key(s, target))
                output.append(Output(text: t, keyCode: s.keyCode, shift: s.shift))
            } else {
                newTokens.append(.literal(String(ch)))
                output.append(Output(text: String(ch), keyCode: nil))
            }
        }
        let converted = output.map(\.text).joined()
        let multiline = text.contains(where: { $0 == "\n" || $0 == "\r" || $0 == "\t" || $0 == "\u{2028}" })

        reset()
        if converted == text {
            return Retype(deleteCount: 0, output: [], target: target)
        }
        if !multiline && newTokens.count <= maxTokens {
            tokens = newTokens
            afterSeparator = newTokens.last?.isSpace ?? false
        }
        return Retype(deleteCount: 0, output: output, target: target, needsPaste: multiline)
    }

    // MARK: - Внутреннее

    private func append(_ token: Token) {
        tokens.append(token)
        if tokens.count > maxTokens { tokens.removeFirst(tokens.count - maxTokens) }
    }

    /// В какой раскладке набран символ: по тому, что реально напечатала система.
    private func resolveLayout(_ stroke: KeyStroke, characters: String, current: Layout?) -> Layout? {
        guard !characters.isEmpty else {
            return keyTable.character(stroke, in: current ?? .latin) == nil ? nil : current
        }
        let matches = Layout.allCases.filter { keyTable.character(stroke, in: $0) == characters }
        switch matches.count {
        case 1: return matches[0]
        case 2: return current ?? .latin
        default: return nil
        }
    }
}
