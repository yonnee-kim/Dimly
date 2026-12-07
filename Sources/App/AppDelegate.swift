import AppKit
import os

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBar: MenuBarController!
    private var coordinator: BrightnessCoordinator!
    private var registry: DisplayRegistry!
    private var hotkeys: HotkeyBackend!
    private var eventTap: EventTapHotkeyBackend?
    private var builtinMonitor: BuiltinBrightnessMonitor!
    private let settings = Settings()
    private let hud = HUDController()
    private let loginItem = LoginItemService()
    private var preferences: PreferencesWindowController?
    private let logger = Logger(subsystem: "dev.yonnee.Dimly", category: "hotkey")

    private enum HotkeyID {
        static let brighten: UInt32 = 1
        static let dim: UInt32 = 2
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !isAlreadyRunning() else {
            NSApp.terminate(nil)
            return
        }

        registry = DisplayRegistry()
        coordinator = BrightnessCoordinator(
            gamma: GammaController(),
            displays: registry,
            store: BrightnessStore(),
            settings: settings
        )

        builtinMonitor = BuiltinBrightnessMonitor(displays: registry)
        builtinMonitor.onChange = { [weak self] brightness in
            self?.coordinator.syncExternals(toBuiltin: brightness)
        }

        registry.onReconfigure = { [weak self] in
            guard let self else { return }
            self.coordinator.reapplyAll()
            // 새로 연결된 외장 모니터는 저장값이 낡았을 수 있으니 맥북 밝기에 다시 맞춘다.
            if self.settings.syncsWithBuiltin {
                self.builtinMonitor.resync()
            }
        }

        menuBar = MenuBarController(coordinator: coordinator)
        menuBar.onOpenPreferences = { [weak self] in
            self?.showPreferences()
        }
        registerHotkeys()
        // 권한이 나중에 취소됐다면 활성화가 실패한다. 설정을 true로 두면
        // 설정 창이 "켜짐"으로 표시하면서 실제로는 아무것도 동작하지 않는다.
        if settings.usesBrightnessKeys && !enableBrightnessKeys() {
            settings.usesBrightnessKeys = false
        }
        coordinator.reapplyAll()
        // 저장된 레벨 위에 연동 값을 덮어써야 하므로 reapplyAll 뒤에 시작한다.
        if settings.syncsWithBuiltin && !builtinMonitor.start() {
            settings.syncsWithBuiltin = false
        }
    }

    private func isAlreadyRunning() -> Bool {
        let bundleID = Bundle.main.bundleIdentifier ?? "dev.yonnee.Dimly"
        return NSRunningApplication
            .runningApplications(withBundleIdentifier: bundleID)
            .count > 1
    }

    private func registerHotkeys() {
        hotkeys = CarbonHotkeyBackend()
        for (shortcut, kind) in [(settings.brighten, ShortcutKind.brighten),
                                 (settings.dim, ShortcutKind.dim)] {
            if !registerHotkey(shortcut, kind: kind) {
                logger.error("단축키 등록 실패: \(shortcut.displayString, privacy: .public) — 다른 앱이 사용 중일 수 있다")
            }
        }
    }

    /// - Returns: 등록 성공 여부. 다른 앱이 같은 조합을 선점했으면 false.
    @discardableResult
    private func registerHotkey(_ shortcut: Shortcut, kind: ShortcutKind) -> Bool {
        let id = kind == .brighten ? HotkeyID.brighten : HotkeyID.dim
        let sign: Double = kind == .brighten ? 1 : -1
        return hotkeys.register(shortcut, id: id) { [weak self] in
            guard let self else { return }
            self.adjust(by: sign * self.settings.stepSize)
        }
    }

    private func adjust(by delta: Double) {
        guard let result = coordinator.adjust(by: delta) else { return }
        hud.show(level: result.level, on: result.display.frame)
    }

    private func showPreferences() {
        if preferences == nil {
            preferences = PreferencesWindowController(
                settings: settings,
                loginItem: loginItem
            ) { [weak self] shortcut, kind in
                guard let self else { return false }
                // 등록에 성공한 경우에만 저장한다.
                // 실패한 조합을 저장하면 다음 실행 때 단축키가 죽는다.
                guard self.registerHotkey(shortcut, kind: kind) else { return false }
                switch kind {
                case .brighten: self.settings.brighten = shortcut
                case .dim: self.settings.dim = shortcut
                }
                return true
            }
            preferences?.onBrightnessKeysToggled = { [weak self] isOn in
                guard let self else { return }
                if isOn {
                    if self.enableBrightnessKeys() {
                        self.settings.usesBrightnessKeys = true
                    } else {
                        self.preferences?.revertBrightnessKeysToggle()
                        EventTapHotkeyBackend.requestAccessibilityPermission()
                    }
                } else {
                    self.eventTap?.stop()
                    self.eventTap = nil
                    self.settings.usesBrightnessKeys = false
                }
            }
            preferences?.onBuiltinSyncToggled = { [weak self] isOn in
                guard let self else { return }
                if isOn {
                    if self.builtinMonitor.start() {
                        self.settings.syncsWithBuiltin = true
                    } else {
                        self.preferences?.revertBuiltinSyncToggle()
                    }
                } else {
                    self.builtinMonitor.stop()
                    self.settings.syncsWithBuiltin = false
                }
            }
            preferences?.onSyncFullAtChanged = { [weak self] in
                guard let self, self.settings.syncsWithBuiltin else { return }
                self.builtinMonitor.resync()
            }
        }
        preferences?.showWindow(nil)
    }

    @discardableResult
    private func enableBrightnessKeys() -> Bool {
        guard EventTapHotkeyBackend.hasAccessibilityPermission() else { return false }

        let backend = EventTapHotkeyBackend(displays: registry)
        backend.onBrightnessKey = { [weak self] direction in
            guard let self else { return }
            self.adjust(by: direction * self.settings.stepSize)
        }
        guard backend.start() else { return false }

        eventTap = backend
        return true
    }
}
