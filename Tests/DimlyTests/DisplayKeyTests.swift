import XCTest
@testable import Dimly

final class DisplayKeyTests: XCTestCase {
    func testSameHardwareProducesSameKey() {
        let a = DisplayKey(vendor: 4268, model: 16843, serial: 16843009)
        let b = DisplayKey(vendor: 4268, model: 16843, serial: 16843009)
        XCTAssertEqual(a, b)
    }

    func testDifferentHardwareProducesDifferentKey() {
        let a = DisplayKey(vendor: 4268, model: 16843, serial: 16843009)
        let b = DisplayKey(vendor: 4268, model: 16843, serial: 99999999)
        XCTAssertNotEqual(a, b)
    }

    /// rawValue는 UserDefaults에 저장되는 키다. 포맷이 바뀌면 사용자가
    /// 저장해 둔 밝기를 전부 잃으므로 직렬화 형식 자체를 고정한다.
    /// 이 단언이 없으면 왕복 검사는 정의상 참이라 아무것도 보장하지 못한다.
    func testRawValueFormatIsStable() {
        let key = DisplayKey(vendor: 4268, model: 16843, serial: 16843009)
        XCTAssertEqual(key.rawValue, "4268-16843-16843009")
    }

    func testRawValueRoundTrip() {
        let original = DisplayKey(vendor: 4268, model: 16843, serial: 16843009)
        let restored = DisplayKey(rawValue: original.rawValue)
        XCTAssertEqual(original, restored)
    }

    func testCodableRoundTrip() throws {
        let original = DisplayKey(vendor: 1, model: 2, serial: 3)
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(DisplayKey.self, from: data)
        XCTAssertEqual(original, decoded)
    }
}
