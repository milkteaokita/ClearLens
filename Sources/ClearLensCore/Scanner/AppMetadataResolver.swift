import Foundation

/// Basic metadata about an installed macOS `.app` bundle.
public struct InstalledAppInfo: Sendable {
    public let name: String
    public let bundleIdentifier: String
    public let appURL: URL
}

/// Curated explanation and safety profile for known macOS System Data locations.
public struct KnownLocationProfile: Sendable {
    public let displayName: String
    public let safetyLevel: SafetyLevel
    public let explanation: String
    public let whySystemData: String
    public let removalImpact: String
    public let manualGuidance: String?

    public init(
        displayName: String,
        safetyLevel: SafetyLevel,
        explanation: String,
        whySystemData: String,
        removalImpact: String,
        manualGuidance: String? = nil
    ) {
        self.displayName = displayName
        self.safetyLevel = safetyLevel
        self.explanation = explanation
        self.whySystemData = whySystemData
        self.removalImpact = removalImpact
        self.manualGuidance = manualGuidance
    }
}

/// Resolves macOS app names, bundle IDs, Sequoia UUID container metadata, and localized explanations.
public struct AppMetadataResolver: Sendable {
    private let byBundleID: [String: InstalledAppInfo]
    private let byNormalizedName: [String: InstalledAppInfo]

    public init(scanInstalledApps: Bool = true) {
        if scanInstalledApps {
            let apps = Self.discoverInstalledApps()
            var bundleMap: [String: InstalledAppInfo] = [:]
            var nameMap: [String: InstalledAppInfo] = [:]
            for app in apps {
                bundleMap[app.bundleIdentifier.lowercased()] = app
                nameMap[Self.normalizeKey(app.name)] = app
            }
            self.byBundleID = bundleMap
            self.byNormalizedName = nameMap
        } else {
            self.byBundleID = [:]
            self.byNormalizedName = [:]
        }
    }

    public func matchInstalledApp(folderName: String, containerBundleID: String? = nil) -> InstalledAppInfo? {
        if let bundleID = containerBundleID?.lowercased(), let exact = byBundleID[bundleID] {
            return exact
        }
        let lower = folderName.lowercased()
        if let exact = byBundleID[lower] {
            return exact
        }
        let strippedGroup = lower.hasPrefix("group.") ? String(lower.dropFirst(6)) : lower
        if let exact = byBundleID[strippedGroup] {
            return exact
        }
        if let dotIndex = lower.firstIndex(of: ".") {
            let prefix = lower[..<dotIndex]
            if prefix.count == 10 {
                let rest = String(lower[lower.index(after: dotIndex)...])
                if let exact = byBundleID[rest] {
                    return exact
                }
            }
        }
        let normalized = Self.normalizeKey(folderName)
        if let byName = byNormalizedName[normalized] {
            return byName
        }
        return nil
    }

