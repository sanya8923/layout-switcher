import AppKit
import ApplicationServices

/// Чтение текста в поле ввода через Accessibility: выделение и то, что стоит перед курсором.
/// Только чтение; текст не хранится.
public enum Accessibility {
    public enum Selection: Equatable {
        /// Выделен текст в поле, которое можно править.
        case editable(String)
        /// Выделен текст, который править нельзя (страница, терминал) — не трогаем.
        case readOnly
        /// Поле ответило: выделения нет.
        case none
        /// Программа не отвечает через Accessibility (не умеет или не успела).
        case unknown
    }

    public enum Check: Equatable {
        case matches
        case mismatch(String)
        case unknown
    }

    static let timeout: Float = 0.25
    private static var enabledPIDs = Set<pid_t>()
    private static let lock = NSLock()

    public static var isTrusted: Bool { AXIsProcessTrusted() }

    public static func focusedElement() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, timeout)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &value) == .success,
              let v = value, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        let element = v as! AXUIElement
        AXUIElementSetMessagingTimeout(element, timeout)
        return element
    }

    /// Chromium и Electron отдают текст полей только после этой просьбы. Делаем один раз на программу.
    public static func enableManualAccessibility(pid: pid_t) {
        lock.lock()
        let isNew = enabledPIDs.insert(pid).inserted
        lock.unlock()
        guard isNew else { return }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, timeout)
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    }

    public static func selection() -> Selection {
        guard let el = focusedElement() else { return .unknown }
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(el, kAXSelectedTextAttribute as CFString, &value)
        guard err == .success else { return .unknown }
        guard let text = value as? String, !text.isEmpty else {
            // Пустая строка при ненулевом диапазоне — программа не отдаёт текст; не знаем.
            if let r = selectedRange(el), r.length > 0 { return .unknown }
            return .none
        }
        return isEditable(el) ? .editable(text) : .readOnly
    }

    /// Совпадает ли текст перед курсором с тем, что мы помним. Если выделено что-то — не совпадает.
    public static func checkTextBeforeCaret(_ expected: String) -> Check {
        guard !expected.isEmpty, let el = focusedElement(), let range = selectedRange(el) else { return .unknown }
        if range.length > 0 { return .mismatch("выделено \(range.length)") }
        let n = expected.utf16.count
        let start = range.location - n
        guard start >= 0 else { return .mismatch("курсор ближе к началу, чем длина слова") }
        guard let actual = string(el, location: start, length: n) else { return .unknown }
        return actual == expected ? .matches : .mismatch(actual)
    }

    static func selectedRange(_ el: AXUIElement) -> CFRange? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXSelectedTextRangeAttribute as CFString, &value) == .success,
              let v = value, CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(v as! AXValue, .cfRange, &range) else { return nil }
        return range
    }

    static func string(_ el: AXUIElement, location: Int, length: Int) -> String? {
        var r = CFRange(location: location, length: length)
        if let param = AXValueCreate(.cfRange, &r) {
            var value: CFTypeRef?
            if AXUIElementCopyParameterizedAttributeValue(el, kAXStringForRangeParameterizedAttribute as CFString,
                                                          param, &value) == .success,
               let s = value as? String {
                return s
            }
        }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXValueAttribute as CFString, &value) == .success,
              let whole = value as? String else { return nil }
        let ns = whole as NSString
        guard location + length <= ns.length else { return nil }
        return ns.substring(with: NSRange(location: location, length: length))
    }

    static func isEditable(_ el: AXUIElement) -> Bool {
        var settable: DarwinBoolean = false
        if AXUIElementIsAttributeSettable(el, kAXSelectedTextAttribute as CFString, &settable) == .success,
           settable.boolValue {
            return true
        }
        var role: CFTypeRef?
        AXUIElementCopyAttributeValue(el, kAXRoleAttribute as CFString, &role)
        let editableRoles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]
        if let r = role as? String, editableRoles.contains(r) {
            var valueSettable: DarwinBoolean = false
            AXUIElementIsAttributeSettable(el, kAXValueAttribute as CFString, &valueSettable)
            return valueSettable.boolValue
        }
        // Поле внутри веб-страницы: Chrome отмечает редактируемого предка.
        var ancestor: CFTypeRef?
        return AXUIElementCopyAttributeValue(el, "AXEditableAncestor" as CFString, &ancestor) == .success
            && ancestor != nil
    }
}
