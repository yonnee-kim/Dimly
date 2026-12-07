import XCTest
@testable import Dimly

private final class MockGamma: GammaApplying {
    private(set) var applied: [(id: CGDirectDisplayID, level: Double)] = []
    private(set) var restoreCount = 0

    func apply(level: Double, to displayID: CGDirectDisplayID) {
        applied.append((displayID, level))
    }

    func restoreAll() {
        restoreCount += 1
    }
}

private final class MockDisplays: DisplayProviding {
    var displays: [Display]
    var cursorDisplay: Display?

    init(displays: [Display], cursorDisplay: Display?) {
        self.displays = displays
        self.cursorDisplay = cursorDisplay
    }

    func displayUnderCursor() -> Display? { cursorDisplay }
}

private final class MockSettings: SettingsProviding {
    var includesBuiltin: Bool
    var stepSize: Double
    var syncFullAt: Double

    init(includesBuiltin: Bool = false, stepSize: Double = 0.1, syncFullAt: Double = 0.8) {
        self.includesBuiltin = includesBuiltin
        self.stepSize = stepSize
        self.syncFullAt = syncFullAt
    }
}

private final class MockStore: BrightnessPersisting {
    private var levels: [DisplayKey: Double] = [:]

    func level(for key: DisplayKey) -> Double? { levels[key] }
    func setLevel(_ level: Double, for key: DisplayKey) { levels[key] = level }
    func allLevels() -> [DisplayKey: Double] { levels }
}

private func makeDisplay(
    id: CGDirectDisplayID,
    serial: UInt32,
    isBuiltin: Bool
) -> Display {
    Display(
        id: id,
        key: DisplayKey(vendor: 1, model: 1, serial: serial),
        name: "Test \(id)",
        isBuiltin: isBuiltin,
        frame: CGRect(x: 0, y: 0, width: 100, height: 100)
    )
}

final class BrightnessCoordinatorTests: XCTestCase {
    private let external = makeDisplay(id: 1, serial: 10, isBuiltin: false)
    private let builtin = makeDisplay(id: 2, serial: 20, isBuiltin: true)

    private func makeCoordinator(
        cursorOn cursor: Display?,
        settings: MockSettings = MockSettings(),
        gamma: MockGamma = MockGamma(),
        store: MockStore = MockStore()
    ) -> (BrightnessCoordinator, MockGamma, MockStore) {
        let displays = MockDisplays(
            displays: [external, builtin],
            cursorDisplay: cursor
        )
        let coordinator = BrightnessCoordinator(
            gamma: gamma,
            displays: displays,
            store: store,
            settings: settings
        )
        return (coordinator, gamma, store)
    }

    func testAdjustsDisplayUnderCursor() {
        let (coordinator, gamma, _) = makeCoordinator(cursorOn: external)

        let result = coordinator.adjust(by: -0.1)

        XCTAssertEqual(result?.display, external)
        XCTAssertEqual(result?.level ?? 0, 0.9, accuracy: 0.0001)
        XCTAssertEqual(gamma.applied.count, 1)
        XCTAssertEqual(gamma.applied.first?.id, external.id)
    }

    func testIgnoresBuiltinWhenExcluded() {
        let (coordinator, gamma, _) = makeCoordinator(
            cursorOn: builtin,
            settings: MockSettings(includesBuiltin: false)
        )

        XCTAssertNil(coordinator.adjust(by: -0.1))
        XCTAssertTrue(gamma.applied.isEmpty)
    }

    func testAdjustsBuiltinWhenIncluded() {
        let (coordinator, gamma, _) = makeCoordinator(
            cursorOn: builtin,
            settings: MockSettings(includesBuiltin: true)
        )

        XCTAssertNotNil(coordinator.adjust(by: -0.1))
        XCTAssertEqual(gamma.applied.first?.id, builtin.id)
    }

