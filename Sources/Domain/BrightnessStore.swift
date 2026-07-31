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

    private func storage() -> [String: Double] {
        defaults.dictionary(forKey: storageKey) as? [String: Double] ?? [:]
    }
}
