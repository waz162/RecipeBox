import SwiftUI

/// Centralized keys + non-View accessors for user settings. Views use
/// `@AppStorage(SettingsKeys.…)` directly; non-View code (the importer,
/// background tasks) reads through `AppSettings`, which honors the same
/// `UserDefaults.standard` store and falls back to sensible defaults.
enum SettingsKeys {
    static let theme = "settings.theme"
    static let defaultSort = "settings.defaultSort"
    static let autoTagOnImport = "settings.autoTagOnImport"
    static let autoFetchImages = "settings.autoFetchImages"
    static let keepScreenAwake = "settings.keepScreenAwakeInCookMode"
}

/// App-wide appearance preference.
enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "Automatic"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var emoji: String {
        switch self {
        case .system: return "🪄"
        case .light: return "☀️"
        case .dark: return "🌙"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Convenience accessors for code that isn't a SwiftUI view. Defaults to `true`
/// for the smart toggles when the key has never been written.
enum AppSettings {
    static var autoTagOnImport: Bool { bool(SettingsKeys.autoTagOnImport, default: true) }
    static var autoFetchImages: Bool { bool(SettingsKeys.autoFetchImages, default: true) }
    static var keepScreenAwake: Bool { bool(SettingsKeys.keepScreenAwake, default: true) }

    private static func bool(_ key: String, default fallback: Bool) -> Bool {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key)
    }
}
