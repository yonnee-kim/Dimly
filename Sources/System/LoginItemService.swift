import ServiceManagement
import os

/// 로그인 시 자동 실행 등록. macOS 13+ SMAppService 사용.
final class LoginItemService {
    private let logger = Logger(subsystem: "dev.yonnee.Dimly", category: "loginItem")

    var isEnabled: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                logger.error("로그인 항목 변경 실패: \(error.localizedDescription)")
            }
        }
    }
}
