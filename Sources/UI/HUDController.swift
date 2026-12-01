import AppKit

/// 밝기 조절 시 표시되는 오버레이 패널의 수명을 관리한다.
@MainActor
final class HUDController {
    private let panelSize = NSSize(width: 300, height: 52)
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
        let target = frame(in: displayFrame)
        // 같은 화면에서 떠 있는 동안만 이어서 움직인다. 다른 화면으로 옮겨 가면
        // 바가 그 화면과 무관한 이전 값에서 출발하게 된다.
        let animated = panel.isVisible && panel.frame == target
        hudView?.update(level: level, animated: animated)

        panel.setFrame(target, display: true)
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
        // 기본값이면 orderOut 뒤 약 0.3초간 창 서버의 닫힘 전환이 이어지고,
        // 그 사이에 다시 띄운 패널은 전환이 끝날 때까지 투명하게 남는다.
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let view = HUDView(frame: NSRect(origin: .zero, size: panelSize))
        view.autoresizingMask = [.width, .height]

        panel.contentView = background(containing: view)
        self.panel = panel
        hudView = view
        return panel
    }

    /// macOS 26부터는 시스템 HUD와 같은 Liquid Glass, 그 이전은 HUD 머티리얼.
    private func background(containing view: NSView) -> NSView {
        let rect = NSRect(origin: .zero, size: panelSize)
        let radius = panelSize.height / 2

        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView(frame: rect)
            glass.cornerRadius = radius
            glass.contentView = view
            return glass
        }

        let effect = NSVisualEffectView(frame: rect)
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = radius
        effect.layer?.masksToBounds = true
        effect.addSubview(view)
        return effect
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
