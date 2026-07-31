import AppKit

/// 밝기 표시 바. 그리기만 담당하며 화면 선택·타이머는 HUDController가 맡는다.
final class HUDView: NSView {
    /// 0.0~1.0. 밝기 하한을 0, 상한을 1로 정규화한 값이다.
    var fillRatio: Double = 1.0 {
        didSet { needsDisplay = true }
    }

    private let minIcon = NSImageView()
    private let maxIcon = NSImageView()

    private let minIconSize: CGFloat = 17
    private let maxIconSize: CGFloat = 22
    private let sidePadding: CGFloat = 22
    private let iconGap: CGFloat = 14
    private let trackHeight: CGFloat = 8
    private let dotDiameter: CGFloat = 2.5
    private let dotSpacing: CGFloat = 9

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setUpIcons()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setUpIcons() {
        configure(minIcon, symbol: "sun.min.fill")
        configure(maxIcon, symbol: "sun.max.fill")

        NSLayoutConstraint.activate([
            minIcon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: sidePadding),
            minIcon.centerYAnchor.constraint(equalTo: centerYAnchor),
            minIcon.widthAnchor.constraint(equalToConstant: minIconSize),
            minIcon.heightAnchor.constraint(equalToConstant: minIconSize),

            maxIcon.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -sidePadding),
            maxIcon.centerYAnchor.constraint(equalTo: centerYAnchor),
            maxIcon.widthAnchor.constraint(equalToConstant: maxIconSize),
            maxIcon.heightAnchor.constraint(equalToConstant: maxIconSize),
        ])
    }

    private func configure(_ view: NSImageView, symbol: String) {
        view.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        view.image?.isTemplate = true
        view.contentTintColor = .labelColor
        view.translatesAutoresizingMaskIntoConstraints = false
        addSubview(view)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let track = trackRect()
        let radius = track.height / 2

        NSColor.labelColor.withAlphaComponent(0.2).setFill()
        NSBezierPath(roundedRect: track, xRadius: radius, yRadius: radius).fill()

        drawTicks(in: track)

        let ratio = min(max(fillRatio, 0), 1)
        guard ratio > 0 else { return }
        // 채움 폭이 트랙 높이보다 작으면 캡슐이 찌그러지므로 최소치를 준다.
        let width = max(track.width * CGFloat(ratio), track.height)
        let fill = NSRect(x: track.minX, y: track.minY, width: width, height: track.height)
        NSColor.labelColor.setFill()
        NSBezierPath(roundedRect: fill, xRadius: radius, yRadius: radius).fill()
    }

    private func trackRect() -> NSRect {
        let left = sidePadding + minIconSize + iconGap
        let right = bounds.width - sidePadding - maxIconSize - iconGap
        return NSRect(
            x: left,
            y: bounds.midY - trackHeight / 2,
            width: max(right - left, 0),
            height: trackHeight
        )
    }

    /// 빈 구간의 눈금. 채움 막대가 위를 덮으므로 채워진 쪽에서는 보이지 않는다.
    private func drawTicks(in track: NSRect) {
        NSColor.labelColor.withAlphaComponent(0.35).setFill()
        var x = track.minX + dotSpacing
        while x < track.maxX - dotSpacing / 2 {
            let dot = NSRect(
                x: x - dotDiameter / 2,
                y: track.midY - dotDiameter / 2,
                width: dotDiameter,
                height: dotDiameter
            )
            NSBezierPath(ovalIn: dot).fill()
            x += dotSpacing
        }
    }
}
