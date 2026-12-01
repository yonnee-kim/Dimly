import CoreGraphics

protocol GammaApplying {
    /// 지정 디스플레이에 감마 기반 소프트웨어 디밍을 적용한다.
    /// - Parameter level: 0.0(암전)~1.0(원본). 클램프는 호출자 책임이다.
    func apply(level: Double, to displayID: CGDirectDisplayID)

    /// 모든 디스플레이의 감마를 ColorSync 기본값으로 되돌린다.
    func restoreAll()
}

protocol DisplayProviding {
    var displays: [Display] { get }
    func displayUnderCursor() -> Display?
}

protocol SettingsProviding {
    var includesBuiltin: Bool { get }
    var stepSize: Double { get }
    /// 맥북 밝기가 이 값 이상이면 외장 디스플레이를 최대로 둔다.
    var syncFullAt: Double { get }
}
