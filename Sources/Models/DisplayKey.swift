import CoreGraphics

/// 재연결에도 변하지 않는 디스플레이 식별자.
///
/// `CGDirectDisplayID`는 재연결 시 값이 바뀌므로 영속 저장 키로 쓸 수 없다.
/// 대신 EDID에서 오는 벤더·모델·시리얼 번호를 조합한다.
struct DisplayKey: Hashable, Codable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    init(vendor: UInt32, model: UInt32, serial: UInt32) {
        rawValue = "\(vendor)-\(model)-\(serial)"
    }

    init(displayID: CGDirectDisplayID) {
        self.init(
            vendor: CGDisplayVendorNumber(displayID),
            model: CGDisplayModelNumber(displayID),
            serial: CGDisplaySerialNumber(displayID)
        )
    }
}
