import Carbon.HIToolbox
import XCTest
@testable import Dimly

final class SettingsTests: XCTestCase {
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

    /// registerDefaults()가 깨지면 stepSize가 0.0으로 읽혀 모든 조절이 무동작이
    /// 되지만 아무 것도 로그를 남기지 않는다. 이 회귀를 여기서 막는다.
    func testDefaultsAreRegistered() {
        let settings = Settings(defaults: defaults)

        XCTAssertEqual(settings.stepSize, 0.1)
        XCTAssertFalse(settings.includesBuiltin)
        XCTAssertFalse(settings.usesBrightnessKeys)
        XCTAssertFalse(settings.syncsWithBuiltin)
        XCTAssertEqual(settings.syncFullAt, 0.8)
    }

    func testDefaultShortcutsWhenNothingStored() {
        let settings = Settings(defaults: defaults)

        XCTAssertEqual(settings.brighten, .defaultBrighten)
        XCTAssertEqual(settings.dim, .defaultDim)
    }

    func testShortcutRoundTripsAcrossInstances() {
        let custom = Shortcut(
            keyCode: UInt32(kVK_ANSI_B),
            modifiers: UInt32(controlKey),
            character: "B"
        )
        Settings(defaults: defaults).brighten = custom

        let reloaded = Settings(defaults: defaults)
        XCTAssertEqual(reloaded.brighten, custom)
    }

    func testScalarSettingsRoundTripAcrossInstances() {
        let settings = Settings(defaults: defaults)
        settings.stepSize = 0.25
        settings.includesBuiltin = true
        settings.syncsWithBuiltin = true
        settings.syncFullAt = 0.6

        let reloaded = Settings(defaults: defaults)
        XCTAssertEqual(reloaded.stepSize, 0.25)
        XCTAssertTrue(reloaded.includesBuiltin)
        XCTAssertTrue(reloaded.syncsWithBuiltin)
        XCTAssertEqual(reloaded.syncFullAt, 0.6)
    }
}
