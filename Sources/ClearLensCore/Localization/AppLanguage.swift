import Foundation

/// Supported UI & core localization options for ClearLens.
/// `.system` automatically tracks macOS System Settings (including per-app language in
/// System Settings → General → Language & Region → Applications).
public enum AppLanguage: String, CaseIterable, Identifiable, Sendable, Hashable, Codable {
    case system = "system"
    case zhHant = "zh-Hant"
    case en = "en"
    case ja = "ja"
    case zhHans = "zh-Hans"
    case ko = "ko"

    public var id: String { rawValue }

    /// Concrete languages backed by `.lproj` localization bundles.
    public static let concreteLanguages: [AppLanguage] = [
        .zhHant,
        .en,
        .ja,
        .zhHans,
        .ko
    ]

    /// Self-localized native display name for language menus (always readable regardless of active language).
    public var nativeDisplayName: String {
        switch self {
        case .system: return "System"
        case .zhHant: return "繁體中文"
        case .en: return "English"
        case .ja: return "日本語"
        case .zhHans: return "简体中文"
        case .ko: return "한국어"
        }
    }

    /// Resolves `.system` against `preferredLanguages` (defaults to `Locale.preferredLanguages`,
    /// which reflects both macOS global language and per-app System Settings overrides).
    public func resolved(preferredLanguages: [String] = Locale.preferredLanguages) -> AppLanguage {
        if self != .system {
            return self
        }
        return Self.resolveSystemLanguage(preferredLanguages: preferredLanguages)
    }

    /// Maps an ordered BCP-47 language list to the best supported concrete `AppLanguage`.
    public static func resolveSystemLanguage(preferredLanguages: [String] = Locale.preferredLanguages) -> AppLanguage {
        for raw in preferredLanguages {
            let tag = raw.lowercased().replacingOccurrences(of: "_", with: "-")
            if tag.hasPrefix("zh-hant") || tag.hasPrefix("zh-tw") || tag.hasPrefix("zh-hk") || tag.hasPrefix("zh-mo") {
                return .zhHant
            }
            if tag.hasPrefix("zh-hans") || tag.hasPrefix("zh-cn") || tag.hasPrefix("zh-sg") || tag == "zh" {
                return .zhHans
            }
            if tag == "ja" || tag.hasPrefix("ja-") {
                return .ja
            }
            if tag == "ko" || tag.hasPrefix("ko-") {
                return .ko
            }
            if tag == "en" || tag.hasPrefix("en-") {
                return .en
            }
        }
        return .en
    }

    /// Folder prefix used for `<lprojCode>.lproj` bundles.
    public var lprojCode: String {
        let concrete = resolved()
        return concrete.rawValue
    }

    /// Concrete `Locale` for SwiftUI environment, date formatting, and number formatting.
    public var locale: Locale {
        Locale(identifier: lprojCode)
    }
}
