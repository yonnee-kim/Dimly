import AppKit

/// 밝기 조절 시 표시되는 오버레이 패널의 수명을 관리한다.
@MainActor
final class HUDController {
    private let panelSize = NSSize(width: 200, height: 200)
    private let visibleDuration: TimeInterval = 1.2
    private let fadeDuration: TimeInterval = 0.25

    private var panel: NSPanel?
    private var hudView: HUDView?
    private var dismissTimer: Timer?

    func show(level: Double, on displayFrame: CGRect) {
        let panel = existingPanel()
        hudView?.level = level

        panel.setFrame(frame(in: displayFrame), display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()

        restartDismissTimer()
    }

    private func existingPanel() -> NSPanel {
        if let panel { return panel }

        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: panelSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let effect = NSVisualEffectView(
            frame: NSRect(origin: .zero, size: panelSize)
        )
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 18
        effect.layer?.masksToBounds = true
        effect.autoresizingMask = [.width, .height]

        let view = HUDView(frame: NSRect(origin: .zero, size: panelSize))
        view.autoresizingMask = [.width, .height]
        effect.addSubview(view)

        panel.contentView = effect
        self.panel = panel
        hudView = view
        return panel
    }

    /// 대상 화면의 중앙 하단에 배치한다.
    private func frame(in displayFrame: CGRect) -> NSRect {
        guard let screen = NSScreen.screens.first(where: {
            $0.frame.intersects(convertToScreenCoordinates(displayFrame))
        }) ?? NSScreen.main else {
            return NSRect(origin: .zero, size: panelSize)
        }

        let visible = screen.frame
        return NSRect(
            x: visible.midX - panelSize.width / 2,
            y: visible.minY + 140,
            width: panelSize.width,
            height: panelSize.height
        )
    }

    /// CGDisplayBounds는 좌상단 원점, NSScreen.frame은 좌하단 원점이다.
    private func convertToScreenCoordinates(_ frame: CGRect) -> CGRect {
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return frame }
        return CGRect(
            x: frame.origin.x,
            y: primaryHeight - frame.origin.y - frame.height,
            width: frame.width,
            height: frame.height
        )
    }

    // Swift 6의 동시성 검사는 Timer.scheduledTimer와
    // NSAnimationContext.runAnimationGroup의 후행 클로저를 nonisolated로 취급해
    // MainActor 격리 멤버 호출을 거부한다. DispatchWorkItem 우회(CarbonHotkeyBackend.swift와
    // 동일한 사례로 시도)는 여기서는 통하지 않았다 — 그 사례는 Sendable 캡처 추론 문제였을 뿐
    // actor 경계를 넘나드는 문제가 아니었기 때문이다. 두 클로저 모두 실제로는 항상 메인
    // 런루프에서 실행되므로(타이머는 메인에서 예약되고, 애니메이션 콜백도 메인에서 온다)
    // MainActor.assumeIsolated로 그 사실을 단언한다.
    private func restartDismissTimer() {
        dismissTimer?.invalidate()
        dismissTimer = Timer.scheduledTimer(
            withTimeInterval: visibleDuration,
            repeats: false
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.fadeOut()
            }
        }
    }

    private func fadeOut() {
        guard let panel else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = fadeDuration
            panel.animator().alphaValue = 0
        } completionHandler: {
            MainActor.assumeIsolated {
                panel.orderOut(nil)
            }
        }
    }
}
