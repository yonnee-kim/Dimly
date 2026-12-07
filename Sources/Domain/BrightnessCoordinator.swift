import CoreGraphics

struct AdjustResult: Equatable {
    let display: Display
    let level: Double
}

/// 앱의 두뇌. 어떤 화면을 얼마나 조절할지 결정하고 적용·저장을 조율한다.
///
/// 시스템 계층을 프로토콜로만 참조하므로 실제 디스플레이 없이 테스트할 수 있다.
final class BrightnessCoordinator {
    static let minLevel = 0.15
    static let maxLevel = 1.0

    private let gamma: GammaApplying
    private let displays: DisplayProviding
    private let store: BrightnessPersisting
    private let settings: SettingsProviding

    init(
        gamma: GammaApplying,
        displays: DisplayProviding,
        store: BrightnessPersisting,
        settings: SettingsProviding
    ) {
        self.gamma = gamma
        self.displays = displays
        self.store = store
        self.settings = settings
    }

    /// 커서가 있는 화면의 밝기를 delta만큼 조절한다.
    /// - Returns: 조절된 결과. 대상 화면이 없거나 제외 대상이면 nil.
    @discardableResult
    func adjust(by delta: Double) -> AdjustResult? {
        guard let display = targetDisplay() else { return nil }
        return setLevel(level(for: display) + delta, for: display)
    }

    @discardableResult
    func setLevel(_ level: Double, for display: Display) -> AdjustResult {
        let clamped = clamp(level)
        gamma.apply(level: clamped, to: display.id)
        store.setLevel(clamped, for: display.key)
        return AdjustResult(display: display, level: clamped)
    }

    func level(for display: Display) -> Double {
        store.level(for: display.key) ?? Self.maxLevel
    }

    /// 밝기 레벨을 0~1 위치로 편다. 하한이 0, 상한이 1이 되어
    /// UI가 "끝까지 줄였다"를 정확히 표현할 수 있다.
    static func normalizedPosition(for level: Double) -> Double {
        let range = maxLevel - minLevel
        guard range > 0 else { return 1 }
        return min(max((level - minLevel) / range, 0), 1)
    }

    /// 외장 디스플레이를 맥북 밝기에 맞춘다. 맥북이 syncFullAt 이상이면 최대,
    /// 그 아래는 비례해 줄인다. 내장 화면은 기준이라 내장 포함 설정과 무관하게 건드리지 않는다.
    func syncExternals(toBuiltin brightness: Double) {
        for display in displays.displays where !display.isBuiltin {
            setLevel(brightness / settings.syncFullAt, for: display)
        }
    }

    /// 조절 대상이 되는 디스플레이. 메뉴와 조절 로직이 같은 기준을 쓰도록
    /// 여기 한 곳에서만 판단한다.
    var eligibleDisplays: [Display] {
        displays.displays.filter(isEligible)
    }

    /// 저장된 레벨을 모든 대상 디스플레이에 다시 적용한다.
    /// 슬립 복귀·디스플레이 재연결 후 호출한다.
    func reapplyAll() {
        for display in displays.displays where isEligible(display) {
            guard let stored = store.level(for: display.key) else { continue }
            gamma.apply(level: clamp(stored), to: display.id)
        }
    }

    private func targetDisplay() -> Display? {
        guard let display = displays.displayUnderCursor(),
              isEligible(display)
        else { return nil }
        return display
    }

    private func isEligible(_ display: Display) -> Bool {
        settings.includesBuiltin || !display.isBuiltin
    }

    private func clamp(_ level: Double) -> Double {
        min(Self.maxLevel, max(Self.minLevel, level))
    }
}
