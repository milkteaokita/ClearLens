import Foundation

/// Outcome of validating a target path or item against ClearLens's built-in safety rules.
public enum SafetyVerdict: Equatable, Sendable {
    case allowed
    case blocked(reason: String)

    public var isAllowed: Bool {
        if case .allowed = self { return true }
        return false
    }
}

/// Hardened path-protection engine that prevents trashing system roots, user personal folders,
/// keychains, preferences, critical databases, application bundles, or container parent roots.
public struct SafetyGuard: Sendable {
    private let homePath: String
    private let protectedExactPaths: Set<String>
    private let protectedPrefixes: [String]
    private let protectedExtensions: Set<String>
    private let protectedFilenames: Set<String>

    public init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        let home = Self.normalizePath(homeDirectory.path)
        self.homePath = home

        // Paths that must NEVER be trashed themselves (even if their individual children may be vetted).
        let exact: [String] = [
            "/",
            "/System",
            "/Library",
            "/Library/Caches",
            "/Library/Logs",
            "/Library/Application Support",
            "/Library/Preferences",
            "/Library/Keychains",
            "/Library/Security",
            "/Library/Updates",
            "/Applications",
            "/Users",
            "/Volumes",
            "/private",
            "/private/var",
            "/private/var/folders",
            "/private/tmp",
            "/tmp",
            home,
            "\(home)/Desktop",
            "\(home)/Documents",
            "\(home)/Downloads",
            "\(home)/Movies",
            "\(home)/Music",
            "\(home)/Pictures",
            "\(home)/Public",
            "\(home)/Applications",
            "\(home)/.Trash",
            "\(home)/Library",
            "\(home)/Library/Caches",
            "\(home)/Library/Logs",
            "\(home)/Library/Application Support",
            "\(home)/Library/Containers",
            "\(home)/Library/Group Containers",
            "\(home)/Library/Developer",
            "\(home)/Library/Developer/Xcode",
            "\(home)/Library/Developer/CoreSimulator",
            "\(home)/Library/Preferences",
            "\(home)/Library/Keychains",
            "\(home)/Library/Messages",
            "\(home)/Library/Mail",
            "\(home)/Library/Safari",
            "\(home)/Library/Cookies",
            "\(home)/Library/Accounts",
            "\(home)/Library/Mobile Documents",
            "\(home)/Library/CloudStorage",
            "\(home)/Library/Application Support/MobileSync",
            "\(home)/Library/Application Support/MobileSync/Backup"
        ]
        self.protectedExactPaths = Set(exact.map(Self.normalizePath))

        // Prefixes where neither the directory nor ANY descendant may ever be trashed.
        let prefixes: [String] = [
            "/System",
            "/usr",
            "/bin",
            "/sbin",
            "/etc",
            "/dev",
            "/private/etc",
            "/private/var/db",
            "/private/var/vm",
            "/private/var/root",
            "/Library/Keychains",
            "/Library/Preferences",
            "/Library/Security",
            "/Library/Extensions",
            "/Library/SystemExtensions",
            "/Library/Frameworks",
            "/Library/LaunchDaemons",
            "/Library/LaunchAgents",
            "/Library/Application Support/Apple",
            "/Library/Application Support/com.apple.TCC",
            "\(home)/Library/Keychains",
            "\(home)/Library/Preferences",
            "\(home)/Library/Accounts",
            "\(home)/Library/Calendars",
            "\(home)/Library/Contacts",
            "\(home)/Library/Cookies",
            "\(home)/Library/IdentityServices",
            "\(home)/Library/Mail",
            "\(home)/Library/Safari",
            "\(home)/Library/Mobile Documents",
            "\(home)/Library/CloudStorage",
            "\(home)/Library/Application Support/AddressBook",
            "\(home)/Library/Application Support/CloudDocs",
            "\(home)/Library/Application Support/com.apple.TCC",
            "\(home)/Library/Application Support/Dock",
            "\(home)/Library/Application Support/FileProvider",
            "\(home)/Library/Application Support/Knowledge",
            "\(home)/Library/Application Support/SyncServices",
            "\(home)/Library/Group Containers/group.com.apple.notes",
            "\(home)/Library/Group Containers/group.com.apple.reminders",
            "\(home)/.ssh",
            "\(home)/.gnupg",
            "\(home)/.aws",
            "\(home)/.kube"
        ]
        self.protectedPrefixes = prefixes.map(Self.normalizePath)

        self.protectedExtensions = [
            "app",
            "kext",
            "systemextension",
            "keychain",
            "keychain-db",
            "photoslibrary",
            "musiclibrary",
            "tvlibrary"
        ]

        self.protectedFilenames = [
            "chat.db",
            "chat.db-wal",
            "chat.db-shm",
            "Bookmarks.plist",
            "History.db",
            "login.keychain-db",
            "System.keychain",
            "TCC.db"
        ]
    }

    /// Validates a single URL (both raw standardized path and symlink-resolved path).
    public func validate(url: URL) -> SafetyVerdict {
        guard url.isFileURL else {
            return .blocked(reason: "僅允許操作本機檔案路徑。")
        }

        let rawPath = Self.normalizePath(url.standardizedFileURL.path)
        let resolvedPath = Self.normalizePath(url.resolvingSymlinksInPath().standardizedFileURL.path)

        for candidate in [rawPath, resolvedPath] {
            if let verdict = checkSinglePath(candidate) {
                return verdict
            }
        }

        return .allowed
    }

    /// Validates a `ScannedItem` before moving to Trash.
    public func validate(item: ScannedItem) -> SafetyVerdict {
        if item.isVirtual {
            return .blocked(reason: "此項目屬於系統動態管理的虛擬空間，無法直接移至垃圾桶。")
        }
        if !item.safetyLevel.canMoveToTrash {
            return .blocked(reason: "此項目被標記為「\(item.safetyLevel.displayName)」，僅供檢視以保護系統安全。")
        }
        guard let url = item.url else {
            return .blocked(reason: "此項目沒有對應的實體檔案路徑。")
        }
        return validate(url: url)
    }

    /// Returns true if a path should be forced to `.inspectOnly` during scanning.
    public func isProtectedPath(_ url: URL) -> Bool {
        !validate(url: url).isAllowed
    }

    private func checkSinglePath(_ path: String) -> SafetyVerdict? {
        if path.isEmpty || path == "/" {
            return .blocked(reason: "禁止刪除系統根目錄。")
        }

        if protectedExactPaths.contains(path) {
            return .blocked(reason: "受保護的系統或核心父目錄：\(path)")
        }

        for prefix in protectedPrefixes {
            if path == prefix || path.hasPrefix(prefix + "/") {
                return .blocked(reason: "位於受保護區域（\(prefix)），禁止自動清理。")
            }
        }

        let url = URL(fileURLWithPath: path)
        let ext = url.pathExtension.lowercased()
        if !ext.isEmpty && protectedExtensions.contains(ext) {
            return .blocked(reason: "受保護的封裝或資料庫類型（.\(ext)），請透過系統工具管理。")
        }

        let filename = url.lastPathComponent
        if protectedFilenames.contains(filename) {
            return .blocked(reason: "受保護的關鍵系統或資料庫檔案（\(filename)）。")
        }

        return nil
    }

    public static func normalizePath(_ raw: String) -> String {
        var normalized = (raw as NSString).standardizingPath
        while normalized.count > 1 && normalized.hasSuffix("/") {
            normalized.removeLast()
        }
        return normalized
    }
}
