import CoreGraphics
import os

/// CGSetDisplayTransferByFormula 기반 소프트웨어 디밍.
///
/// 중요: 이 API로 설정한 감마는 **설정한 프로세스가 종료되면 OS가 자동 원복**한다.
/// 따라서 앱이 상주하는 동안에만 유효하다. 이는 안전장치이기도 하다 —
/// 화면이 과도하게 어두워져도 앱을 강제 종료하면 즉시 복구된다.
final class GammaController: GammaApplying {
    private let logger = Logger(subsystem: "dev.yonnee.Dimly", category: "gamma")

    func apply(level: Double, to displayID: CGDirectDisplayID) {
        let value = CGGammaValue(level)
        let error = CGSetDisplayTransferByFormula(
            displayID,
            0, value, 1,
            0, value, 1,
            0, value, 1
        )
        if error != .success {
            logger.error("감마 적용 실패: display=\(displayID), level=\(level), error=\(error.rawValue)")
        }
    }

    func restoreAll() {
        CGDisplayRestoreColorSyncSettings()
    }
}
