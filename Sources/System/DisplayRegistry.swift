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

    fileprivate func scheduleReconfigureNotification() {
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
