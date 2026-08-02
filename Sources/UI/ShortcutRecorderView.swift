import AppKit
import Carbon.HIToolbox

/// 키 조합을 캡처하는 커스텀 컨트롤.
@MainActor
final class ShortcutRecorderView: NSView {
    var onChange: ((Shortcut) -> Void)?

    var shortcut: Shortcut? {
        // 새 조합이 들어오면 이전 충돌 표시는 의미를 잃는다. 함께 지우지 않으면
        // 창을 닫았다 다시 열었을 때 정상 단축키가 빨간색으로 남는다.
        didSet {
            showsConflict = false
            needsDisplay = true
        }
    }

    private var isRecording = false {
        didSet { needsDisplay = true }
    }

    private var showsConflict = false

    override var acceptsFirstResponder: Bool { true }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 160, height: 26)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func showConflict() {
        showsConflict = true
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        isRecording = true
        showsConflict = false
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)
            return
        }

        if event.keyCode == UInt16(kVK_Escape) {
            isRecording = false
            return
        }

        let modifiers = carbonModifiers(from: event.modifierFlags)
        guard modifiers != 0 else { return }  // 수식자 없는 단일 키는 거부

        let captured = Shortcut(
            keyCode: UInt32(event.keyCode),
            modifiers: modifiers,
            character: event.charactersIgnoringModifiers?.uppercased()
        )
        shortcut = captured
        isRecording = false
        onChange?(captured)
    }

    override func resignFirstResponder() -> Bool {
        isRecording = false
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let border = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1),
                                  xRadius: 6, yRadius: 6)
        NSColor.controlBackgroundColor.setFill()
        border.fill()

        if isRecording {
            NSColor.controlAccentColor.setStroke()
        } else {
            NSColor.separatorColor.setStroke()
        }
        border.lineWidth = isRecording ? 2 : 1
        border.stroke()

        let text: String
        if isRecording {
            text = "키를 누르세요…"
        } else if let shortcut {
            text = shortcut.displayString
        } else {
            text = "설정 안 됨"
        }

        let color: NSColor = showsConflict ? .systemRed : .labelColor
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.preferredFont(forTextStyle: .body),
            .foregroundColor: color,
        ]
        let size = text.size(withAttributes: attributes)
        text.draw(
            at: NSPoint(
                x: bounds.midX - size.width / 2,
                y: bounds.midY - size.height / 2
            ),
            withAttributes: attributes
        )
    }

    private func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.control) { result |= UInt32(controlKey) }
        if flags.contains(.option) { result |= UInt32(optionKey) }
        if flags.contains(.shift) { result |= UInt32(shiftKey) }
        if flags.contains(.command) { result |= UInt32(cmdKey) }
        return result
    }
}
