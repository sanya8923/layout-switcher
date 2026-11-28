import AppKit
import Carbon
import SwitcherCore

/// Связывает всё: перехват → логика → набор текста и переключение раскладки.
/// Создавать и запускать с главного потока.
public final class Switcher {
    /// Терминалы: выделенный текст в них не правится — переводим только набранное слово.
    public static let terminals: Set<String> = [
        "com.umputun.agterm", "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable",
        "net.kovidgoyal.kitty", "org.alacritty", "com.mitchellh.ghostty", "com.github.wez.wezterm",
    ]

    private enum Job {
        case retype(Retype)
        case selection(possible: Bool, current: Layout?)
    }

    private let lock = NSLock()
    private let engine: SwitcherEngine
    private let sources = InputSources()
    private let typist = Typist()
    private let performer = DispatchQueue(label: "LayoutSwitcher.performer", qos: .userInteractive)
    private var tap: EventTap?
    private var cachedLayout: Layout?
    private var busy = false
    private var enabled = true
    private var observers: [NSObjectProtocol] = []
    /// Отладка: печатать решения в stderr. Только при ручном запуске с LAYOUTSWITCHER_DEBUG=1; на диск не пишется.
    private let debug = ProcessInfo.processInfo.environment["LAYOUTSWITCHER_DEBUG"] == "1"

    public init() {
        engine = SwitcherEngine(keyTable: sources.buildKeyTable() ?? KeyTable(table: [:]))
        engine.pressAndHoldEnabled = UserDefaults.standard.object(forKey: "ApplePressAndHoldEnabled") as? Bool ?? true
        cachedLayout = sources.currentLayout()
        tap = EventTap { [weak self] type, event in self?.handle(type, event) }
        observe()
    }

    public var layoutsReady: Bool { sources.isReady }
    public var isTapRunning: Bool { tap?.isRunning ?? false }
    public var layoutNames: String { "\(sources.latinID ?? "—") / \(sources.cyrillicID ?? "—")" }

    public var isEnabled: Bool {
        get { lock.withLock { enabled } }
        set { lock.withLock { enabled = newValue; engine.reset() } }
    }

    /// Запустить перехват. false — нет разрешения «Мониторинг ввода».
    @discardableResult
    public func start() -> Bool { tap?.start() ?? false }

    // MARK: - Уведомления системы