    func testClampsToMinimum() {
        let (coordinator, _, _) = makeCoordinator(cursorOn: external)

        for _ in 0..<20 { coordinator.adjust(by: -0.1) }

        XCTAssertEqual(
            coordinator.level(for: external),
            BrightnessCoordinator.minLevel,
            accuracy: 0.0001
        )
    }

    func testClampsToMaximum() {
        let (coordinator, _, _) = makeCoordinator(cursorOn: external)

        for _ in 0..<20 { coordinator.adjust(by: 0.1) }

        XCTAssertEqual(
            coordinator.level(for: external),
            BrightnessCoordinator.maxLevel,
            accuracy: 0.0001
        )
    }

    func testPersistsAdjustedLevel() {
        let (coordinator, _, store) = makeCoordinator(cursorOn: external)

        coordinator.adjust(by: -0.3)

        XCTAssertEqual(store.level(for: external.key) ?? 0, 0.7, accuracy: 0.0001)
    }

    func testStartsFromStoredLevel() {
        let store = MockStore()
        store.setLevel(0.5, for: external.key)
        let (coordinator, _, _) = makeCoordinator(cursorOn: external, store: store)

        let result = coordinator.adjust(by: -0.1)

        XCTAssertEqual(result?.level ?? 0, 0.4, accuracy: 0.0001)
    }

    func testDefaultsToFullBrightnessWhenUnstored() {
        let (coordinator, _, _) = makeCoordinator(cursorOn: external)
        XCTAssertEqual(coordinator.level(for: external), 1.0, accuracy: 0.0001)
    }

    func testReturnsNilWhenNoCursorDisplay() {
        let (coordinator, gamma, _) = makeCoordinator(cursorOn: nil)

        XCTAssertNil(coordinator.adjust(by: -0.1))
        XCTAssertTrue(gamma.applied.isEmpty)
    }

    func testReapplyAllSkipsBuiltinWhenExcluded() {
        let store = MockStore()
        store.setLevel(0.6, for: external.key)
        store.setLevel(0.3, for: builtin.key)
        let (coordinator, gamma, _) = makeCoordinator(cursorOn: nil, store: store)

        coordinator.reapplyAll()

        XCTAssertEqual(gamma.applied.count, 1)
        XCTAssertEqual(gamma.applied.first?.id, external.id)
        XCTAssertEqual(gamma.applied.first?.level ?? 0, 0.6, accuracy: 0.0001)
    }

    /// reapplyAll의 스킵 이유는 둘이다. 부적격 디스플레이와, 저장값 없는
    /// 디스플레이. 위 테스트는 전자만 덮으므로 후자를 따로 검증한다.
    /// includesBuiltin을 켜서 적격성 변수를 제거하고 저장 유무만 남긴다.
    func testReapplyAllSkipsDisplaysWithoutStoredLevel() {
        let store = MockStore()
        store.setLevel(0.6, for: external.key)
        let (coordinator, gamma, _) = makeCoordinator(
            cursorOn: nil,
            settings: MockSettings(includesBuiltin: true),
            store: store
        )

        coordinator.reapplyAll()

        XCTAssertEqual(gamma.applied.count, 1)
        XCTAssertEqual(gamma.applied.first?.id, external.id)
        XCTAssertEqual(gamma.applied.first?.level ?? 0, 0.6, accuracy: 0.0001)
    }

    func testSetLevelClampsAndPersists() {
        let (coordinator, gamma, store) = makeCoordinator(cursorOn: external)

        let result = coordinator.setLevel(0.02, for: external)

        XCTAssertEqual(result.level, BrightnessCoordinator.minLevel, accuracy: 0.0001)
        XCTAssertEqual(
            store.level(for: external.key) ?? 0,
            BrightnessCoordinator.minLevel,
            accuracy: 0.0001
        )
        XCTAssertEqual(gamma.applied.count, 1)
    }

