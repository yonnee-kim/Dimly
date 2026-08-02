import Carbon.HIToolbox
import Foundation

/// 핫키 처리는 감마 적용과 HUD 표시로 이어지므로 항상 메인에서 일어나야 한다.
/// 프로토콜에 격리를 명시하면 구현체가 타이머를 안전하게 다룰 수 있고,
/// `@MainActor` 타입은 암묵적으로 `Sendable`이라 C 콜백에서의 캡처 문제도 풀린다.
@MainActor
protocol HotkeyBackend: AnyObject {
    /// - Returns: 등록 성공 여부. 다른 앱이 같은 조합을 선점했으면 false.
    func register(_ shortcut: Shortcut, id: UInt32, handler: @escaping () -> Void) -> Bool
    func unregisterAll()
}

/// RegisterEventHotKey 기반 전역 단축키.
/// 접근성 권한이 필요 없지만 밝기 키 같은 미디어 키는 잡을 수 없다.
@MainActor
final class CarbonHotkeyBackend: HotkeyBackend {
    private var handlers: [UInt32: () -> Void] = [:]
    private var hotKeyRefs: [UInt32: EventHotKeyRef] = [:]
    private var registered: [UInt32: (shortcut: Shortcut, handler: () -> Void)] = [:]
    private var eventHandler: EventHandlerRef?
    private let signature: OSType = 0x444D4C59  // 'DMLY'

    // 키를 누르고 있는 동안의 연속 조절. Carbon 핫키는 자동 반복을 보내지 않으므로
    // 눌림과 뗌을 직접 받아 타이머를 돌린다.
    private var repeatTimer: Timer?
    private var repeatingID: UInt32?
    private let initialDelay: TimeInterval = 0.4
    private let repeatInterval: TimeInterval = 0.04

    init() {
        installEventHandler()
    }

    // 일반 deinit은 메인 액터로 격리되지 않아 non-Sendable인 eventHandler에
    // 접근할 수 없다. `isolated deinit`(SE-0371)으로 해제 시점에도 메인 액터에서
    // 실행되게 해 액터 격리 상태를 안전하게 정리한다.
    // 이 백엔드는 앱 수명과 함께 살고, 타이머는 self를 약하게 캡처하므로
    // 해제 후 콜백은 아무 일도 하지 않는다. 이벤트 핸들러만 정리한다.
    isolated deinit {
        if let eventHandler {
            RemoveEventHandler(eventHandler)
        }
    }

    func register(_ shortcut: Shortcut, id: UInt32, handler: @escaping () -> Void) -> Bool {
        let previous = registered[id]
        unregister(id: id)
        if rawRegister(shortcut, id: id, handler: handler) { return true }
        // 새 조합 등록에 실패했다. 되돌리지 않으면 이 ID는 등록이 사라진 채 남고,
        // 설정 창은 살아 있다고 표시하면서 실제로는 아무 반응이 없게 된다.
        if let previous {
            _ = rawRegister(previous.shortcut, id: id, handler: previous.handler)
        }
        return false
    }

    private func rawRegister(_ shortcut: Shortcut, id: UInt32, handler: @escaping () -> Void) -> Bool {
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
        registered[id] = (shortcut, handler)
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
        registered.removeValue(forKey: id)
    }

    fileprivate func handlePressed(id: UInt32) {
        handlers[id]?()
        startRepeating(id: id)
    }

    fileprivate func handleReleased(id: UInt32) {
        guard repeatingID == id else { return }
        stopRepeating()
    }

    /// 초기 지연 후 반복을 시작한다. 지연이 없으면 한 번 톡 누른 것도
    /// 여러 단계 움직여 버린다.
    private func startRepeating(id: UInt32) {
        stopRepeating()
        repeatingID = id

        let timer = Timer(timeInterval: initialDelay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.beginRepeatingTicks(id: id)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        repeatTimer = timer
    }

    private func beginRepeatingTicks(id: UInt32) {
        guard repeatingID == id else { return }
        let timer = Timer(timeInterval: repeatInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.fireRepeat(id: id)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        repeatTimer = timer
    }

    private func fireRepeat(id: UInt32) {
        guard repeatingID == id else { return }
        handlers[id]?()
    }

    private func stopRepeating() {
        repeatTimer?.invalidate()
        repeatTimer = nil
        repeatingID = nil
    }

    private func installEventHandler() {
        // 눌림과 뗌을 모두 받아야 연속 조절을 시작하고 멈출 수 있다.
        var specs = [
            EventTypeSpec(
                eventClass: OSType(kEventClassKeyboard),
                eventKind: UInt32(kEventHotKeyPressed)
            ),
            EventTypeSpec(
                eventClass: OSType(kEventClassKeyboard),
                eventKind: UInt32(kEventHotKeyReleased)
            ),
        ]
        let context = Unmanaged.passUnretained(self).toOpaque()

        InstallEventHandler(
            GetApplicationEventTarget(),
            hotkeyEventHandler,
            2,
            &specs,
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
    let isPressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)

    // Swift 6의 동시성 검사는 DispatchQueue.main.async의 후행 클로저를
    // @MainActor @Sendable로 추론해 non-Sendable인 backend 캡처를 거부한다
    // (DisplayRegistry.swift와 동일한 사례). DispatchWorkItem을 거치면 피할 수 있다.
    let workItem = DispatchWorkItem {
        MainActor.assumeIsolated {
            if isPressed {
                backend.handlePressed(id: hotKeyID.id)
            } else {
                backend.handleReleased(id: hotKeyID.id)
            }
        }
    }
    DispatchQueue.main.async(execute: workItem)
    return noErr
}
