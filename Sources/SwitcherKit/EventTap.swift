import CoreGraphics
import Foundation

/// Перехват клавиатуры и мыши только на чтение (listen-only): события не задерживаются и не меняются,
/// даже если программа зависнет. Работает в своём потоке.
public final class EventTap {
    public typealias Handler = (CGEventType, CGEvent) -> Void

    private let handler: Handler
    private var port: CFMachPort?
    private var thread: Thread?
    private var runLoop: CFRunLoop?

    public init(handler: @escaping Handler) {
        self.handler = handler
    }

    public var isRunning: Bool { port.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    /// Запустить. false — нет разрешения «Мониторинг ввода».
    public func start() -> Bool {
        if port != nil { return true }
        let types: [CGEventType] = [.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown,
                                    .leftMouseDragged, .rightMouseDragged, .scrollWheel]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << CGEventMask($1.rawValue)) }
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap,
                                           options: .listenOnly, eventsOfInterest: mask,
                                           callback: eventTapCallback, userInfo: refcon) else {
            return false
        }
        self.port = port
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [weak self] in
            guard let self, let source = CFMachPortCreateRunLoopSource(nil, port, 0) else { ready.signal(); return }
            self.runLoop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CGEvent.tapEnable(tap: port, enable: true)
            ready.signal()
            CFRunLoopRun()
        }
        thread.name = "LayoutSwitcher.EventTap"
        thread.qualityOfService = .userInteractive
        thread.start()
        self.thread = thread
        ready.wait()
        return true
    }

    fileprivate func receive(_ type: CGEventType, _ event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            return
        }
        handler(type, event)
    }
}

private func eventTapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
                              refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    if let refcon {
        Unmanaged<EventTap>.fromOpaque(refcon).takeUnretainedValue().receive(type, event)
    }
    return Unmanaged.passUnretained(event)
}
