import Foundation

/// Safety classification for every discovered storage item.
public enum SafetyLevel: String, CaseIterable, Identifiable, Sendable, Hashable, Codable {
    /// Safe to move to Trash: caches, logs, build intermediates that macOS or apps recreate automatically.
    case safe
    /// Requires user judgment: app support data, sandbox containers, backups, attachments.
    case caution
    /// Protected or system-managed: inspect-only, never eligible for automated Trash action.
    case inspectOnly

    public var id: String { rawValue }

    public func displayName(in language: AppLanguage = .system) -> String {
        switch self {
        case .safe: return L10n.t("safety.safe.name", lang: language)
        case .caution: return L10n.t("safety.caution.name", lang: language)
        case .inspectOnly: return L10n.t("safety.inspect.name", lang: language)
        }
    }

    public func shortLabel(in language: AppLanguage = .system) -> String {
        switch self {
        case .safe: return L10n.t("safety.safe.short", lang: language)
        case .caution: return L10n.t("safety.caution.short", lang: language)
        case .inspectOnly: return L10n.t("safety.inspect.short", lang: language)
        }
    }

    public func guidance(in language: AppLanguage = .system) -> String {
        switch self {
        case .safe: return L10n.t("safety.safe.guidance", lang: language)
        case .caution: return L10n.t("safety.caution.guidance", lang: language)
        case .inspectOnly: return L10n.t("safety.inspect.guidance", lang: language)
        }
    }

    public var displayName: String { displayName(in: .system) }
    public var shortLabel: String { shortLabel(in: .system) }
    public var guidance: String { guidance(in: .system) }

    public var canMoveToTrash: Bool {
        switch self {
        case .safe, .caution:
            return true
        case .inspectOnly:
            return false
        }
    }

    public var sortRank: Int {
        switch self {
        case .safe: return 0
        case .caution: return 1
        case .inspectOnly: return 2
        }
    }

    public var sfSymbol: String {
        switch self {
        case .safe:
            return "checkmark.shield.fill"
        case .caution:
            return "exclamationmark.triangle.fill"
        case .inspectOnly:
            return "lock.shield.fill"
        }
    }
}
