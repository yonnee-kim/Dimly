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
    private let stepControl = PercentStepper(range: 1...25)
    private let brightnessKeysToggle = NSSwitch()
    private let builtinToggle = NSSwitch()
    private let syncToggle = NSSwitch()
    private let syncFullAtControl = PercentStepper(range: 30...100)
    private let loginItemToggle = NSSwitch()
    var onBrightnessKeysToggled: ((Bool) -> Void)?
    var onBuiltinSyncToggled: ((Bool) -> Void)?
    var onSyncFullAtChanged: (() -> Void)?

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
        stepControl.value = Self.percent(settings.stepSize)
        builtinToggle.state = settings.includesBuiltin ? .on : .off
        syncToggle.state = settings.syncsWithBuiltin ? .on : .off
        syncFullAtControl.value = Self.percent(settings.syncFullAt)
        syncFullAtControl.isEnabled = settings.syncsWithBuiltin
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
            NSBox.horizontalSeparator(),
            syncToggleRow(),
            syncFullAtRow(),
            NSBox.horizontalSeparator(),
            loginItemRow(),
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false

        // 여백을 stack.edgeInsets로 주면 leading 정렬에서 오른쪽 여백이 fittingSize에
        // 빠져 가장 넓은 줄이 창 오른쪽 끝에 붙는다. 바깥 제약으로 준다.
        let margin: CGFloat = 20
        let container = NSView()
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: margin),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -margin),
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: margin),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -margin),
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

    private static func percent(_ fraction: Double) -> Int {
        Int((fraction * 100).rounded())
    }

    private func stepSizeRow() -> NSView {
        stepControl.onChange = { [weak self] percent in
            self?.settings.stepSize = Double(percent) / 100
        }
        return labeledRow(title: "조절 단위", control: stepControl)
    }

    private func syncToggleRow() -> NSView {
        syncToggle.target = self
        syncToggle.action = #selector(syncToggled(_:))
        return labeledRow(title: "맥북 밝기 연동", control: syncToggle)
    }

    private func syncFullAtRow() -> NSView {
        syncFullAtControl.onChange = { [weak self] percent in
            guard let self else { return }
            self.settings.syncFullAt = Double(percent) / 100
            self.onSyncFullAtChanged?()
        }
        let hint = NSTextField(labelWithString: "이상이면 외장 모니터 100%")
        hint.font = NSFont.preferredFont(forTextStyle: .body)
        hint.textColor = .secondaryLabelColor
        let control = NSStackView(views: [syncFullAtControl, hint])
        control.orientation = .horizontal
        control.spacing = 8
        return labeledRow(title: "연동 기준", control: control)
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

    @objc private func syncToggled(_ sender: NSSwitch) {
        let isOn = sender.state == .on
        syncFullAtControl.isEnabled = isOn
        onBuiltinSyncToggled?(isOn)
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

    /// 맥북 밝기를 읽을 수 없어 연동을 켜지 못했을 때 토글을 되돌린다.
    func revertBuiltinSyncToggle() {
        syncToggle.state = .off
        syncFullAtControl.isEnabled = false
    }
}

private extension NSBox {
    static func horizontalSeparator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        return box
    }
}

/// 정수 %를 입력 필드와 스테퍼로 고르는 컨트롤. 범위 밖 값은 경계로 맞춘다.
@MainActor
private final class PercentStepper: NSStackView {
    var onChange: ((Int) -> Void)?

    var value = 0 {
        didSet {
            stepper.integerValue = value
            field.stringValue = "\(value)%"
        }
    }

    var isEnabled = true {
        didSet {
            field.isEnabled = isEnabled
            stepper.isEnabled = isEnabled
        }
    }

    private let range: ClosedRange<Int>
    private let field = NSTextField()
    private let stepper = NSStepper()

    init(range: ClosedRange<Int>) {
        self.range = range
        super.init(frame: .zero)

        stepper.minValue = Double(range.lowerBound)
        stepper.maxValue = Double(range.upperBound)
        stepper.increment = 1
        stepper.target = self
        stepper.action = #selector(stepperChanged(_:))

        field.alignment = .right
        field.cell?.sendsActionOnEndEditing = true
        field.target = self
        field.action = #selector(fieldChanged(_:))
        field.widthAnchor.constraint(equalToConstant: 52).isActive = true

        orientation = .horizontal
        spacing = 4
        addArrangedSubview(field)
        addArrangedSubview(stepper)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func stepperChanged(_ sender: NSStepper) {
        commit(sender.integerValue)
    }

    @objc private func fieldChanged(_ sender: NSTextField) {
        let text = sender.stringValue
            .replacingOccurrences(of: "%", with: "")
            .trimmingCharacters(in: .whitespaces)
        // 숫자가 아니면 직전 값으로 되돌린다.
        commit(Int(text) ?? value)
    }

    private func commit(_ newValue: Int) {
        value = min(max(newValue, range.lowerBound), range.upperBound)
        onChange?(value)
    }
}
