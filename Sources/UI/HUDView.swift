import AppKit

/// 밝기 표시 내용. 그리기만 담당하며 화면 선택·타이머는 HUDController가 맡는다.
final class HUDView: NSView {
    private let icon = NSImageView()
    private let bar = LevelBarView()
    private let percentLabel = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setUpSubviews()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// - Parameter animated: 이미 떠 있는 HUD를 이어서 조절할 때만 true.
    ///   새로 뜰 때 이전 값에서 출발하는 움직임은 틀린 정보다.
    func update(level: Double, animated: Bool) {
        percentLabel.stringValue = "\(Int((level * 100).rounded()))%"
        bar.setRatio(BrightnessCoordinator.normalizedPosition(for: level), animated: animated)
    }

    private func setUpSubviews() {
        icon.image = NSImage(systemSymbolName: "sun.max.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold))
        icon.contentTintColor = .labelColor

        let bodySize = NSFont.preferredFont(forTextStyle: .body).pointSize
        let font = NSFont.monospacedDigitSystemFont(ofSize: bodySize, weight: .semibold)
        percentLabel.font = font
        percentLabel.textColor = .labelColor
        percentLabel.alignment = .right

        for view in [icon, bar, percentLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }

        // 자릿수가 바뀌어도 바 길이가 흔들리지 않도록 가장 긴 값 기준으로 폭을 고정한다.
        let labelWidth = ceil(("100%" as NSString).size(withAttributes: [.font: font]).width)

        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),

            bar.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 12),
            bar.centerYAnchor.constraint(equalTo: centerYAnchor),
            bar.heightAnchor.constraint(equalToConstant: 6),

            percentLabel.leadingAnchor.constraint(equalTo: bar.trailingAnchor, constant: 14),
            percentLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            percentLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            percentLabel.widthAnchor.constraint(equalToConstant: labelWidth),
        ])
    }
}

/// 캡슐 트랙과 채움. 채움 길이를 애니메이션하려고 draw(_:) 대신 레이어로 그린다.
private final class LevelBarView: NSView {
    private let fill = CALayer()
    private var ratio: Double = 1

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.addSublayer(fill)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var wantsUpdateLayer: Bool { true }

    /// 레이어 색은 CGColor라 라이트/다크 전환 때마다 여기서 다시 칠한다.
    override func updateLayer() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = NSColor.tertiaryLabelColor.cgColor
        fill.backgroundColor = NSColor.labelColor.cgColor
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        layer?.cornerRadius = bounds.height / 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fill.cornerRadius = bounds.height / 2
        fill.frame = fillFrame()
        CATransaction.commit()
    }

    func setRatio(_ ratio: Double, animated: Bool) {
        self.ratio = min(max(ratio, 0), 1)
        CATransaction.begin()
        if animated {
            CATransaction.setAnimationDuration(0.15)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        } else {
            CATransaction.setDisableActions(true)
        }
        fill.frame = fillFrame()
        CATransaction.commit()
    }

    private func fillFrame() -> CGRect {
        CGRect(x: 0, y: 0, width: bounds.width * ratio, height: bounds.height)
    }
}
