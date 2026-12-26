import Foundation

/// A single inspectable and optionally cleanable item discovered inside macOS "System Data / Other".
public struct ScannedItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let subtitle: String?
    public let url: URL?
    public let appBundleURL: URL?
    public let category: StorageCategory
    public let sizeBytes: Int64
    public let fileCount: Int
    public let lastModified: Date?
    public let safetyLevel: SafetyLevel
    public let explanation: String
    public let whySystemData: String
    public let removalImpact: String
    /// `true` if matching app is currently installed, `false` if likely leftover, `nil` if not app-specific.
    public let isAppInstalled: Bool?
    /// True for non-file virtual entries such as Time Machine local snapshots or APFS purgeable space.
    public let isVirtual: Bool
    /// Number of subdirectories or files skipped inside this item due to macOS permissions (e.g., Full Disk Access).
    public let accessDeniedCount: Int
    /// Optional command or guidance hint for inspect-only items (e.g., Time Machine settings).
    public let manualGuidance: String?

    public init(
        id: String,
        name: String,
        subtitle: String? = nil,
        url: URL? = nil,
        appBundleURL: URL? = nil,
        category: StorageCategory,
        sizeBytes: Int64,
        fileCount: Int = 0,
        lastModified: Date? = nil,
        safetyLevel: SafetyLevel,
        explanation: String,
        whySystemData: String,
        removalImpact: String,
        isAppInstalled: Bool? = nil,
        isVirtual: Bool = false,
        accessDeniedCount: Int = 0,
        manualGuidance: String? = nil
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.url = url
        self.appBundleURL = appBundleURL
        self.category = category
        self.sizeBytes = sizeBytes
        self.fileCount = fileCount
        self.lastModified = lastModified
        self.safetyLevel = safetyLevel
        self.explanation = explanation
        self.whySystemData = whySystemData
        self.removalImpact = removalImpact
        self.isAppInstalled = isAppInstalled
        self.isVirtual = isVirtual
        self.accessDeniedCount = accessDeniedCount
        self.manualGuidance = manualGuidance
    }

    public func displayPath(in language: AppLanguage = .system) -> String {
        guard let url else { return L10n.t("item.no_single_path", lang: language) }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let path = url.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }

    public var displayPath: String {
        displayPath(in: .system)
    }

    public var isSelectableForTrash: Bool {
        !isVirtual && url != nil && safetyLevel.canMoveToTrash
    }
}

/// Entry used when drilling down inside a folder to inspect what is taking space.
public struct SubfolderEntry: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let url: URL
    public let isDirectory: Bool
    public let sizeBytes: Int64
    public let fileCount: Int
    public let lastModified: Date?
    public let accessDeniedCount: Int

    public init(
        url: URL,
        isDirectory: Bool,
        sizeBytes: Int64,
        fileCount: Int,
        lastModified: Date?,
        accessDeniedCount: Int
    ) {
        self.id = url.path
        self.name = url.lastPathComponent
        self.url = url
        self.isDirectory = isDirectory
        self.sizeBytes = sizeBytes
        self.fileCount = fileCount
        self.lastModified = lastModified
        self.accessDeniedCount = accessDeniedCount
    }
}

/// Shared decimal byte formatter matching macOS Finder and Storage Settings (1 GB = 1,000,000,000 bytes).
public enum ByteFormatter {
    public static func string(from bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB, .useTB]
        formatter.includesUnit = true
        formatter.isAdaptive = true
        return formatter.string(fromByteCount: max(0, bytes))
    }
}
