import AppKit
import CoreGraphics

final class DisplayRegistry: DisplayProviding {
    /// 디스플레이 구성이 변경되고 안정화된 뒤 호출된다.
    var onReconfigure: (() -> Void)?

    private let settleDelay: TimeInterval = 1.0

    init() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        CGDisplayRegisterReconfigurationCallback(reconfigurationCallback, context)
    }

    deinit {
        let context = Unmanaged.passUnretained(self).toOpaque()
        CGDisplayRemoveReconfigurationCallback(reconfigurationCallback, context)
    }

    var displays: [Display] {
        onlineDisplayIDs().map { id in
            Display(
                id: id,
                key: DisplayKey(displayID: id),
                name: localizedName(for: id),
                isBuiltin: CGDisplayIsBuiltin(id) != 0,
                // CGDisplayBounds는 좌상단 원점(Quartz 전역 좌표)이다.
                // NSScreen.frame은 좌하단 원점이므로 둘을 직접 비교하면 안 된다.
                // HUD 배치(Task 8)에서 이 값을 쓸 때 변환이 필요하다.
                frame: CGDisplayBounds(id)
            )
        }
    }

    func displayUnderCursor() -> Display? {
        let location = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(location) })
                ?? NSScreen.main,
              let number = screen.deviceDescription[
                NSDeviceDescriptionKey("NSScreenNumber")
              ] as? NSNumber
        else { return nil }

        let id = CGDirectDisplayID(number.uint32Value)
        return displays.first { $0.id == id }
    }

    /// 이 타입은 메인 스레드 전용이다. `onReconfigure`의 설정과 호출,
    /// `displays` 조회가 모두 메인에서 일어난다는 가정 위에 서 있다.
    /// C 콜백도 메인 런루프에서 도착한다.
    ///
    /// Swift 6의 동시성 검사는 `DispatchQueue.main.asyncAfter`의 후행 클로저를
    /// `@MainActor @Sendable`로 추론해 non-Sendable인 self 캡처를 거부한다.
    /// `DispatchWorkItem`을 거치면 그 추론을 피할 수 있지만, 그것은 검사를
    /// 우회하는 것일 뿐 안전을 보장하지 않는다. 그래서 가정을 단언으로 못박는다.
    fileprivate func scheduleReconfigureNotification() {
        assert(Thread.isMainThread, "DisplayRegistry는 메인 스레드 전용이다")
        let workItem = DispatchWorkItem { [weak self] in
            self?.onReconfigure?()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + settleDelay, execute: workItem)
    }

    private func onlineDisplayIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    private func localizedName(for id: CGDirectDisplayID) -> String {
        let screen = NSScreen.screens.first { screen in
            let number = screen.deviceDescription[
                NSDeviceDescriptionKey("NSScreenNumber")
            ] as? NSNumber
            return number?.uint32Value == id
        }
        return screen?.localizedName ?? "Display \(id)"
    }
}

private func reconfigurationCallback(
    display: CGDirectDisplayID,
    flags: CGDisplayChangeSummaryFlags,
    userInfo: UnsafeMutableRawPointer?
) {
    guard let userInfo else { return }
    let registry = Unmanaged<DisplayRegistry>.fromOpaque(userInfo).takeUnretainedValue()
    registry.scheduleReconfigureNotification()
}
