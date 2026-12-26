import Foundation

/// Categories that break down what macOS Settings vaguely lumps under "System Data / Other".
public enum StorageCategory: String, CaseIterable, Identifiable, Sendable, Hashable, Codable {
    case appCaches
    case developerCaches
    case applicationSupport
    case appContainers
    case logsAndDiagnostics
    case messagesMailBackups
    case systemAndShared
    case snapshotsAndPurgeable

    public var id: String { rawValue }

    public func title(in language: AppLanguage = .system) -> String {
        L10n.t("category.\(rawValue).title", lang: language)
    }

    public func subtitle(in language: AppLanguage = .system) -> String {
        L10n.t("category.\(rawValue).subtitle", lang: language)
    }

    public func whyInSystemData(in language: AppLanguage = .system) -> String {
        L10n.t("category.\(rawValue).why", lang: language)
    }

    public var title: String { title(in: .system) }
    public var subtitle: String { subtitle(in: .system) }
    public var whyInSystemData: String { whyInSystemData(in: .system) }

    public var sfSymbol: String {
        switch self {
        case .appCaches:
            return "bolt.horizontal.circle.fill"
        case .developerCaches:
            return "hammer.fill"
        case .applicationSupport:
            return "shippingbox.fill"
        case .appContainers:
            return "square.stack.3d.up.fill"
        case .logsAndDiagnostics:
            return "doc.text.magnifyingglass"
        case .messagesMailBackups:
            return "externaldrive.badge.timemachine"
        case .systemAndShared:
            return "gearshape.2.fill"
        case .snapshotsAndPurgeable:
            return "clock.arrow.circlepath"
        }
    }

    /// Indicates whether items in this category represent virtual APFS/snapshot metrics rather than direct deduplicated file totals.
    public var isVirtualCategory: Bool {
        self == .snapshotsAndPurgeable
    }
}
