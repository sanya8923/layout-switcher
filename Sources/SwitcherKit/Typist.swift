import CoreGraphics
import Foundation
import SwitcherCore

/// Печатает и стирает текст синтетическими нажатиями. Свои нажатия помечает, чтобы перехват их пропускал.
public final class Typist {
    /// Метка в поле eventSourceUserData: «это напечатали мы».
    public static let marker: Int64 = 0x4C53_5754  // "LSWT"

    private let source: CGEventSource?
    /// Пауза между событиями: без неё часть программ теряет символы.
    public var pause: useconds_t = 2_000

    public init() {
        source = CGEventSource(stateID: .privateState)
        source?.userData = Self.marker
    }

    public func backspace(_ count: Int) {
        for _ in 0..<max(0, count) { tap(keyCode: CGKeyCode(KeyCodes.backspace), text: nil, flags: []) }
    }

    public func type(_ output: [Output]) {
        for item in output {
            // Каждый символ — отдельным событием: так его принимают и терминалы, и браузеры.
            // Shift и Caps Lock — для программ, которые сами переводят код клавиши в символ (часть терминалов).
            var flags: CGEventFlags = []
            if item.shift { flags.insert(.maskShift) }
            if item.caps { flags.insert(.maskAlphaShift) }
            for ch in item.text {
                tap(keyCode: CGKeyCode(item.keyCode ?? 0), text: String(ch), flags: flags)
            }
        }
    }

    /// Cmd+клавиша (копировать, вставить).
    public func command(_ keyCode: UInt16) {
        tap(keyCode: CGKeyCode(keyCode), text: nil, flags: .maskCommand)
    }

    private func tap(keyCode: CGKeyCode, text: String?, flags: CGEventFlags) {
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: down) else { continue }
            e.flags = flags
            if let text {
                let units = Array(text.utf16)
                e.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            }
            e.setIntegerValueField(.eventSourceUserData, value: Self.marker)
            e.post(tap: .cghidEventTap)
            usleep(pause)
        }
    }
}
