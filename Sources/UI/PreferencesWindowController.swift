import AppKit

@MainActor
final class PreferencesWindowController: NSWindowController {
    private let settings: Settings
    private let loginItem: LoginItemService

    /// 단축키 등록을 시도하고 성공 여부를 돌려준다.
    /// false면 다른 앱이 그 조합을 선점한 것이다.
    private let onShortcutChange: (Shortcut, ShortcutKind) -> Bool

    private let brightenRecorder = ShortcutRecorderView(
        frame: NSRect(x: 0, y: 0, width: 160, height: 26)
    )
    private let dimRecorder = ShortcutRecorderView(
        frame: NSRect(x: 0, y: 0, width: 160, height: 26)
    )
    private static let stepPercentRange = 1...25
    private let stepField = NSTextField()
    private let stepStepper = NSStepper()
    private let brightnessKeysToggle = NSSwitch()
    private let builtinToggle = NSSwitch()
    private let loginItemToggle = NSSwitch()
    var onBrightnessKeysToggled: ((Bool) -> Void)?

    init(
        settings: Settings,
        loginItem: LoginItemService,
        onShortcutChange: @escaping (Shortcut, ShortcutKind) -> Bool
    ) {
        self.settings = settings
        self.loginItem = loginItem
        self.onShortcutChange = onShortcutChange

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 260),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Dimly 설정"
        window.isReleasedWhenClosed = false
        super.init(window: window)

        let container = makeContentView()
        window.contentView = container
        window.setContentSize(container.fittingSize)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func showWindow(_ sender: Any?) {
        brightenRecorder.shortcut = settings.brighten
        dimRecorder.shortcut = settings.dim
        showStepPercent(storedStepPercent)
        builtinToggle.state = settings.includesBuiltin ? .on : .off
        loginItemToggle.state = loginItem.isEnabled ? .on : .off
        brightnessKeysToggle.state = settings.usesBrightnessKeys ? .on : .off
        NSApp.activate(ignoringOtherApps: true)
        window?.center()
        super.showWindow(sender)
    }

    private func makeContentView() -> NSView {
        brightenRecorder.onChange = { [weak self] shortcut in
            guard let self else { return }
            if !self.onShortcutChange(shortcut, .brighten) {
                self.brightenRecorder.showConflict()
            }
        }
        dimRecorder.onChange = { [weak self] shortcut in
            guard let self else { return }
            if !self.onShortcutChange(shortcut, .dim) {
                self.dimRecorder.showConflict()
            }
        }

        let stack = NSStackView(views: [
            labeledRow(title: "밝게", control: brightenRecorder),
            labeledRow(title: "어둡게", control: dimRecorder),
            NSBox.horizontalSeparator(),
            stepSizeRow(),
            builtinToggleRow(),
            brightnessKeysRow(),
            loginItemRow(),
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let container = NSView()
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        return container
    }

    private func labeledRow(title: String, control: NSView) -> NSView {
        let label = NSTextField(labelWithString: title)
        label.font = NSFont.preferredFont(forTextStyle: .body)
        let row = NSStackView(views: [label, control])
        row.orientation = .horizontal
        row.spacing = 12
        label.widthAnchor.constraint(equalToConstant: 80).isActive = true
        return row
    }

    private func stepSizeRow() -> NSView {
        stepStepper.minValue = Double(Self.stepPercentRange.lowerBound)
        stepStepper.maxValue = Double(Self.stepPercentRange.upperBound)
        stepStepper.increment = 1
        stepStepper.target = self
        stepStepper.action = #selector(stepStepperChanged(_:))

        stepField.alignment = .right
        stepField.cell?.sendsActionOnEndEditing = true
        stepField.target = self
        stepField.action = #selector(stepFieldChanged(_:))
        stepField.widthAnchor.constraint(equalToConstant: 52).isActive = true

        let control = NSStackView(views: [stepField, stepStepper])
        control.orientation = .horizontal
        control.spacing = 4
        return labeledRow(title: "조절 단위", control: control)
    }

    private var storedStepPercent: Int {
        Int((settings.stepSize * 100).rounded())
    }

    private func showStepPercent(_ percent: Int) {
        stepStepper.integerValue = percent
        stepField.stringValue = "\(percent)%"
    }

    private func saveStepPercent(_ percent: Int) {
        let range = Self.stepPercentRange
        let clamped = min(max(percent, range.lowerBound), range.upperBound)
        settings.stepSize = Double(clamped) / 100
        showStepPercent(clamped)
    }

    private func builtinToggleRow() -> NSView {
        builtinToggle.target = self
        builtinToggle.action = #selector(builtinToggled(_:))
        return labeledRow(title: "내장 화면 포함", control: builtinToggle)
    }

    private func loginItemRow() -> NSView {
        loginItemToggle.target = self
        loginItemToggle.action = #selector(loginItemToggled(_:))
        return labeledRow(title: "로그인 시 실행", control: loginItemToggle)
    }

    private func brightnessKeysRow() -> NSView {
        brightnessKeysToggle.target = self
        brightnessKeysToggle.action = #selector(brightnessKeysToggled(_:))
        return labeledRow(title: "밝기 키 사용", control: brightnessKeysToggle)
    }

    @objc private func stepStepperChanged(_ sender: NSStepper) {
        saveStepPercent(sender.integerValue)
    }

    @objc private func stepFieldChanged(_ sender: NSTextField) {
        let text = sender.stringValue
            .replacingOccurrences(of: "%", with: "")
            .trimmingCharacters(in: .whitespaces)
        // 숫자가 아니면 저장된 값으로 되돌린다.
        saveStepPercent(Int(text) ?? storedStepPercent)
    }

    @objc private func builtinToggled(_ sender: NSSwitch) {
        settings.includesBuiltin = sender.state == .on
    }

    @objc private func loginItemToggled(_ sender: NSSwitch) {
        loginItem.isEnabled = sender.state == .on
    }

    @objc private func brightnessKeysToggled(_ sender: NSSwitch) {
        onBrightnessKeysToggled?(sender.state == .on)
    }

    /// 권한 거부 등으로 활성화에 실패했을 때 토글을 되돌린다.
    func revertBrightnessKeysToggle() {
        brightnessKeysToggle.state = .off
    }
}

private extension NSBox {
    static func horizontalSeparator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        return box
    }
}
