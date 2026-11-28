/// Две раскладки, между которыми переключаемся.
public enum Layout: String, Sendable, CaseIterable {
    case latin
    case cyrillic

    public var other: Layout { self == .latin ? .cyrillic : .latin }
}

/// Нажатие клавиши без привязки к раскладке: физическая клавиша и состояние Shift / Caps Lock.
public struct KeyStroke: Hashable, Sendable, CustomStringConvertible {
    public var keyCode: UInt16
    public var shift: Bool
    public var caps: Bool

    public init(_ keyCode: UInt16, shift: Bool = false, caps: Bool = false) {
        self.keyCode = keyCode
        self.shift = shift
        self.caps = caps
    }

    public var description: String { "\(keyCode)\(shift ? "⇧" : "")\(caps ? "⇪" : "")" }
}

/// Коды клавиш macOS (kVK_*), которые важны логике.
public enum KeyCodes {
    public static let space: UInt16 = 49
    public static let backspace: UInt16 = 51
    public static let forwardDelete: UInt16 = 117
    public static let returnKey: UInt16 = 36
    public static let keypadEnter: UInt16 = 76
    public static let tab: UInt16 = 48
    public static let escape: UInt16 = 53
    public static let a: UInt16 = 0
    public static let c: UInt16 = 8
    public static let v: UInt16 = 9

    /// Клавиши основного блока, которые печатают символ (буквы, цифры, знаки). Без пробела.
    public static let mainBlock: Set<UInt16> = Set(UInt16(0)...47).subtracting([returnKey]).union([50])
    /// Цифровой блок: в обеих раскладках печатает одно и то же.
    public static let keypad: Set<UInt16> = [65, 67, 69, 75, 78, 81, 82, 83, 84, 85, 86, 87, 88, 89, 91, 92]
    public static let characterKeys: Set<UInt16> = mainBlock.union(keypad)
    /// Стрелки, Home, End, Page Up, Page Down — двигают курсор.
    public static let navigation: Set<UInt16> = [123, 124, 125, 126, 115, 119, 116, 121]
}

/// Таблица «клавиша → символ» для обеих раскладок и обратная «символ → клавиша».
public struct KeyTable: Sendable {
    private var forward: [Layout: [KeyStroke: String]]
    private var reverse: [Layout: [Character: KeyStroke]]

    public init(table: [Layout: [KeyStroke: String]]) {
        forward = table
        reverse = [:]
        for (layout, map) in table {
            var back: [Character: KeyStroke] = [:]
            // Для обратной таблицы берём только основной блок без Caps Lock:
            // сначала без Shift, потом с Shift, по возрастанию кода клавиши.
            let strokes = map.keys
                .filter { !$0.caps && (KeyCodes.mainBlock.contains($0.keyCode) || $0.keyCode == KeyCodes.space) }
                .sorted { ($0.shift ? 1 : 0, $0.keyCode) < ($1.shift ? 1 : 0, $1.keyCode) }
            for stroke in strokes {
                guard let text = map[stroke], text.count == 1, let ch = text.first else { continue }
                if back[ch] == nil { back[ch] = stroke }
            }
            reverse[layout] = back
        }
    }

    /// Строит таблицу, спрашивая символ у переданной функции (в программе — у раскладок macOS).
    public static func build(_ translate: (KeyStroke, Layout) -> String?) -> KeyTable {
        var table: [Layout: [KeyStroke: String]] = [:]
        for layout in Layout.allCases {
            var map: [KeyStroke: String] = [:]
            for code in KeyCodes.characterKeys.union([KeyCodes.space]) {
                for shift in [false, true] {
                    for caps in [false, true] {
                        let stroke = KeyStroke(code, shift: shift, caps: caps)
                        if let text = translate(stroke, layout), !text.isEmpty { map[stroke] = text }
                    }
                }
            }
            table[layout] = map
        }
        return KeyTable(table: table)
    }

    public func character(_ stroke: KeyStroke, in layout: Layout) -> String? {
        forward[layout]?[stroke]
    }

    public func stroke(for ch: Character, in layout: Layout) -> KeyStroke? {
        reverse[layout]?[ch]
    }

    /// Печатает ли клавиша разные символы в двух раскладках (буквы и часть знаков — да, цифры — нет).
    public func differs(_ stroke: KeyStroke) -> Bool {
        character(stroke, in: .latin) != character(stroke, in: .cyrillic)
    }

    /// Перевод строки, набранной в раскладке `from`, в раскладку `to` — как если бы те же клавиши нажали в `to`.
    /// Символы, которых нет в раскладке `from`, остаются как есть.
    public func convert(_ text: String, from: Layout, to: Layout) -> String {
        var out = ""
        for ch in text {
            if let s = stroke(for: ch, in: from), let t = character(s, in: to) {
                out += t
            } else {
                out.append(ch)
            }
        }
        return out
    }
}