    private func observe() {
        let ws = NSWorkspace.shared.notificationCenter
        observers.append(ws.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil,
                                        queue: .main) { [weak self] _ in
            self?.lock.withLock { self?.engine.focusChanged() }
        })
        let dnc = DistributedNotificationCenter.default()
        observers.append(dnc.addObserver(forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
                                         object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            let layout = self.sources.currentLayout()
            self.lock.withLock { self.cachedLayout = layout }
        })
        observers.append(dnc.addObserver(forName: NSNotification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String),
                                         object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.sources.refresh()
            let map = self.sources.buildKeyTable() ?? KeyTable(table: [:])
            let layout = self.sources.currentLayout()
            self.lock.withLock {
                self.engine.keyTable = map
                self.engine.reset()
                self.cachedLayout = layout
            }
        })
    }

    // MARK: - Поток перехвата

    private func handle(_ type: CGEventType, _ event: CGEvent) {
        if event.getIntegerValueField(.eventSourceUserData) == Typist.marker { return }
        lock.lock()
        defer { lock.unlock() }
        guard enabled else { return }

        switch type {
        case .keyDown:
            if IsSecureEventInputEnabled() {
                engine.reset()
                return
            }
            let flags = event.flags
            let code = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            let stroke = KeyStroke(code, shift: flags.contains(.maskShift), caps: flags.contains(.maskAlphaShift))
            var mods: Modifiers = []
            if flags.contains(.maskShift) { mods.insert(.shift) }
            if flags.contains(.maskControl) { mods.insert(.control) }
            if flags.contains(.maskAlternate) { mods.insert(.option) }
            if flags.contains(.maskCommand) { mods.insert(.command) }
            engine.keyDown(stroke, modifiers: mods, characters: Self.characters(of: event),
                           currentLayout: cachedLayout,
                           isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0)

        case .flagsChanged:
            let code = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            guard code == 58 || code == 61 else {
                engine.modifiersChanged()
                return
            }
            let raw = event.flags.rawValue
            let leftDown = raw & 0x20 != 0   // NX_DEVICELALTKEYMASK
            let rightDown = raw & 0x40 != 0  // NX_DEVICERALTKEYMASK
            let isDown = code == 58 ? leftDown : rightDown
            let t = Double(event.timestamp) / 1_000_000_000
            if isDown {
                let others: CGEventFlags = [.maskShift, .maskControl, .maskCommand]
                let held = !event.flags.intersection(others).isEmpty || (leftDown && rightDown)
                engine.optionDown(at: t, otherModifiersHeld: held)
            } else if engine.optionUp(at: t) && !(leftDown || rightDown) {
                onOptionTap()
            }

        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            engine.mouseDown(clickCount: Int(event.getIntegerValueField(.mouseEventClickState)),
                             shift: event.flags.contains(.maskShift))
        case .leftMouseDragged, .rightMouseDragged:
            engine.mouseDragged()
        case .scrollWheel:
            engine.scrolled()
        default:
            break
        }
    }

    /// Под замком, в потоке перехвата. Решение по слову — сразу, пока пользователь не набрал дальше.
    private func onOptionTap() {
        guard !busy else { return }
        if IsSecureEventInputEnabled() {
            engine.reset()
            return
        }
        let job: Job
        if let r = engine.convertBuffer(currentLayout: cachedLayout) {
            job = .retype(r)
        } else {
            job = .selection(possible: engine.possibleSelection, current: cachedLayout)
        }
        busy = true
        performer.async { [weak self] in
            guard let self else { return }
            self.run(job)
            self.lock.withLock { self.busy = false }
        }
    }

    // MARK: - Исполнение

    private func run(_ job: Job) {
        switch job {
        case .retype(let r):
            if r.isLayoutSwitchOnly {
                switchLayout(r.target)
                return
            }
            // Сверка с экраном: если там не то, что мы помним (автозамена, вставка), ничего не трогаем.
            // В терминалах курсор Accessibility не совпадает с курсором строки ввода — там не сверяем.
            let bundle = DispatchQueue.main.sync { NSWorkspace.shared.frontmostApplication?.bundleIdentifier } ?? ""
            if !Self.terminals.contains(bundle),
               case .mismatch(let actual) = Accessibility.checkTextBeforeCaret(r.expectedOnScreen) {
                log("слово: на экране «\(actual)», ждали «\(r.expectedOnScreen)» — пропуск")
                lock.withLock { engine.reset() }
                return
            }
            log("слово: «\(r.expectedOnScreen)» → «\(r.text)»")
            switchLayout(r.target)
            typist.backspace(r.deleteCount)
            typist.type(r.output)

        case .selection(let possible, let current):
            let app = DispatchQueue.main.sync { NSWorkspace.shared.frontmostApplication }
            let isTerminal = Self.terminals.contains(app?.bundleIdentifier ?? "")
            var text: String?
            if !isTerminal {
                if let pid = app?.processIdentifier { Accessibility.enableManualAccessibility(pid: pid) }
                let sel = Accessibility.selection()
                log("выделение: \(sel), признаки выделения: \(possible)")
                switch sel {
                case .editable(let t): text = t
                case .readOnly, .none: text = nil
                case .unknown: text = possible ? copySelection() : nil
                }
            }
            guard let text, let r = lock.withLock({ engine.convertSelection(text, currentLayout: current) }) else {
                if let target = current?.other { switchLayout(target) }
                return
            }
            log("выделение: «\(text)» → «\(r.text)»")
            switchLayout(r.target)
            if r.isLayoutSwitchOnly { return }
            if r.needsPaste {
                paste(r.text)
            } else {
                typist.type(r.output)
            }
        }
    }

    private func switchLayout(_ target: Layout) {
        let ok = DispatchQueue.main.sync { sources.select(target) }
        lock.withLock { cachedLayout = target }
        log("раскладка → \(target) \(ok ? "" : "(не переключилась)")")
        // Даём программе принять новую раскладку до наших нажатий.
        usleep(30_000)
    }

    // MARK: - Буфер обмена (только для программ без Accessibility и для многострочного текста)

    private typealias Snapshot = [[(NSPasteboard.PasteboardType, Data)]]

    private func snapshot() -> Snapshot {
        let pb = NSPasteboard.general
        return (pb.pasteboardItems ?? []).map { item in
            item.types.compactMap { t in item.data(forType: t).map { (t, $0) } }
        }
    }

    private func restore(_ saved: Snapshot) {
        let pb = NSPasteboard.general
        pb.clearContents()
        let items = saved.map { pairs -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (t, d) in pairs { item.setData(d, forType: t) }
            return item
        }
        if !items.isEmpty { pb.writeObjects(items) }
    }

    /// Cmd+C и прочитать, что скопировалось; буфер обмена потом вернуть как был.
    private func copySelection() -> String? {
        let (saved, before) = DispatchQueue.main.sync { (snapshot(), NSPasteboard.general.changeCount) }
        typist.command(KeyCodes.c)
        for _ in 0..<20 {
            usleep(20_000)
            let text: String?? = DispatchQueue.main.sync {
                let pb = NSPasteboard.general
                guard pb.changeCount != before else { return nil }
                let s = pb.string(forType: .string)
                restore(saved)
                return .some(s)
            }
            if let text { return text }
        }
        return nil
    }

    private func paste(_ text: String) {
        let saved = DispatchQueue.main.sync { () -> Snapshot in
            let s = snapshot()
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(text, forType: .string)
            return s
        }
        typist.command(KeyCodes.v)
        // Программа читает буфер, когда обработает Cmd+V; возвращаем старое содержимое после паузы.
        usleep(600_000)
        DispatchQueue.main.sync { restore(saved) }
    }

    // MARK: - Мелочи

    static func characters(of event: CGEvent) -> String {
        var length = 0
        var chars = [UniChar](repeating: 0, count: 8)
        event.keyboardGetUnicodeString(maxStringLength: chars.count, actualStringLength: &length, unicodeString: &chars)
        return String(utf16CodeUnits: chars, count: length)
    }

    private func log(_ message: @autoclosure () -> String) {
        guard debug else { return }
        FileHandle.standardError.write(("[LayoutSwitcher] " + message() + "\n").data(using: .utf8)!)
    }
}
