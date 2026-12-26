import Foundation

/// Centralized `.lproj/Localizable.strings` lookup engine supporting instant live language switching
/// alongside native macOS System Settings per-app localization.
public enum L10n {
    public static let userDefaultsKey = "clearlens.appLanguage"

    /// Reads the saved user language preference (defaults to `.system`).
    public static func savedPreference() -> AppLanguage {
        guard let raw = UserDefaults.standard.string(forKey: userDefaultsKey),
              let lang = AppLanguage(rawValue: raw) else {
            return .system
        }
        return lang
    }

    /// Saves the user language preference.
    public static func savePreference(_ language: AppLanguage) {
        if language == .system {
            UserDefaults.standard.removeObject(forKey: userDefaultsKey)
        } else {
            UserDefaults.standard.set(language.rawValue, forKey: userDefaultsKey)
        }
    }

    /// Resolves the localized string for `key` in the requested `language`.
    public static func t(_ key: String, lang: AppLanguage = .system) -> String {
        let concrete = lang.resolved()
        if let bundle = lprojBundle(for: concrete) {
            let sentinel = "__CLEARLENS_MISSING__"
            let value = bundle.localizedString(forKey: key, value: sentinel, table: "Localizable")
            if value != sentinel {
                return value
            }
        }
        if concrete != .en, let fallback = lprojBundle(for: .en) {
            let sentinel = "__CLEARLENS_MISSING__"
            let value = fallback.localizedString(forKey: key, value: sentinel, table: "Localizable")
            if value != sentinel {
                return value
            }
        }
        return key
    }

    /// Resolves a formatted localized string using the concrete language's `Locale`.
    public static func f(_ key: String, lang: AppLanguage = .system, _ arguments: CVarArg...) -> String {
        let template = t(key, lang: lang)
        let concrete = lang.resolved()
        return String(format: template, locale: concrete.locale, arguments: arguments)
    }

    /// Returns all key-value pairs in a concrete language's `Localizable.strings` (used by unit tests).
    public static func rawTable(for language: AppLanguage) -> [String: String]? {
        let concrete = language.resolved()
        guard let bundle = lprojBundle(for: concrete),
              let url = bundle.url(forResource: "Localizable", withExtension: "strings"),
              let dict = NSDictionary(contentsOf: url) as? [String: String] else {
            return nil
        }
        return dict
    }

    private static func lprojBundle(for concrete: AppLanguage) -> Bundle? {
        let code = concrete.rawValue
        // SwiftPM lowercases `.lproj` directories (e.g. `zh-hant.lproj`), whereas `.app` bundles keep canonical case (`zh-Hant.lproj`).
        let candidates = code == code.lowercased() ? [code] : [code, code.lowercased()]
        for bundleRoot in [Bundle.module, Bundle.main] {
            for candidate in candidates {
                if let path = bundleRoot.path(forResource: candidate, ofType: "lproj"),
                   let bundle = Bundle(path: path) {
                    return bundle
                }
            }
        }
        return nil
    }
}
