import AppKit

/// 메뉴바 아이콘과 드롭다운 메뉴를 관리한다.
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    var onOpenPreferences: (() -> Void)?

    private let statusItem: NSStatusItem
    private let coordinator: BrightnessCoordinator
    private let displays: DisplayProviding
    private var sliderDisplays: [Int: Display] = [:]

    init(coordinator: BrightnessCoordinator, displays: DisplayProviding) {
        self.coordinator = coordinator
        self.displays = displays
        statusItem = NSStatusBar.system.statusItem(
            withLength: NSStatusItem.variableLength
        )
        super.init()

        statusItem.button?.image = NSImage(
            systemSymbolName: "sun.max",
            accessibilityDescription: "Dimly"
        )
        statusItem.button?.image?.isTemplate = true

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        sliderDisplays.removeAll()

        let targets = displays.displays.filter { !$0.isBuiltin }
        if targets.isEmpty {
            let item = NSMenuItem(
                title: "연결된 외장 모니터 없음",
                action: nil,
                keyEquivalent: ""
            )
            item.isEnabled = false
            menu.addItem(item)
        } else {
            for (index, display) in targets.enumerated() {
                menu.addItem(headerItem(for: display))
                menu.addItem(sliderItem(for: display, tag: index))
                sliderDisplays[index] = display
            }
        }

        menu.addItem(.separator())

        let preferences = NSMenuItem(
            title: "설정…",
            action: #selector(openPreferences),
            keyEquivalent: ","
        )
        preferences.target = self
        menu.addItem(preferences)

        let quit = NSMenuItem(
            title: "Dimly 종료",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        menu.addItem(quit)
    }

    private func headerItem(for display: Display) -> NSMenuItem {
        let item = NSMenuItem(title: display.name, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func sliderItem(for display: Display, tag: Int) -> NSMenuItem {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 220, height: 28))

        let slider = NSSlider(
            value: coordinator.level(for: display),
            minValue: BrightnessCoordinator.minLevel,
            maxValue: BrightnessCoordinator.maxLevel,
            target: self,
            action: #selector(sliderChanged(_:))
        )
        slider.frame = NSRect(x: 20, y: 4, width: 180, height: 20)
        slider.tag = tag
        container.addSubview(slider)

        let item = NSMenuItem()
        item.view = container
        return item
    }

    @objc private func sliderChanged(_ sender: NSSlider) {
        guard let display = sliderDisplays[sender.tag] else { return }
        coordinator.setLevel(sender.doubleValue, for: display)
    }

    @objc private func openPreferences() {
        onOpenPreferences?()
    }
}
