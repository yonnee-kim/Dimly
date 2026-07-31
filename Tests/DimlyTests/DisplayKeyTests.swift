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
