import CoreGraphics
import Foundation
import os

/// 맥북 내장 화면의 밝기 슬라이더 값(0~1)을 지켜본다.
///
/// Apple Silicon에는 이 값을 주는 공개 API가 없어 비공개 DisplayServices를 쓴다.
/// IORegistry의 `IODisplayParameters.brightness`는 갱신되지 않는 값이라 쓸 수 없다.
/// 심볼을 dlsym으로 찾으므로 OS가 이를 바꾸면 연동 기능만 꺼지고 앱은 영향받지 않는다.
///
/// 변경 알림 함수(`DisplayServicesRegisterForBrightnessChangeNotifications`)는
/// 시그니처가 공개되지 않아 잘못 부르면 크래시하므로, 읽기 함수를 폴링한다.
@MainActor
final class BuiltinBrightnessMonitor {
    /// 밝기가 바뀌었을 때, 그리고 start()·resync() 직후 한 번 호출된다.
    var onChange: ((Double) -> Void)?

    private typealias GetBrightness = @convention(c) (
        CGDirectDisplayID, UnsafeMutablePointer<Float>
    ) -> Int32

    private static let getBrightness: GetBrightness? = {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        guard let handle = dlopen(path, RTLD_NOW),
              let symbol = dlsym(handle, "DisplayServicesGetBrightness")
        else { return nil }
        return unsafeBitCast(symbol, to: GetBrightness.self)
    }()

    private let displays: DisplayProviding
    private let logger = Logger(subsystem: "dev.yonnee.Dimly", category: "sync")
    private let pollInterval: TimeInterval = 0.3
    private var timer: Timer?
    private var lastValue: Double?

    init(displays: DisplayProviding) {
        self.displays = displays
    }

    /// - Returns: 읽기 함수를 찾지 못하면 false.
    @discardableResult
    func start() -> Bool {
        guard Self.getBrightness != nil else {
            logger.error("DisplayServicesGetBrightness를 찾지 못해 맥북 밝기 연동을 켤 수 없다")
            return false
        }
        stop()
        resync()

        let timer = Timer(timeInterval: pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.poll()
            }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        return true
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// 값이 그대로여도 현재 값으로 onChange를 부른다. 기준값 변경·디스플레이 재연결 때 쓴다.
    func resync() {
        lastValue = nil
        poll()
    }

    private func poll() {
        guard let value = currentBrightness() else { return }
        if let lastValue, abs(value - lastValue) < 0.001 { return }
        lastValue = value
        onChange?(value)
    }

    /// 내장 화면이 없으면(덮개를 닫은 클램쉘 모드 등) nil.
    private func currentBrightness() -> Double? {
        guard let getBrightness = Self.getBrightness,
              let builtin = displays.displays.first(where: \.isBuiltin)
        else { return nil }

        var value: Float = 0
        guard getBrightness(builtin.id, &value) == 0 else { return nil }
        return Double(value)
    }
}
