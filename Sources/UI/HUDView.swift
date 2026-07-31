import AppKit

/// HUD 내용 드로잉. 윈도우 수명 관리는 HUDController가 담당한다.
final class HUDView: NSView {
    private let segmentCount = 16
    private let iconView = NSImageView()

    var level: Double = 1.0 {
        didSet { needsDisplay = true }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setUpIcon()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setUpIcon() {
        iconView.image = NSImage(
            systemSymbolName: "sun.max.fill",
            accessibilityDescription: nil
        )
        iconView.image?.isTemplate = true
        iconView.contentTintColor = .labelColor
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        NSLayoutConstraint.activate([
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.topAnchor.constraint(equalTo: topAnchor, constant: 28),
            iconView.widthAnchor.constraint(equalToConstant: 56),
            iconView.heightAnchor.constraint(equalToConstant: 56),
        ])
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        drawGauge()
    }

    private func drawGauge() {
        let gaugeWidth = bounds.width - 40
        let segmentSpacing: CGFloat = 2
        let segmentWidth = (gaugeWidth - segmentSpacing * CGFloat(segmentCount - 1))
            / CGFloat(segmentCount)
        let gaugeHeight: CGFloat = 8
        let originY: CGFloat = 24
        let filledCount = Int((level * Double(segmentCount)).rounded())

        for index in 0..<segmentCount {
            let x = 20 + (segmentWidth + segmentSpacing) * CGFloat(index)
            let rect = NSRect(x: x, y: originY, width: segmentWidth, height: gaugeHeight)
            let path = NSBezierPath(roundedRect: rect, xRadius: 1, yRadius: 1)

            if index < filledCount {
                NSColor.labelColor.setFill()
            } else {
                NSColor.labelColor.withAlphaComponent(0.25).setFill()
            }
            path.fill()
        }
    }
}
