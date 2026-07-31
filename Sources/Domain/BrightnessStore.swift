import Foundation

protocol BrightnessPersisting {
    func level(for key: DisplayKey) -> Double?
    func setLevel(_ level: Double, for key: DisplayKey)
    func allLevels() -> [DisplayKey: Double]
}

/// 디스플레이별 밝기 레벨을 UserDefaults에 영속화한다.
final class BrightnessStore: BrightnessPersisting {
    private let defaults: UserDefaults
    private let storageKey = "displayBrightnessLevels"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func level(for key: DisplayKey) -> Double? {
        storage()[key.rawValue]
    }

    func setLevel(_ level: Double, for key: DisplayKey) {
        var current = storage()
        current[key.rawValue] = level
        defaults.set(current, forKey: storageKey)
    }

    func allLevels() -> [DisplayKey: Double] {
        storage().reduce(into: [:]) { result, entry in
            result[DisplayKey(rawValue: entry.key)] = entry.value
        }
    }

    /// 값을 개별적으로 변환한다. 딕셔너리 전체를 `as? [String: Double]`로
    /// 캐스팅하면 항목 하나만 손상돼도 전체가 nil이 되어 모든 디스플레이의
    /// 저장된 밝기가 한꺼번에 사라진다.
    private func storage() -> [String: Double] {
        let raw = defaults.dictionary(forKey: storageKey) ?? [:]
        return raw.compactMapValues { $0 as? Double }
    }
}
