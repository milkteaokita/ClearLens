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
    public func validate(url: URL, language: AppLanguage = .system) -> SafetyVerdict {
        guard url.isFileURL else {
            return .blocked(reason: L10n.t("guard.local_only", lang: language))
        }

        let rawPath = Self.normalizePath(url.standardizedFileURL.path)
        let resolvedPath = Self.normalizePath(url.resolvingSymlinksInPath().standardizedFileURL.path)

        for candidate in [rawPath, resolvedPath] {
            if let verdict = checkSinglePath(candidate, language: language) {
                return verdict
            }
        }

        return .allowed
    }

    /// Validates a `ScannedItem` before moving to Trash.
    public func validate(item: ScannedItem, language: AppLanguage = .system) -> SafetyVerdict {
        if item.isVirtual {
            return .blocked(reason: L10n.t("guard.virtual_item", lang: language))
        }
        if !item.safetyLevel.canMoveToTrash {
            return .blocked(
                reason: L10n.f("guard.inspect_only", lang: language, item.safetyLevel.displayName(in: language))
            )
        }
        guard let url = item.url else {
            return .blocked(reason: L10n.t("guard.no_path", lang: language))
        }
        return validate(url: url, language: language)
    }

    /// Returns true if a path should be forced to `.inspectOnly` during scanning.
    public func isProtectedPath(_ url: URL) -> Bool {
        !validate(url: url).isAllowed
    }

    private func checkSinglePath(_ path: String, language: AppLanguage) -> SafetyVerdict? {
        if path.isEmpty || path == "/" {
            return .blocked(reason: L10n.t("guard.root_dir", lang: language))
        }

        if protectedExactPaths.contains(path) {
            return .blocked(reason: L10n.f("guard.protected_parent", lang: language, path))
        }

        for prefix in protectedPrefixes {
            if path == prefix || path.hasPrefix(prefix + "/") {
                return .blocked(reason: L10n.f("guard.protected_prefix", lang: language, prefix))
            }
        }

        let url = URL(fileURLWithPath: path)
        let ext = url.pathExtension.lowercased()
        if !ext.isEmpty && protectedExtensions.contains(ext) {
            return .blocked(reason: L10n.f("guard.protected_ext", lang: language, ext))
        }

        let filename = url.lastPathComponent
        if protectedFilenames.contains(filename) {
            return .blocked(reason: L10n.f("guard.protected_file", lang: language, filename))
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
