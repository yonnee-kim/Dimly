import AppKit

/// 밝기 조절 시 표시되는 오버레이 패널의 수명을 관리한다.
@MainActor
final class HUDController {
    private let panelSize = NSSize(width: 360, height: 76)
    private let visibleDuration: TimeInterval = 1.2
    private let fadeDuration: TimeInterval = 0.25

    private var panel: NSPanel?
    private var hudView: HUDView?
    private var dismissTimer: Timer?

    /// show() 호출마다 증가한다. 페이드 완료 핸들러가 자기 세대가 아니면 무시하도록.
    private var generation = 0

    func show(level: Double, on displayFrame: CGRect) {
        generation += 1
        let panel = existingPanel()
        hudView?.fillRatio = Self.normalize(level)

        panel.setFrame(frame(in: displayFrame), display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()

        restartDismissTimer()
    }

    /// 밝기 하한~상한을 0~1로 편다. 하한에서 바가 완전히 비도록 하기 위함이다.
    private static func normalize(_ level: Double) -> Double {
        let range = BrightnessCoordinator.maxLevel - BrightnessCoordinator.minLevel
        guard range > 0 else { return 1 }
        return (level - BrightnessCoordinator.minLevel) / range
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

        let effect = NSVisualEffectView(frame: NSRect(origin: .zero, size: panelSize))
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 22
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

    private func restartDismissTimer() {
        dismissTimer?.invalidate()
        let scheduled = generation
        let timer = Timer(timeInterval: visibleDuration, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.fadeOut(for: scheduled)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        dismissTimer = timer
    }

    private func fadeOut(for scheduled: Int) {
        guard scheduled == generation, let panel else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = fadeDuration
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                // 페이드 도중 다시 표시됐다면 이 완료는 낡은 것이다.
                guard let self, scheduled == self.generation else { return }
                panel.orderOut(nil)
            }
        }
    }
}
