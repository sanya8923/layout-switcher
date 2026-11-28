// Проверка в живых окнах: печатает нажатия так, будто это клавиатура (без метки LayoutSwitcher), жмёт Option,
// читает текст поля через Универсальный доступ. Запуск: swiftc -O drive.swift -o drive && ./drive <команды>
// Команды: keys:<латинские клавиши>  opt  ropt  bs:<n>  click  sleep:<мс>  read  layout  sel:<n> (Shift+← n раз)
import ApplicationServices
import Carbon
import Foundation

let codes: [Character: (UInt16, Bool)] = {
    let plain = Array(#"asdfhgzxcv§bqweryt123465=97-80]ou[iplj'k;\,/nm.`"#)
    let shifted = Array(#"ASDFHGZXCV±BQWERYT!@#$^%+(&_*)}OU{IPLJ"K:|<?NM>~"#)
    let list: [UInt16] = Array(0...35) + Array(37...47) + [50]
    var m: [Character: (UInt16, Bool)] = [" ": (49, false)]
    for (i, c) in plain.enumerated() { m[c] = (list[i], false) }
    for (i, c) in shifted.enumerated() { m[c] = (list[i], true) }
    return m
}()

let src = CGEventSource(stateID: .hidSystemState)

func key(_ code: UInt16, shift: Bool = false, flags extra: CGEventFlags = []) {
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: down)!
        var f = extra
        if shift { f.insert(.maskShift) }
        e.flags = f
        e.post(tap: .cghidEventTap)
        usleep(12_000)
    }
}

func option(right: Bool) {
    let code: UInt16 = right ? 61 : 58
    let device: UInt64 = right ? 0x40 : 0x20
    let down = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: true)!
    down.type = .flagsChanged
    down.flags = CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | device)
    down.post(tap: .cghidEventTap)
    usleep(80_000)
    let up = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: false)!
    up.type = .flagsChanged
    up.flags = []
    up.post(tap: .cghidEventTap)
}

func focusedValue() -> String {
    let sys = AXUIElementCreateSystemWide()
    var v: CFTypeRef?
    guard AXUIElementCopyAttributeValue(sys, kAXFocusedUIElementAttribute as CFString, &v) == .success else {
        return "<нет фокуса AX>"
    }
    let el = v as! AXUIElement
    var role: CFTypeRef?
    AXUIElementCopyAttributeValue(el, kAXRoleAttribute as CFString, &role)
    var value: CFTypeRef?
    AXUIElementCopyAttributeValue(el, kAXValueAttribute as CFString, &value)
    return "[\(role as? String ?? "?")] \(value as? String ?? "<нет значения>")"
}

func currentLayout() -> String {
    let s = TISCopyCurrentKeyboardLayoutInputSource().takeRetainedValue()
    let p = TISGetInputSourceProperty(s, kTISPropertyInputSourceID)!
    return Unmanaged<CFString>.fromOpaque(p).takeUnretainedValue() as String
}

for arg in CommandLine.arguments.dropFirst() {
    let parts = arg.split(separator: ":", maxSplits: 1).map(String.init)
    let cmd = parts[0], val = parts.count > 1 ? parts[1] : ""
    switch cmd {
    case "keys": for ch in val { if let (c, s) = codes[ch] { key(c, shift: s) } }
    case "opt": option(right: false)
    case "ropt": option(right: true)
    case "bs": for _ in 0..<(Int(val) ?? 1) { key(51) }
    case "ret": key(36)
    case "left": for _ in 0..<(Int(val) ?? 1) { key(123) }
    case "sel": for _ in 0..<(Int(val) ?? 1) { key(123, shift: true) }
    case "selall": key(0, flags: .maskCommand)
    case "optkey": key(codes[Character(val)]!.0, flags: .maskAlternate)
    case "sleep": usleep(useconds_t((Int(val) ?? 100) * 1000))
    case "read": print("поле:", focusedValue())
    case "layout": print("раскладка:", currentLayout())
    default: print("неизвестная команда", arg)
    }
    usleep(40_000)
}
