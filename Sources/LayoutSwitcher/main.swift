import AppKit
import ApplicationServices
import SwitcherKit

/// Фоновая программа со значком в строке меню: пауза, разрешения, выход.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var switcher: Switcher!
    private var statusItem: NSStatusItem!
    private let stateItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let pauseItem = NSMenuItem(title: "Пауза", action: #selector(togglePause), keyEquivalent: "")
    private var timer: Timer?
    private var asked = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 {
            NSApp.terminate(nil)
            return
        }
        switcher = Switcher()
        buildMenu()
        askPermissionsOnce()
        tick()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.tick() }
    }

    private func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "LayoutSwitcher")
        let menu = NSMenu()
        stateItem.isEnabled = false
        menu.addItem(stateItem)
        menu.addItem(.separator())
        pauseItem.target = self
        menu.addItem(pauseItem)
        let settings = NSMenuItem(title: "Открыть настройки разрешений…", action: #selector(openSettings), keyEquivalent: "")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Выйти из LayoutSwitcher", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        statusItem.menu = menu
    }

    /// Системные окна «разрешить» — один раз за запуск.
    private func askPermissionsOnce() {
        guard !asked else { return }
        asked = true
        if !CGPreflightListenEventAccess() { CGRequestListenEventAccess() }
        if !AXIsProcessTrusted() {
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        }
    }

    private func tick() {
        if !switcher.isTapRunning, CGPreflightListenEventAccess() {
            switcher.start()
        }
        updateState()
    }

    private func updateState() {
        let state: String
        var ok = false
        if !switcher.layoutsReady {
            state = "Нет русской или английской раскладки"
        } else if !CGPreflightListenEventAccess() || !switcher.isTapRunning {
            state = "Нужно разрешение: Мониторинг ввода"
        } else if !AXIsProcessTrusted() {
            state = "Нужно разрешение: Универсальный доступ"
        } else if !switcher.isEnabled {
            state = "На паузе"
        } else {
            state = "Работает: одиночный Option переводит слово"
            ok = true
        }
        stateItem.title = state
        pauseItem.state = switcher.isEnabled ? .off : .on
        statusItem.button?.appearsDisabled = !ok
    }

    @objc private func togglePause() {
        switcher.isEnabled.toggle()
        updateState()
    }

    @objc private func openSettings() {
        let pane = AXIsProcessTrusted() ? "Privacy_ListenEvent" : "Privacy_Accessibility"
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
