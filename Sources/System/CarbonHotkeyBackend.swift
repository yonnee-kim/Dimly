import Carbon.HIToolbox
import Foundation

protocol HotkeyBackend: AnyObject {
    /// - Returns: 등록 성공 여부. 다른 앱이 같은 조합을 선점했으면 false.
    func register(_ shortcut: Shortcut, id: UInt32, handler: @escaping () -> Void) -> Bool
    func unregisterAll()
}

/// RegisterEventHotKey 기반 전역 단축키.
/// 접근성 권한이 필요 없지만 밝기 키 같은 미디어 키는 잡을 수 없다.
final class CarbonHotkeyBackend: HotkeyBackend {
    private var handlers: [UInt32: () -> Void] = [:]
    private var hotKeyRefs: [UInt32: EventHotKeyRef] = [:]
    private var eventHandler: EventHandlerRef?
    private let signature: OSType = 0x444D4C59  // 'DMLY'

    init() {
        installEventHandler()
    }

    deinit {
        unregisterAll()
        if let eventHandler {
            RemoveEventHandler(eventHandler)
        }
    }

    func register(_ shortcut: Shortcut, id: UInt32, handler: @escaping () -> Void) -> Bool {
        unregister(id: id)

        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: signature, id: id)
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )

        guard status == noErr, let ref else { return false }

        hotKeyRefs[id] = ref
        handlers[id] = handler
        return true
    }

    func unregisterAll() {
        for id in hotKeyRefs.keys {
            unregister(id: id)
        }
    }

    private func unregister(id: UInt32) {
        if let ref = hotKeyRefs.removeValue(forKey: id) {
            UnregisterEventHotKey(ref)
        }
        handlers.removeValue(forKey: id)
    }

    fileprivate func handle(id: UInt32) {
        handlers[id]?()
    }

    private func installEventHandler() {
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let context = Unmanaged.passUnretained(self).toOpaque()

        InstallEventHandler(
            GetApplicationEventTarget(),
            hotkeyEventHandler,
            1,
            &spec,
            context,
            &eventHandler
        )
    }
}

private func hotkeyEventHandler(
    nextHandler: EventHandlerCallRef?,
    event: EventRef?,
    userInfo: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event, let userInfo else { return noErr }

    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )
    guard status == noErr else { return status }

    let backend = Unmanaged<CarbonHotkeyBackend>.fromOpaque(userInfo).takeUnretainedValue()
    // Swift 6의 동시성 검사가 DispatchQueue.main.async의 후행 클로저를
    // @MainActor @Sendable로 추론해 non-Sendable인 backend 캡처를 거부한다
    // (DisplayRegistry.swift와 동일한 사례). DispatchWorkItem을 거치면 피할 수 있다.
    let workItem = DispatchWorkItem {
        backend.handle(id: hotKeyID.id)
    }
    DispatchQueue.main.async(execute: workItem)
    return noErr
}