    /// 손으로 고친 plist나 구버전 포맷 등, 저장값이 범위 밖일 수 있다.
    /// 15% 하한이 검은 화면을 막는 유일한 안전장치이므로 여기서 지켜야 한다.
    func testReapplyAllClampsStoredValueBelowMinimum() {
        let store = MockStore()
        store.setLevel(0.0, for: external.key)
        let (coordinator, gamma, _) = makeCoordinator(cursorOn: nil, store: store)

        coordinator.reapplyAll()

        XCTAssertEqual(gamma.applied.first?.level ?? -1, BrightnessCoordinator.minLevel, accuracy: 0.0001)
    }

    func testReapplyAllClampsStoredValueAboveMaximum() {
        let store = MockStore()
        store.setLevel(1.5, for: external.key)
        let (coordinator, gamma, _) = makeCoordinator(cursorOn: nil, store: store)

        coordinator.reapplyAll()

        XCTAssertEqual(gamma.applied.first?.level ?? -1, BrightnessCoordinator.maxLevel, accuracy: 0.0001)
    }

    func testNormalizedPositionAtMinimumIsZero() {
        XCTAssertEqual(
            BrightnessCoordinator.normalizedPosition(for: BrightnessCoordinator.minLevel),
            0,
            accuracy: 0.0001
        )
    }

    func testNormalizedPositionAtMaximumIsOne() {
        XCTAssertEqual(
            BrightnessCoordinator.normalizedPosition(for: BrightnessCoordinator.maxLevel),
            1,
            accuracy: 0.0001
        )
    }

    func testNormalizedPositionAtMidpoint() {
        XCTAssertEqual(BrightnessCoordinator.normalizedPosition(for: 0.575), 0.5, accuracy: 0.0001)
    }

    func testNormalizedPositionClampsBelowMinimum() {
        XCTAssertEqual(BrightnessCoordinator.normalizedPosition(for: 0), 0, accuracy: 0.0001)
    }

    func testNormalizedPositionClampsAboveMaximum() {
        XCTAssertEqual(BrightnessCoordinator.normalizedPosition(for: 1.5), 1, accuracy: 0.0001)
    }

    // MARK: - 맥북 밝기 연동

    func testSyncScalesExternalUpToFullPoint() {
        let (coordinator, gamma, store) = makeCoordinator(
            cursorOn: nil,
            settings: MockSettings(syncFullAt: 0.8)
        )

        coordinator.syncExternals(toBuiltin: 0.4)

        XCTAssertEqual(store.level(for: external.key) ?? 0, 0.5, accuracy: 0.0001)
        XCTAssertEqual(gamma.applied.first?.id, external.id)
    }

    func testSyncCapsExternalAtMaximumAboveFullPoint() {
        let (coordinator, _, store) = makeCoordinator(
            cursorOn: nil,
            settings: MockSettings(syncFullAt: 0.8)
        )

        coordinator.syncExternals(toBuiltin: 0.9)

        XCTAssertEqual(store.level(for: external.key) ?? 0, 1.0, accuracy: 0.0001)
    }

    func testSyncKeepsExternalAboveFloor() {
        let (coordinator, _, store) = makeCoordinator(
            cursorOn: nil,
            settings: MockSettings(syncFullAt: 0.8)
        )

        coordinator.syncExternals(toBuiltin: 0.05)

        XCTAssertEqual(
            store.level(for: external.key) ?? 0,
            BrightnessCoordinator.minLevel,
            accuracy: 0.0001
        )
    }

    /// 내장 화면은 연동의 기준이므로 내장 포함 설정과 무관하게 건드리지 않는다.
    /// 감마까지 낮추면 맥북 밝기를 올려도 화면이 따라 밝아지지 않는다.
    func testSyncNeverDimsBuiltinEvenWhenIncluded() {
        let (coordinator, gamma, store) = makeCoordinator(
            cursorOn: nil,
            settings: MockSettings(includesBuiltin: true, syncFullAt: 0.8)
        )

        coordinator.syncExternals(toBuiltin: 0.4)

        XCTAssertEqual(gamma.applied.map(\.id), [external.id])
        XCTAssertNil(store.level(for: builtin.key))
    }
}
