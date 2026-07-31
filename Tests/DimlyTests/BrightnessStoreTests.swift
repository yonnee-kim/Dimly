import XCTest
@testable import Dimly

final class BrightnessStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "dev.yonnee.Dimly.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testReturnsNilForUnknownKey() {
        let store = BrightnessStore(defaults: defaults)
        XCTAssertNil(store.level(for: DisplayKey(vendor: 1, model: 2, serial: 3)))
    }

    func testStoresAndRetrievesLevel() {
        let store = BrightnessStore(defaults: defaults)
        let key = DisplayKey(vendor: 1, model: 2, serial: 3)
        store.setLevel(0.7, for: key)
        XCTAssertEqual(store.level(for: key), 0.7)
    }

    func testPersistsAcrossInstances() {
        let key = DisplayKey(vendor: 1, model: 2, serial: 3)
        BrightnessStore(defaults: defaults).setLevel(0.4, for: key)

        let reloaded = BrightnessStore(defaults: defaults)
        XCTAssertEqual(reloaded.level(for: key), 0.4)
    }

    /// 손상된 항목 하나가 나머지를 전부 날려버리면 안 된다.
    func testIgnoresOnlyCorruptedEntries() {
        let store = BrightnessStore(defaults: defaults)
        let good = DisplayKey(vendor: 1, model: 2, serial: 3)
        store.setLevel(0.6, for: good)

        var raw = defaults.dictionary(forKey: "displayBrightnessLevels") ?? [:]
        raw["corrupted-entry"] = "not a number"
        defaults.set(raw, forKey: "displayBrightnessLevels")

        XCTAssertEqual(store.level(for: good), 0.6)
        XCTAssertEqual(store.allLevels().count, 1)
    }

    func testKeepsLevelsForMultipleDisplays() {
        let store = BrightnessStore(defaults: defaults)
        let a = DisplayKey(vendor: 1, model: 1, serial: 1)
        let b = DisplayKey(vendor: 2, model: 2, serial: 2)
        store.setLevel(0.3, for: a)
        store.setLevel(0.9, for: b)

        XCTAssertEqual(store.level(for: a), 0.3)
        XCTAssertEqual(store.level(for: b), 0.9)
        XCTAssertEqual(store.allLevels().count, 2)
    }
}