    /// Reads macOS container metadata plist (`.com.apple.containermanagerd.metadata.plist`)
    /// so UUID-named containers on macOS Sonoma/Sequoia resolve back to their real bundle ID.
    public func readContainerBundleIdentifier(at containerURL: URL) -> String? {
        let plistURL = containerURL.appendingPathComponent(".com.apple.containermanagerd.metadata.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let identifier = plist["MCMMetadataIdentifier"] as? String,
              !identifier.isEmpty else {
            return nil
        }
        return identifier
    }

    /// Returns a curated localized explanation when the folder matches a well-known macOS offender.
    public func knownProfile(
        forFolderName name: String,
        category: StorageCategory,
        language: AppLanguage = .system
    ) -> KnownLocationProfile? {
        let lower = name.lowercased()
        let t: (String) -> String = { L10n.t($0, lang: language) }

        if lower == "deriveddata" {
            return KnownLocationProfile(
                displayName: t("known.deriveddata.name"),
                safetyLevel: .safe,
                explanation: t("known.deriveddata.exp"),
                whySystemData: t("known.deriveddata.why"),
                removalImpact: t("known.deriveddata.impact")
            )
        }
        if lower.contains("devicesupport") {
            return KnownLocationProfile(
                displayName: L10n.f("known.devicesupport.name", lang: language, name),
                safetyLevel: .safe,
                explanation: t("known.devicesupport.exp"),
                whySystemData: t("known.devicesupport.why"),
                removalImpact: t("known.devicesupport.impact")
            )
        }
        if lower == "archives" && category == .developerCaches {
            return KnownLocationProfile(
                displayName: t("known.archives.name"),
                safetyLevel: .caution,
                explanation: t("known.archives.exp"),
                whySystemData: t("known.archives.why"),
                removalImpact: t("known.archives.impact")
            )
        }
        if lower == "coresimulator" || (lower == "devices" && category == .developerCaches) {
            return KnownLocationProfile(
                displayName: t("known.simulator.name"),
                safetyLevel: .caution,
                explanation: t("known.simulator.exp"),
                whySystemData: t("known.simulator.why"),
                removalImpact: t("known.simulator.impact")
            )
        }
        if lower == "homebrew" {
            return KnownLocationProfile(
                displayName: t("known.homebrew.name"),
                safetyLevel: .safe,
                explanation: t("known.homebrew.exp"),
                whySystemData: t("known.homebrew.why"),
                removalImpact: t("known.homebrew.impact")
            )
        }
        if lower == "com.docker.docker" || lower == "docker" {
            return KnownLocationProfile(
                displayName: t("known.docker.name"),
                safetyLevel: .caution,
                explanation: t("known.docker.exp"),
                whySystemData: t("known.docker.why"),
                removalImpact: t("known.docker.impact")
            )
        }
        if lower.contains("google") && (lower.contains("chrome") || category == .appCaches) {
            return KnownLocationProfile(
                displayName: t("known.chrome.name"),
                safetyLevel: .safe,
                explanation: t("known.chrome.exp"),
                whySystemData: t("known.chrome.why"),
                removalImpact: t("known.chrome.impact")
            )
        }
        if lower.contains("spotify") {
            return KnownLocationProfile(
                displayName: t("known.spotify.name"),
                safetyLevel: .safe,
                explanation: t("known.spotify.exp"),
                whySystemData: t("known.spotify.why"),
                removalImpact: t("known.spotify.impact")
            )
        }
        if lower.contains("slack") {
            let isCache = category == .appCaches
            return KnownLocationProfile(
                displayName: isCache ? t("known.slack.cache.name") : t("known.slack.app.name"),
                safetyLevel: isCache ? .safe : .caution,
                explanation: isCache ? t("known.slack.cache.exp") : t("known.slack.app.exp"),
                whySystemData: t("known.slack.why"),
                removalImpact: isCache ? t("known.slack.cache.impact") : t("known.slack.app.impact")
            )
        }
        if lower.contains("discord") {
            let isCache = category == .appCaches
            return KnownLocationProfile(
                displayName: isCache ? t("known.discord.cache.name") : t("known.discord.app.name"),
                safetyLevel: isCache ? .safe : .caution,
                explanation: t("known.discord.exp"),
                whySystemData: t("known.discord.why"),
                removalImpact: isCache ? t("known.discord.cache.impact") : t("known.discord.app.impact")
            )
        }
        if lower.contains("line") && lower.contains("naver") {
            return KnownLocationProfile(
                displayName: t("known.line.name"),
                safetyLevel: .caution,
                explanation: t("known.line.exp"),
                whySystemData: t("known.line.why"),
                removalImpact: t("known.line.impact")
            )
        }
        if lower.contains("telegram") {
            return KnownLocationProfile(
                displayName: t("known.telegram.name"),
                safetyLevel: .caution,
                explanation: t("known.telegram.exp"),
                whySystemData: t("known.telegram.why"),
                removalImpact: t("known.telegram.impact")
            )
        }
        if lower == "mobilesync" {
            return KnownLocationProfile(
                displayName: t("known.mobilesync.name"),
                safetyLevel: .caution,
                explanation: t("known.mobilesync.exp"),
                whySystemData: t("known.mobilesync.why"),
                removalImpact: t("known.mobilesync.impact")
            )
        }
        if lower == "attachments" && category == .messagesMailBackups {
            return KnownLocationProfile(
                displayName: t("known.messages_att.name"),
                safetyLevel: .caution,
                explanation: t("known.messages_att.exp"),
                whySystemData: t("known.messages_att.why"),
                removalImpact: t("known.messages_att.impact")
            )
        }
        if lower == "saved application state" {
            return KnownLocationProfile(
                displayName: t("known.savedstate.name"),
                safetyLevel: .safe,
                explanation: t("known.savedstate.exp"),
                whySystemData: t("known.savedstate.why"),
                removalImpact: t("known.savedstate.impact")
            )
        }
        if lower.contains("adobe") {
            let isCache = category == .appCaches
            return KnownLocationProfile(
                displayName: isCache ? t("known.adobe.cache.name") : t("known.adobe.app.name"),
                safetyLevel: isCache ? .safe : .caution,
                explanation: t("known.adobe.exp"),
                whySystemData: t("known.adobe.why"),
                removalImpact: isCache ? t("known.adobe.cache.impact") : t("known.adobe.app.impact")
            )
        }
        if lower == "com.apple.bird" || lower == "clouddocs" {
            return KnownLocationProfile(
                displayName: t("known.clouddocs.name"),
                safetyLevel: .inspectOnly,
                explanation: t("known.clouddocs.exp"),
                whySystemData: t("known.clouddocs.why"),
                removalImpact: t("known.clouddocs.impact"),
                manualGuidance: t("known.clouddocs.guidance")
            )
        }

        return nil
    }

    /// Generates an informative localized fallback description when an item isn't in the curated dictionary.
    public func genericProfile(
        folderName: String,
        resolvedApp: InstalledAppInfo?,
        category: StorageCategory,
        isProtected: Bool,
        language: AppLanguage = .system
    ) -> KnownLocationProfile {
        let displayName = resolvedApp?.name ?? Self.humanizeIdentifier(folderName)
        let why = category.whyInSystemData(in: language)

        if isProtected {
            return KnownLocationProfile(
                displayName: displayName,
                safetyLevel: .inspectOnly,
                explanation: L10n.t("generic.protected.exp", lang: language),
                whySystemData: why,
                removalImpact: L10n.t("generic.protected.impact", lang: language)
            )
        }

        switch category {
        case .appCaches:
            let exp = resolvedApp != nil
                ? L10n.f("generic.cache.installed.exp", lang: language, displayName)
                : L10n.f("generic.cache.uninstalled.exp", lang: language, folderName)
            return KnownLocationProfile(
                displayName: displayName,
                safetyLevel: .safe,
                explanation: exp,
                whySystemData: why,
                removalImpact: L10n.t("generic.cache.impact", lang: language)
            )

        case .logsAndDiagnostics:
            return KnownLocationProfile(
                displayName: displayName,
                safetyLevel: .safe,
                explanation: L10n.f("generic.logs.exp", lang: language, displayName),
                whySystemData: why,
                removalImpact: L10n.t("generic.logs.impact", lang: language)
            )

        case .developerCaches:
            return KnownLocationProfile(
                displayName: displayName,
                safetyLevel: .safe,
                explanation: L10n.f("generic.dev.exp", lang: language, folderName),
                whySystemData: why,
                removalImpact: L10n.t("generic.dev.impact", lang: language)
            )

        case .applicationSupport:
            let exp = resolvedApp != nil
                ? L10n.f("generic.appsupport.installed.exp", lang: language, displayName)
                : L10n.t("generic.appsupport.uninstalled.exp", lang: language)
            return KnownLocationProfile(
                displayName: displayName,
                safetyLevel: .caution,
                explanation: exp,
                whySystemData: why,
                removalImpact: L10n.t("generic.appsupport.impact", lang: language)
            )

        case .appContainers:
            let exp = resolvedApp != nil
                ? L10n.f("generic.container.installed.exp", lang: language, displayName)
                : L10n.f("generic.container.uninstalled.exp", lang: language, folderName)
            return KnownLocationProfile(
                displayName: displayName,
                safetyLevel: .caution,
                explanation: exp,
                whySystemData: why,
                removalImpact: L10n.t("generic.container.impact", lang: language)
            )

        case .messagesMailBackups:
            return KnownLocationProfile(
                displayName: displayName,
                safetyLevel: .caution,
                explanation: L10n.t("generic.messages.exp", lang: language),
                whySystemData: why,
                removalImpact: L10n.t("generic.messages.impact", lang: language)
            )

        case .systemAndShared:
            return KnownLocationProfile(
                displayName: displayName,
                safetyLevel: .inspectOnly,
                explanation: L10n.t("generic.system.exp", lang: language),
                whySystemData: why,
                removalImpact: L10n.t("generic.system.impact", lang: language)
            )

        case .snapshotsAndPurgeable:
            return KnownLocationProfile(
                displayName: displayName,
                safetyLevel: .inspectOnly,
                explanation: L10n.t("generic.snapshot.exp", lang: language),
                whySystemData: why,
                removalImpact: L10n.t("generic.snapshot.impact", lang: language)
            )
        }
    }

    public static func humanizeIdentifier(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("com.apple.") {
            let suffix = trimmed.dropFirst("com.apple.".count)
            return "Apple \(suffix)"
        }
        let parts = trimmed.split(separator: ".")
        if parts.count >= 3, (parts[0] == "com" || parts[0] == "org" || parts[0] == "net" || parts[0] == "io" || parts[0] == "app") {
            let candidate = String(parts.last ?? "")
            if !candidate.isEmpty {
                return candidate
            }
        }
        return trimmed
    }

    private static func normalizeKey(_ value: String) -> String {
        value.lowercased()
            .replacingOccurrences(of: ".app", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
    }

    private static func discoverInstalledApps() -> [InstalledAppInfo] {
        let fm = FileManager.default
        let searchRoots = [
            URL(fileURLWithPath: "/Applications"),
            URL(fileURLWithPath: "/System/Applications"),
            URL(fileURLWithPath: "/System/Applications/Utilities"),
            fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        ]

        var results: [InstalledAppInfo] = []
        for root in searchRoots {
            guard let items = try? fm.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for item in items where item.pathExtension.lowercased() == "app" {
                let bundle = Bundle(url: item)
                let bundleID = bundle?.bundleIdentifier ?? ""
                let displayName = (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                    ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
                    ?? item.deletingPathExtension().lastPathComponent

                if !bundleID.isEmpty || !displayName.isEmpty {
                    results.append(
                        InstalledAppInfo(
                            name: displayName,
                            bundleIdentifier: bundleID,
                            appURL: item
                        )
                    )
                }
            }
        }
        return results
    }
}
