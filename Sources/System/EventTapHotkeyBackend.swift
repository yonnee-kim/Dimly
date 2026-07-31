import AppKit
// kAXTrustedCheckOptionPrompt는 ApplicationServices의 감사되지 않은 전역 상수라
// Swift 6이 동시성 안전을 증명하지 못한다. @preconcurrency로 그 진단을 완화한다.
@preconcurrency import ApplicationServices
import os

/// CGEventTap으로 맥북 밝기 키(F1/F2)를 가로챈다.
/// 접근성 권한이 필요하다.
///
/// 커서가 내장 화면에 있을 때는 이벤트를 통과시켜
/// 시스템 기본 밝기 조절이 정상 동작하게 둔다.
///
/// `CarbonHotkeyBackend`와 같은 이유로 `@MainActor`다: 이벤트 처리가 감마 적용과
/// HUD 표시로 이어지므로 항상 메인에서 일어나야 한다. `start()`가 메인 액터에서만
/// 호출되므로 런루프 소스는 항상 메인 런루프에 붙고, 탭 콜백도 메인 스레드에서
/// 도착한다는 전제가 선다.
@MainActor
final class EventTapHotkeyBackend {
    /// delta를 인자로 호출된다. 밝게는 양수, 어둡게는 음수.
    var onBrightnessKey: ((Double) -> Void)?

    private let displays: DisplayProviding
    private let logger = Logger(subsystem: "dev.yonnee.Dimly", category: "eventTap")
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    private static let brightnessUpKey = 2    // NX_KEYTYPE_BRIGHTNESS_UP
    private static let brightnessDownKey = 3  // NX_KEYTYPE_BRIGHTNESS_DOWN

    init(displays: DisplayProviding) {
        self.displays = displays
    }

    // 일반 deinit은 메인 액터로 격리되지 않아 stop()이 건드리는 eventTap/runLoopSource에
    // 접근할 수 없다. CarbonHotkeyBackend와 동일하게 `isolated deinit`(SE-0371)으로
    // 해제 시점에도 메인 액터에서 실행되게 한다.
    isolated deinit {
        stop()
    }

    static func hasAccessibilityPermission() -> Bool {
        AXIsProcessTrusted()
    }

    static func requestAccessibilityPermission() {
        let options = [
            kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
        ] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// - Returns: 탭 생성 성공 여부. 권한이 없으면 false.
    func start() -> Bool {
        guard eventTap == nil else { return true }

        let mask = CGEventMask(1 << 14)  // NSSystemDefined
        let context = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: eventTapCallback,
            userInfo: context
        ) else {
            logger.error("이벤트 탭 생성 실패. 접근성 권한을 확인하라.")
            return false
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            // 마지막 참조를 놓기 전에 무효화해야 Mach 포트가 회수된다.
            // 빠뜨리면 옵션을 껐다 켤 때마다 포트가 하나씩 샌다.
            CFMachPortInvalidate(tap)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
    }

    /// CGEvent/NSEvent에서 밝기 키 press의 delta를 뽑아낸다. 액터 상태를 건드리지
    /// 않는 순수 파싱이라 nonisolated다.
    ///
    /// nonisolated로 두는 이유: CGEvent는 Sendable이 아니라서, 탭 콜백(격리 없는
    /// C 함수)에서 이 값을 액터 격리 클로저(MainActor.assumeIsolated) 안팎에서
    /// 같이 쓰면 "격리된 클로저에 캡처된 뒤 격리 없는 코드에서 다시 쓰인다"는
    /// 잠재적 데이터 경합으로 거부당한다. 그래서 CGEvent를 만지는 파싱은 완전히
    /// 격리 밖(이 함수)에서 끝내고, 액터 쪽에는 Sendable한 Double delta만 넘긴다.
    /// - Returns: 밝기 키 down 이벤트가 아니면 nil.
    fileprivate nonisolated static func brightnessKeyDelta(for event: CGEvent) -> Double? {
        guard let nsEvent = NSEvent(cgEvent: event),
              nsEvent.subtype.rawValue == 8  // NX_SUBTYPE_AUX_CONTROL_BUTTONS
        else { return nil }

        let keyCode = (nsEvent.data1 & 0xFFFF_0000) >> 16
        let keyState = (nsEvent.data1 & 0x0000_FF00) >> 8
        let isKeyDown = keyState == 0x0A

        guard isKeyDown else { return nil }
        switch keyCode {
        case brightnessUpKey: return 1.0
        case brightnessDownKey: return -1.0
        default: return nil
        }
    }

    /// - Returns: true면 이벤트를 소비한다. false면 통과시킨다.
    fileprivate func handle(delta: Double) -> Bool {
        // 커서가 내장 화면에 있으면 시스템 기본 동작에 맡긴다
        guard let display = displays.displayUnderCursor(), !display.isBuiltin else {
            return false
        }

        // 탭 콜백은 빨리 반환해야 한다(느리면 타임아웃으로 탭이 비활성화된다).
        // 실제 조절은 다음 런루프 틱으로 미룬다.
        // Swift 6의 동시성 검사는 DispatchQueue.main.async의 후행 클로저를
        // @MainActor @Sendable로 추론해 non-Sendable인 self 캡처를 거부한다
        // (CarbonHotkeyBackend와 동일한 사례). DispatchWorkItem을 거치면 피할 수 있다.
        let workItem = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.onBrightnessKey?(delta)
            }
        }
        DispatchQueue.main.async(execute: workItem)
        return true
    }

    fileprivate func reEnableIfDisabled(type: CGEventType) {
        guard type == .tapDisabledByTimeout || type == .tapDisabledByUserInput,
              let tap = eventTap
        else { return }
        logger.notice("이벤트 탭이 비활성화되어 재활성화한다.")
        CGEvent.tapEnable(tap: tap, enable: true)
    }
}

private func eventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let backend = Unmanaged<EventTapHotkeyBackend>
        .fromOpaque(userInfo)
        .takeUnretainedValue()

    // CGEvent를 만지는 파싱은 격리 밖(nonisolated)에서 끝내 event가 액터 격리
    // 클로저 안팎에 걸쳐 쓰이지 않게 한다(Sendable이 아니라서 그렇게 쓰면 잠재적
    // 데이터 경합으로 거부당한다). 액터 쪽에는 Sendable한 delta만 넘긴다.
    let delta = EventTapHotkeyBackend.brightnessKeyDelta(for: event)

    // 탭 콜백은 nonisolated C 함수지만, 런루프 소스가 항상 메인 런루프에 붙으므로
    // (start()가 메인 액터에서만 호출된다) 실제로는 메인 스레드에서 도착한다.
    // 소비 여부를 동기적으로 결정해 즉시 돌려줘야 하므로(그래야 통과 이벤트가
    // 지연 없이 시스템 기본 처리로 이어진다) MainActor.assumeIsolated로 이 사실을
    // 단언하고 메인 액터 코드를 동기 호출한다.
    let consumed = MainActor.assumeIsolated { () -> Bool in
        backend.reEnableIfDisabled(type: type)
        guard let delta else { return false }
        return backend.handle(delta: delta)
    }

    if consumed {
        return nil
    }
    return Unmanaged.passUnretained(event)
}
