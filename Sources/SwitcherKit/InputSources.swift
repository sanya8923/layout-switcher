import Carbon
import Foundation
import SwitcherCore

/// Раскладки macOS: какие включены, какая сейчас, переключение, таблица символов из самой раскладки.
/// Вызывать с главного потока.
public final class InputSources {
    public private(set) var latin: TISInputSource?
    public private(set) var cyrillic: TISInputSource?

    public init() { refresh() }

    /// Найти пару «латинская + кириллическая» среди включённых раскладок.
    public func refresh() {
        latin = nil
        cyrillic = nil
        let preferredLatin = ["com.apple.keylayout.ABC", "com.apple.keylayout.US"]
        let sources = Self.enabledKeyboardLayouts()
        for id in preferredLatin {
            if let s = sources.first(where: { Self.id(of: $0) == id }) { latin = s; break }
        }
        for s in sources {
            let lang = Self.languages(of: s).first ?? ""
            if latin == nil, lang == "en" { latin = s }
            if cyrillic == nil, ["ru", "uk", "be"].contains(lang) { cyrillic = s }
        }
    }

    public var isReady: Bool { latin != nil && cyrillic != nil }

    public var latinID: String? { latin.map(Self.id(of:)) }
    public var cyrillicID: String? { cyrillic.map(Self.id(of:)) }

    public func currentLayout() -> Layout? {
        guard let cur = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue() else { return nil }
        let id = Self.id(of: cur)
        if id == latinID { return .latin }
        if id == cyrillicID { return .cyrillic }
        return nil
    }

    @discardableResult
    public func select(_ layout: Layout) -> Bool {
        guard let s = layout == .latin ? latin : cyrillic else { return false }
        return TISSelectInputSource(s) == noErr
    }

    /// Таблица символов из двух раскладок. nil — нет пары.
    public func buildKeyTable() -> KeyTable? {
        guard let lat = latin, let cyr = cyrillic,
              let latData = Self.layoutData(lat), let cyrData = Self.layoutData(cyr) else { return nil }
        return KeyTable.build { stroke, layout in
            Self.translate(stroke, data: layout == .latin ? latData : cyrData)
        }
    }

    // MARK: - Системные вызовы

    public static func enabledKeyboardLayouts() -> [TISInputSource] {
        let filter = [
            kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String,
            kTISPropertyInputSourceIsSelectCapable as String: true,
        ] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource] else {
            return []
        }
        return list.filter { layoutData($0) != nil }
    }

    /// Раскладка по идентификатору, даже если она не включена (для тестов).
    public static func source(id: String) -> TISInputSource? {
        let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
        let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource]
        return list?.first
    }

    public static func id(of s: TISInputSource) -> String {
        guard let p = TISGetInputSourceProperty(s, kTISPropertyInputSourceID) else { return "" }
        return Unmanaged<CFString>.fromOpaque(p).takeUnretainedValue() as String
    }

    static func languages(of s: TISInputSource) -> [String] {
        guard let p = TISGetInputSourceProperty(s, kTISPropertyInputSourceLanguages) else { return [] }
        return (Unmanaged<CFArray>.fromOpaque(p).takeUnretainedValue() as? [String]) ?? []
    }

    public static func layoutData(_ s: TISInputSource) -> Data? {
        guard let p = TISGetInputSourceProperty(s, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        return Unmanaged<CFData>.fromOpaque(p).takeUnretainedValue() as Data
    }

    /// Символ клавиши в раскладке — тем же способом, каким его печатает система.
    public static func translate(_ stroke: KeyStroke, data: Data) -> String? {
        var mods: UInt32 = 0
        if stroke.shift { mods |= UInt32(shiftKey) }
        if stroke.caps { mods |= UInt32(alphaLock) }
        var deadKeys: UInt32 = 0
        var length = 0
        var chars = [UniChar](repeating: 0, count: 8)
        let status = data.withUnsafeBytes { raw -> OSStatus in
            guard let layout = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return -1 }
            return UCKeyTranslate(layout, stroke.keyCode, UInt16(kUCKeyActionDown), (mods >> 8) & 0xFF,
                                  UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit),
                                  &deadKeys, chars.count, &length, &chars)
        }
        guard status == noErr, length > 0 else { return nil }
        let text = String(utf16CodeUnits: chars, count: length)
        // Управляющие символы (Esc, Del и т. п.) — не текст.
        if text.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) { return nil }
        return text
    }
}
