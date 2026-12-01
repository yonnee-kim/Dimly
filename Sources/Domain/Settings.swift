import Foundation

/// UserDefaults 기반 앱 설정.
final class Settings: SettingsProviding {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        registerDefaults()
    }

    var includesBuiltin: Bool {
        get { defaults.bool(forKey: Keys.includesBuiltin) }
        set { defaults.set(newValue, forKey: Keys.includesBuiltin) }
    }

    var stepSize: Double {
        get { defaults.double(forKey: Keys.stepSize) }
        set { defaults.set(newValue, forKey: Keys.stepSize) }
    }

    var brighten: Shortcut {
        get { shortcut(forKey: Keys.brighten) ?? .defaultBrighten }
        set { setShortcut(newValue, forKey: Keys.brighten) }
    }

    var dim: Shortcut {
        get { shortcut(forKey: Keys.dim) ?? .defaultDim }
        set { setShortcut(newValue, forKey: Keys.dim) }
    }

    var usesBrightnessKeys: Bool {
        get { defaults.bool(forKey: Keys.usesBrightnessKeys) }
        set { defaults.set(newValue, forKey: Keys.usesBrightnessKeys) }
    }

    var syncsWithBuiltin: Bool {
        get { defaults.bool(forKey: Keys.syncsWithBuiltin) }
        set { defaults.set(newValue, forKey: Keys.syncsWithBuiltin) }
    }

    var syncFullAt: Double {
        get { defaults.double(forKey: Keys.syncFullAt) }
        set { defaults.set(newValue, forKey: Keys.syncFullAt) }
    }

    private func registerDefaults() {
        defaults.register(defaults: [
            Keys.includesBuiltin: false,
            Keys.stepSize: 0.1,
            Keys.usesBrightnessKeys: false,
            Keys.syncsWithBuiltin: false,
            Keys.syncFullAt: 0.8,
        ])
    }

    private func shortcut(forKey key: String) -> Shortcut? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Shortcut.self, from: data)
    }

    private func setShortcut(_ shortcut: Shortcut, forKey key: String) {
        guard let data = try? JSONEncoder().encode(shortcut) else { return }
        defaults.set(data, forKey: key)
    }

    private enum Keys {
        static let includesBuiltin = "includesBuiltin"
        static let stepSize = "stepSize"
        static let brighten = "shortcut.brighten"
        static let dim = "shortcut.dim"
        static let usesBrightnessKeys = "usesBrightnessKeys"
        static let syncsWithBuiltin = "syncsWithBuiltin"
        static let syncFullAt = "syncFullAt"
    }
}
