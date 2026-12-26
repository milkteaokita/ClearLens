import Foundation

/// Configuration for `SystemDataScanner` so production runs and unit tests can share the exact same logic.
public struct ScannerConfiguration: Sendable {
    public let homeDirectory: URL
    public let systemLibraryDirectory: URL
    public let includeSystemLocations: Bool
    public let includeSnapshots: Bool
    public let minimumItemSizeBytes: Int64
    public let scanInstalledApps: Bool

    public init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        systemLibraryDirectory: URL = URL(fileURLWithPath: "/Library"),
        includeSystemLocations: Bool = true,
        includeSnapshots: Bool = true,
        minimumItemSizeBytes: Int64 = 1_000_000,
        scanInstalledApps: Bool = true
    ) {
        self.homeDirectory = homeDirectory
        self.systemLibraryDirectory = systemLibraryDirectory
        self.includeSystemLocations = includeSystemLocations
        self.includeSnapshots = includeSnapshots
        self.minimumItemSizeBytes = minimumItemSizeBytes
        self.scanInstalledApps = scanInstalledApps
    }
}

private struct CLITargetSpec: Sendable {
    let relativePath: String
    let keyPrefix: String
    let safety: SafetyLevel
}

private struct SystemTargetSpec: Sendable {
    let url: URL
    let keyPrefix: String
}

/// Core orchestrator that dissects macOS "System Data / Other" into clear, non-overlapping categories
/// with localized human-readable explanations and safety ratings.
public final class SystemDataScanner: Sendable {
    private let config: ScannerConfiguration
    private let safetyGuard: SafetyGuard

    private static let cliTargets: [CLITargetSpec] = [
        CLITargetSpec(relativePath: ".npm", keyPrefix: "cli.npm", safety: .safe),
        CLITargetSpec(relativePath: ".pnpm-store", keyPrefix: "cli.pnpm", safety: .safe),
        CLITargetSpec(relativePath: ".yarn", keyPrefix: "cli.yarn", safety: .safe),
        CLITargetSpec(relativePath: ".cache", keyPrefix: "cli.dotcache", safety: .safe),
        CLITargetSpec(relativePath: ".gradle/caches", keyPrefix: "cli.gradle", safety: .safe),
        CLITargetSpec(relativePath: ".m2/repository", keyPrefix: "cli.maven", safety: .safe),
        CLITargetSpec(relativePath: ".cargo/registry", keyPrefix: "cli.cargo", safety: .safe),
        CLITargetSpec(relativePath: ".cocoapods", keyPrefix: "cli.cocoapods", safety: .safe),
        CLITargetSpec(relativePath: ".pub-cache", keyPrefix: "cli.pubcache", safety: .safe),
        CLITargetSpec(relativePath: "go/pkg/mod/cache", keyPrefix: "cli.gomod", safety: .safe),
        CLITargetSpec(relativePath: ".ollama/models", keyPrefix: "cli.ollama", safety: .caution)
    ]

    public init(configuration: ScannerConfiguration = ScannerConfiguration()) {
        self.config = configuration
        self.safetyGuard = SafetyGuard(homeDirectory: configuration.homeDirectory)
    }

    public func scan(
        language: AppLanguage = .system,
        onProgress: (@Sendable (ScanProgress) -> Void)? = nil
    ) async -> ScanResult {
        let lang = language.resolved()
        let resolver = AppMetadataResolver(scanInstalledApps: config.scanInstalledApps)
        let home = config.homeDirectory
        let userLibrary = home.appendingPathComponent("Library")

        let devCacheNamesInUserCaches: Set<String> = [
            "Homebrew",
            "pip",
            "CocoaPods",
            "org.carthage.CarthageKit",
            "com.apple.dt.Xcode",
            "com.apple.dt.XCTest",
            "yarn",
            "pnpm",
            "uv",
            "go-build",
            "typescript"
        ]

        let appSupportExcludedChildren: Set<String> = ["MobileSync"]
        let containerExcludedChildren: Set<String> = ["com.docker.docker"]

        let stages: [(String, @Sendable () -> [ScannedItem])] = [
            (L10n.t("scan.stage.appCaches", lang: lang), {
                self.scanAppCaches(
                    userLibrary: userLibrary,
                    devCacheNames: devCacheNamesInUserCaches,
                    resolver: resolver,
                    language: lang
                )
            }),
            (L10n.t("scan.stage.developerCaches", lang: lang), {
                self.scanDeveloperCaches(
                    home: home,
                    userLibrary: userLibrary,
                    devCacheNames: devCacheNamesInUserCaches,
                    resolver: resolver,
                    language: lang
                )
            }),
            (L10n.t("scan.stage.applicationSupport", lang: lang), {
                self.scanApplicationSupport(
                    userLibrary: userLibrary,
                    excludedNames: appSupportExcludedChildren,
                    resolver: resolver,
                    language: lang
                )
            }),
            (L10n.t("scan.stage.appContainers", lang: lang), {
                self.scanContainers(
                    userLibrary: userLibrary,
                    excludedNames: containerExcludedChildren,
                    resolver: resolver,
                    language: lang
                )
            }),
            (L10n.t("scan.stage.logsAndDiagnostics", lang: lang), {
                self.scanLogsAndDiagnostics(
                    userLibrary: userLibrary,
                    resolver: resolver,
                    language: lang
                )
            }),
            (L10n.t("scan.stage.messagesMailBackups", lang: lang), {
                self.scanMessagesMailAndBackups(
                    userLibrary: userLibrary,
                    resolver: resolver,
                    language: lang
                )
            }),
            (L10n.t("scan.stage.systemAndShared", lang: lang), {
                self.config.includeSystemLocations
                    ? self.scanSystemAndShared(language: lang)
                    : []
            })
        ]

        let totalSteps = stages.count + 1
        var allItems: [ScannedItem] = []
        var completed = 0
        var discoveredBytes: Int64 = 0

        onProgress?(
            ScanProgress(
                completedSteps: 0,
                totalSteps: totalSteps,
                currentStage: L10n.t("scan.stage.prepare", lang: lang),
                discoveredBytes: 0
            )
        )

        await withTaskGroup(of: (String, [ScannedItem]).self) { group in
            for (label, work) in stages {
                group.addTask {
                    let items = work()
                    return (label, items)
                }
            }

            for await (label, items) in group {
                allItems.append(contentsOf: items)
                completed += 1
                discoveredBytes += items.filter { !$0.isVirtual }.reduce(0) { $0 + $1.sizeBytes }
                onProgress?(
                    ScanProgress(
                        completedSteps: completed,
                        totalSteps: totalSteps,
                        currentStage: L10n.f("scan.stage.completed_prefix", lang: lang, label),
                        discoveredBytes: discoveredBytes
                    )
                )
            }
        }

        onProgress?(
            ScanProgress(
                completedSteps: completed,
                totalSteps: totalSteps,
                currentStage: L10n.t("scan.stage.snapshots", lang: lang),
                discoveredBytes: discoveredBytes
            )
        )

        let volumeMetrics = SnapshotInspector.readBootVolumeMetrics()
        let snapshots = config.includeSnapshots ? SnapshotInspector.listLocalSnapshots() : []
        let snapshotItems = buildSnapshotAndPurgeableItems(
            metrics: volumeMetrics,
            snapshots: snapshots,
            language: lang
        )
        allItems.append(contentsOf: snapshotItems)

        allItems.sort { $0.sizeBytes > $1.sizeBytes }

        var categoryTotals: [StorageCategory: Int64] = [:]
        for category in StorageCategory.allCases {
            categoryTotals[category] = 0
        }
        for item in allItems {
            categoryTotals[item.category, default: 0] += item.sizeBytes
        }

        let nonVirtualItems = allItems.filter { !$0.isVirtual }
        let scannedTotal = nonVirtualItems.reduce(0) { $0 + $1.sizeBytes }
        let safeBytes = nonVirtualItems.filter { $0.safetyLevel == .safe }.reduce(0) { $0 + $1.sizeBytes }
        let cautionBytes = nonVirtualItems.filter { $0.safetyLevel == .caution }.reduce(0) { $0 + $1.sizeBytes }
        let inspectBytes = nonVirtualItems.filter { $0.safetyLevel == .inspectOnly }.reduce(0) { $0 + $1.sizeBytes }
        let totalDenied = nonVirtualItems.reduce(0) { $0 + $1.accessDeniedCount }

        let hasFDA = config.includeSystemLocations
            ? FullDiskAccessChecker.hasFullDiskAccess(homeDirectory: home)
            : true

        let overview = DiskOverview(
            volumeName: volumeMetrics.volumeName,
            totalCapacityBytes: volumeMetrics.totalCapacityBytes,
            availableBytes: volumeMetrics.availableBytes,
            importantAvailableBytes: volumeMetrics.importantAvailableBytes,
            purgeableBytes: volumeMetrics.purgeableBytes,
            physicalUsedBytes: max(0, volumeMetrics.totalCapacityBytes - volumeMetrics.availableBytes),
            effectiveUsedBytes: max(0, volumeMetrics.totalCapacityBytes - volumeMetrics.importantAvailableBytes),
            scannedSystemDataBytes: scannedTotal,
            safeCleanableBytes: safeBytes,
            cautionCleanableBytes: cautionBytes,
            inspectOnlyBytes: inspectBytes,
            hasFullDiskAccess: hasFDA,
            localSnapshotCount: snapshots.count,
            accessDeniedTotalCount: totalDenied,
            scannedAt: Date()
        )

        onProgress?(
            ScanProgress(
                completedSteps: totalSteps,
                totalSteps: totalSteps,
                currentStage: L10n.t("scan.stage.done", lang: lang),
                discoveredBytes: scannedTotal
            )
        )

        return ScanResult(
            overview: overview,
            items: allItems,
            categoryTotals: categoryTotals,
            localSnapshots: snapshots
        )
    }

    /// Re-localizes all items in an existing `ScanResult` instantaneously in-memory (zero disk re-scanning!)
    /// when the user switches the display language inside ClearLens.
    public func relocalize(result: ScanResult, to language: AppLanguage) -> ScanResult {
        let lang = language.resolved()
        let resolver = AppMetadataResolver(scanInstalledApps: config.scanInstalledApps)
        let home = config.homeDirectory
        let userLibrary = home.appendingPathComponent("Library")
        let containersPrefix = SafetyGuard.normalizePath(userLibrary.appendingPathComponent("Containers").path) + "/"
        let backupRoot = SafetyGuard.normalizePath(userLibrary.appendingPathComponent("Application Support/MobileSync/Backup").path)
        let attachmentsPath = SafetyGuard.normalizePath(userLibrary.appendingPathComponent("Messages/Attachments").path)
        let mailPath = SafetyGuard.normalizePath(userLibrary.appendingPathComponent("Mail").path)
        let savedStatePath = SafetyGuard.normalizePath(userLibrary.appendingPathComponent("Saved Application State").path)

        let cliByPath: [String: CLITargetSpec] = Dictionary(
            uniqueKeysWithValues: Self.cliTargets.map { spec in
                (SafetyGuard.normalizePath(home.appendingPathComponent(spec.relativePath).path), spec)
            }
        )
        let sysByPath: [String: SystemTargetSpec] = Dictionary(
            uniqueKeysWithValues: systemTargets().map { spec in
                (SafetyGuard.normalizePath(spec.url.path), spec)
            }
        )

        let updatedItems: [ScannedItem] = result.items.map { item in
            // 1. Virtual items
            if item.id == "virtual://apfs-purgeable" {
                return buildPurgeableItem(purgeableBytes: item.sizeBytes, language: lang)
            }
            if item.id == "virtual://tm-local-snapshots" {
                return buildSnapshotsItem(snapshots: result.localSnapshots, language: lang)
            }

            guard let url = item.url else { return item }
            let normalized = SafetyGuard.normalizePath(url.path)

            // 2. CLI developer targets
            if let cli = cliByPath[normalized] {
                return ScannedItem(
                    id: item.id,
                    name: L10n.t("\(cli.keyPrefix).title", lang: lang),
                    subtitle: item.subtitle,
                    url: url,
                    appBundleURL: item.appBundleURL,
                    category: item.category,
                    sizeBytes: item.sizeBytes,
                    fileCount: item.fileCount,
                    lastModified: item.lastModified,
                    safetyLevel: item.safetyLevel,
                    explanation: L10n.t("\(cli.keyPrefix).exp", lang: lang),
                    whySystemData: StorageCategory.developerCaches.whyInSystemData(in: lang),
                    removalImpact: L10n.t("\(cli.keyPrefix).impact", lang: lang),
                    isAppInstalled: item.isAppInstalled,
                    isVirtual: false,
                    accessDeniedCount: item.accessDeniedCount,
                    manualGuidance: item.manualGuidance
                )
            }

            // 3. System shared targets
            if let sys = sysByPath[normalized] {
                return ScannedItem(
                    id: item.id,
                    name: L10n.t("\(sys.keyPrefix).name", lang: lang),
                    subtitle: item.subtitle,
                    url: url,
                    appBundleURL: item.appBundleURL,
                    category: item.category,
                    sizeBytes: item.sizeBytes,
                    fileCount: item.fileCount,
                    lastModified: item.lastModified,
                    safetyLevel: .inspectOnly,
                    explanation: L10n.t("\(sys.keyPrefix).exp", lang: lang),
                    whySystemData: StorageCategory.systemAndShared.whyInSystemData(in: lang),
                    removalImpact: L10n.t("sys.shared.impact", lang: lang),
                    isAppInstalled: item.isAppInstalled,
                    isVirtual: false,
                    accessDeniedCount: item.accessDeniedCount,
                    manualGuidance: L10n.t("\(sys.keyPrefix).guidance", lang: lang)
                )
            }

            // 4. Special Mail / Messages / MobileSync / Saved State paths
            if normalized == mailPath {
                return ScannedItem(
                    id: item.id,
                    name: L10n.t("mail.name", lang: lang),
                    subtitle: item.subtitle,
                    url: url,
                    category: .messagesMailBackups,
                    sizeBytes: item.sizeBytes,
                    fileCount: item.fileCount,
                    lastModified: item.lastModified,
                    safetyLevel: .inspectOnly,
                    explanation: L10n.t("mail.exp", lang: lang),
                    whySystemData: L10n.t("mail.why", lang: lang),
                    removalImpact: L10n.t("mail.impact", lang: lang),
                    accessDeniedCount: item.accessDeniedCount,
                    manualGuidance: L10n.t("mail.guidance", lang: lang)
                )
            }
            if normalized == backupRoot {
                return ScannedItem(
                    id: item.id,
                    name: L10n.t("ios.backup.locked_name", lang: lang),
                    subtitle: item.subtitle,
                    url: url,
                    category: .messagesMailBackups,
                    sizeBytes: item.sizeBytes,
                    fileCount: item.fileCount,
                    lastModified: item.lastModified,
                    safetyLevel: .inspectOnly,
                    explanation: L10n.t("ios.backup.locked_exp", lang: lang),
                    whySystemData: StorageCategory.messagesMailBackups.whyInSystemData(in: lang),
                    removalImpact: L10n.t("ios.backup.locked_impact", lang: lang),
                    accessDeniedCount: item.accessDeniedCount
                )
            }
            if normalized.hasPrefix(backupRoot + "/") {
                let deviceLabel = Self.readIOSBackupLabel(at: url, language: lang)
                let profile = resolver.knownProfile(forFolderName: "MobileSync", category: .messagesMailBackups, language: lang)
                return ScannedItem(
                    id: item.id,
                    name: deviceLabel ?? L10n.f("ios.backup.fallback_name", lang: lang, String(url.lastPathComponent.prefix(8))),
                    subtitle: item.subtitle,
                    url: url,
                    category: .messagesMailBackups,
                    sizeBytes: item.sizeBytes,
                    fileCount: item.fileCount,
                    lastModified: item.lastModified,
                    safetyLevel: item.safetyLevel,
                    explanation: profile?.explanation ?? L10n.t("known.mobilesync.exp", lang: lang),
                    whySystemData: StorageCategory.messagesMailBackups.whyInSystemData(in: lang),
                    removalImpact: profile?.removalImpact ?? L10n.t("known.mobilesync.impact", lang: lang),
                    accessDeniedCount: item.accessDeniedCount
                )
            }
            if normalized == attachmentsPath {
                let profile = resolver.knownProfile(forFolderName: "Attachments", category: .messagesMailBackups, language: lang)
                return ScannedItem(
                    id: item.id,
                    name: profile?.displayName ?? L10n.t("known.messages_att.name", lang: lang),
                    subtitle: item.subtitle,
                    url: url,
                    category: .messagesMailBackups,
                    sizeBytes: item.sizeBytes,
                    fileCount: item.fileCount,
                    lastModified: item.lastModified,
                    safetyLevel: item.safetyLevel,
                    explanation: profile?.explanation ?? L10n.t("known.messages_att.exp", lang: lang),
                    whySystemData: StorageCategory.messagesMailBackups.whyInSystemData(in: lang),
                    removalImpact: profile?.removalImpact ?? L10n.t("known.messages_att.impact", lang: lang),
                    accessDeniedCount: item.accessDeniedCount
                )
            }
            if normalized == savedStatePath {
                let profile = resolver.knownProfile(forFolderName: "Saved Application State", category: .messagesMailBackups, language: lang)
                return ScannedItem(
                    id: item.id,
                    name: profile?.displayName ?? L10n.t("known.savedstate.name", lang: lang),
                    subtitle: item.subtitle,
                    url: url,
                    category: .messagesMailBackups,
                    sizeBytes: item.sizeBytes,
                    fileCount: item.fileCount,
                    lastModified: item.lastModified,
                    safetyLevel: item.safetyLevel,
                    explanation: profile?.explanation ?? L10n.t("known.savedstate.exp", lang: lang),
                    whySystemData: StorageCategory.messagesMailBackups.whyInSystemData(in: lang),
                    removalImpact: profile?.removalImpact ?? L10n.t("known.savedstate.impact", lang: lang),
                    accessDeniedCount: item.accessDeniedCount
                )
            }

            // 5. Standard resolved items (Caches, Developer, App Support, Containers, Logs)
            let isContainerChild = normalized.hasPrefix(containersPrefix)
            let measured = DirectorySizeResult(
                sizeBytes: item.sizeBytes,
                fileCount: item.fileCount,
                latestModificationDate: item.lastModified,
                accessDeniedCount: item.accessDeniedCount
            )
            return buildItem(
                for: url,
                measured: measured,
                category: item.category,
                resolver: resolver,
                readContainerMetadata: isContainerChild,
                language: lang
            )
        }

        return ScanResult(
            overview: result.overview,
            items: updatedItems,
            categoryTotals: result.categoryTotals,
            localSnapshots: result.localSnapshots
        )
    }

    /// Inspects direct children of a scanned item's directory so the user can see what's inside.
    public func inspectSubfolders(of url: URL, limit: Int = 60) async -> [SubfolderEntry] {
        await Task.detached(priority: .userInitiated) {
            DirectorySizer.inspectDirectChildren(of: url, limit: limit)
        }.value
    }

    // MARK: - Category Scanners

    private func scanAppCaches(
        userLibrary: URL,
        devCacheNames: Set<String>,
        resolver: AppMetadataResolver,
        language: AppLanguage
    ) -> [ScannedItem] {
        let cachesDir = userLibrary.appendingPathComponent("Caches")
        return scanChildren(
            of: cachesDir,
            category: .appCaches,
            excludingNames: devCacheNames,
            resolver: resolver,
            language: language
        )
    }

    private func scanDeveloperCaches(
        home: URL,
        userLibrary: URL,
        devCacheNames: Set<String>,
        resolver: AppMetadataResolver,
        language: AppLanguage
    ) -> [ScannedItem] {
        var results: [ScannedItem] = []
        let fm = FileManager.default

        let cachesDir = userLibrary.appendingPathComponent("Caches")
        for name in devCacheNames {
            let url = cachesDir.appendingPathComponent(name)
            guard fm.fileExists(atPath: url.path) else { continue }
            if let item = measureAndBuildItem(for: url, category: .developerCaches, resolver: resolver, language: language) {
                results.append(item)
            }
        }

        let xcodeDir = userLibrary.appendingPathComponent("Developer/Xcode")
        if fm.fileExists(atPath: xcodeDir.path) {
            results.append(contentsOf: scanChildren(of: xcodeDir, category: .developerCaches, resolver: resolver, language: language))
        }

        let simDir = userLibrary.appendingPathComponent("Developer/CoreSimulator")
        if fm.fileExists(atPath: simDir.path) {
            if let item = measureAndBuildItem(for: simDir, category: .developerCaches, resolver: resolver, language: language) {
                results.append(item)
            }
        }

        let devDir = userLibrary.appendingPathComponent("Developer")
        if fm.fileExists(atPath: devDir.path) {
            results.append(
                contentsOf: scanChildren(
                    of: devDir,
                    category: .developerCaches,
                    excludingNames: ["Xcode", "CoreSimulator"],
                    resolver: resolver,
                    language: language
                )
            )
        }

        let dockerContainer = userLibrary.appendingPathComponent("Containers/com.docker.docker")
        if fm.fileExists(atPath: dockerContainer.path) {
            if let item = measureAndBuildItem(for: dockerContainer, category: .developerCaches, resolver: resolver, language: language) {
                results.append(item)
            }
        }

        for target in Self.cliTargets {
            let url = home.appendingPathComponent(target.relativePath)
            guard fm.fileExists(atPath: url.path) else { continue }
            let measured = DirectorySizer.measure(url: url)
            guard measured.sizeBytes >= config.minimumItemSizeBytes else { continue }
            let finalSafety: SafetyLevel = safetyGuard.isProtectedPath(url) ? .inspectOnly : target.safety
            results.append(
                ScannedItem(
                    id: url.path,
                    name: L10n.t("\(target.keyPrefix).title", lang: language),
                    subtitle: "~/" + target.relativePath,
                    url: url,
                    appBundleURL: nil,
                    category: .developerCaches,
                    sizeBytes: measured.sizeBytes,
                    fileCount: measured.fileCount,
                    lastModified: measured.latestModificationDate,
                    safetyLevel: finalSafety,
                    explanation: L10n.t("\(target.keyPrefix).exp", lang: language),
                    whySystemData: StorageCategory.developerCaches.whyInSystemData(in: language),
                    removalImpact: L10n.t("\(target.keyPrefix).impact", lang: language),
                    isAppInstalled: nil,
                    isVirtual: false,
                    accessDeniedCount: measured.accessDeniedCount
                )
            )
        }

        return results
    }

    private func scanApplicationSupport(
        userLibrary: URL,
        excludedNames: Set<String>,
        resolver: AppMetadataResolver,
        language: AppLanguage
    ) -> [ScannedItem] {
        let dir = userLibrary.appendingPathComponent("Application Support")
        return scanChildren(
            of: dir,
            category: .applicationSupport,
            excludingNames: excludedNames,
            resolver: resolver,
            language: language
        )
    }

    private func scanContainers(
        userLibrary: URL,
        excludedNames: Set<String>,
        resolver: AppMetadataResolver,
        language: AppLanguage
    ) -> [ScannedItem] {
        var results: [ScannedItem] = []
        let containersDir = userLibrary.appendingPathComponent("Containers")
        results.append(
            contentsOf: scanChildren(
                of: containersDir,
                category: .appContainers,
                excludingNames: excludedNames,
                resolver: resolver,
                readContainerMetadata: true,
                language: language
            )
        )

        let groupContainersDir = userLibrary.appendingPathComponent("Group Containers")
        results.append(
            contentsOf: scanChildren(
                of: groupContainersDir,
                category: .appContainers,
                excludingNames: [],
                resolver: resolver,
                readContainerMetadata: false,
                language: language
            )
        )
        return results
    }

    private func scanLogsAndDiagnostics(
        userLibrary: URL,
        resolver: AppMetadataResolver,
        language: AppLanguage
    ) -> [ScannedItem] {
        var results: [ScannedItem] = []
        let logsDir = userLibrary.appendingPathComponent("Logs")
        results.append(contentsOf: scanChildren(of: logsDir, category: .logsAndDiagnostics, resolver: resolver, language: language))

        let diagDir = userLibrary.appendingPathComponent("DiagnosticReports")
        if FileManager.default.fileExists(atPath: diagDir.path) {
            if let item = measureAndBuildItem(for: diagDir, category: .logsAndDiagnostics, resolver: resolver, language: language) {
                results.append(item)
            }
        }
        return results
    }

    private func scanMessagesMailAndBackups(
        userLibrary: URL,
        resolver: AppMetadataResolver,
        language: AppLanguage
    ) -> [ScannedItem] {
        var results: [ScannedItem] = []
        let fm = FileManager.default

        let mobileSyncBackup = userLibrary.appendingPathComponent("Application Support/MobileSync/Backup")
        if fm.fileExists(atPath: mobileSyncBackup.path) {
            if let backupFolders = try? fm.contentsOfDirectory(
                at: mobileSyncBackup,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ), !backupFolders.isEmpty {
                for backupFolder in backupFolders {
                    let measured = DirectorySizer.measure(url: backupFolder)
                    guard measured.sizeBytes >= config.minimumItemSizeBytes || measured.accessDeniedCount > 0 else { continue }
                    let deviceLabel = Self.readIOSBackupLabel(at: backupFolder, language: language)
                    let profile = resolver.knownProfile(forFolderName: "MobileSync", category: .messagesMailBackups, language: language)
                    results.append(
                        ScannedItem(
                            id: backupFolder.path,
                            name: deviceLabel ?? L10n.f("ios.backup.fallback_name", lang: language, String(backupFolder.lastPathComponent.prefix(8))),
                            subtitle: backupFolder.lastPathComponent,
                            url: backupFolder,
                            category: .messagesMailBackups,
                            sizeBytes: measured.sizeBytes,
                            fileCount: measured.fileCount,
                            lastModified: measured.latestModificationDate,
                            safetyLevel: safetyGuard.isProtectedPath(backupFolder) ? .inspectOnly : .caution,
                            explanation: profile?.explanation ?? L10n.t("known.mobilesync.exp", lang: language),
                            whySystemData: StorageCategory.messagesMailBackups.whyInSystemData(in: language),
                            removalImpact: profile?.removalImpact ?? L10n.t("known.mobilesync.impact", lang: language),
                            accessDeniedCount: measured.accessDeniedCount
                        )
                    )
                }
            } else {
                let measured = DirectorySizer.measure(url: mobileSyncBackup)
                if measured.accessDeniedCount > 0 {
                    results.append(
                        ScannedItem(
                            id: mobileSyncBackup.path,
                            name: L10n.t("ios.backup.locked_name", lang: language),
                            subtitle: "~/Library/Application Support/MobileSync/Backup",
                            url: mobileSyncBackup,
                            category: .messagesMailBackups,
                            sizeBytes: measured.sizeBytes,
                            fileCount: measured.fileCount,
                            lastModified: measured.latestModificationDate,
                            safetyLevel: .inspectOnly,
                            explanation: L10n.t("ios.backup.locked_exp", lang: language),
                            whySystemData: StorageCategory.messagesMailBackups.whyInSystemData(in: language),
                            removalImpact: L10n.t("ios.backup.locked_impact", lang: language),
                            accessDeniedCount: measured.accessDeniedCount
                        )
                    )
                }
            }
        }

        let msgAttachments = userLibrary.appendingPathComponent("Messages/Attachments")
        if fm.fileExists(atPath: msgAttachments.path) {
            let measured = DirectorySizer.measure(url: msgAttachments)
            if measured.sizeBytes >= config.minimumItemSizeBytes || measured.accessDeniedCount > 0 {
                let profile = resolver.knownProfile(forFolderName: "Attachments", category: .messagesMailBackups, language: language)
                results.append(
                    ScannedItem(
                        id: msgAttachments.path,
                        name: profile?.displayName ?? L10n.t("known.messages_att.name", lang: language),
                        subtitle: "~/Library/Messages/Attachments",
                        url: msgAttachments,
                        category: .messagesMailBackups,
                        sizeBytes: measured.sizeBytes,
                        fileCount: measured.fileCount,
                        lastModified: measured.latestModificationDate,
                        safetyLevel: .caution,
                        explanation: profile?.explanation ?? L10n.t("known.messages_att.exp", lang: language),
                        whySystemData: StorageCategory.messagesMailBackups.whyInSystemData(in: language),
                        removalImpact: profile?.removalImpact ?? L10n.t("known.messages_att.impact", lang: language),
                        accessDeniedCount: measured.accessDeniedCount
                    )
                )
            }
        }

        let mailDir = userLibrary.appendingPathComponent("Mail")
        if fm.fileExists(atPath: mailDir.path) {
            let measured = DirectorySizer.measure(url: mailDir)
            if measured.sizeBytes >= config.minimumItemSizeBytes || measured.accessDeniedCount > 0 {
                results.append(
                    ScannedItem(
                        id: mailDir.path,
                        name: L10n.t("mail.name", lang: language),
                        subtitle: "~/Library/Mail",
                        url: mailDir,
                        category: .messagesMailBackups,
                        sizeBytes: measured.sizeBytes,
                        fileCount: measured.fileCount,
                        lastModified: measured.latestModificationDate,
                        safetyLevel: .inspectOnly,
                        explanation: L10n.t("mail.exp", lang: language),
                        whySystemData: L10n.t("mail.why", lang: language),
                        removalImpact: L10n.t("mail.impact", lang: language),
                        accessDeniedCount: measured.accessDeniedCount,
                        manualGuidance: L10n.t("mail.guidance", lang: language)
                    )
                )
            }
        }

        let savedState = userLibrary.appendingPathComponent("Saved Application State")
        if fm.fileExists(atPath: savedState.path) {
            let measured = DirectorySizer.measure(url: savedState)
            if measured.sizeBytes >= config.minimumItemSizeBytes {
                let profile = resolver.knownProfile(forFolderName: "Saved Application State", category: .messagesMailBackups, language: language)
                results.append(
                    ScannedItem(
                        id: savedState.path,
                        name: profile?.displayName ?? L10n.t("known.savedstate.name", lang: language),
                        subtitle: "~/Library/Saved Application State",
                        url: savedState,
                        category: .messagesMailBackups,
                        sizeBytes: measured.sizeBytes,
                        fileCount: measured.fileCount,
                        lastModified: measured.latestModificationDate,
                        safetyLevel: .safe,
                        explanation: profile?.explanation ?? L10n.t("known.savedstate.exp", lang: language),
                        whySystemData: StorageCategory.messagesMailBackups.whyInSystemData(in: language),
                        removalImpact: profile?.removalImpact ?? L10n.t("known.savedstate.impact", lang: language),
                        accessDeniedCount: measured.accessDeniedCount
                    )
                )
            }
        }

        return results
    }

    private func systemTargets() -> [SystemTargetSpec] {
        let sysLib = config.systemLibraryDirectory
        return [
            SystemTargetSpec(url: sysLib.appendingPathComponent("Caches"), keyPrefix: "sys.caches"),
            SystemTargetSpec(url: sysLib.appendingPathComponent("Logs"), keyPrefix: "sys.logs"),
            SystemTargetSpec(url: sysLib.appendingPathComponent("Updates"), keyPrefix: "sys.updates"),
            SystemTargetSpec(url: sysLib.appendingPathComponent("Application Support"), keyPrefix: "sys.appsupport"),
            SystemTargetSpec(url: URL(fileURLWithPath: "/private/var/folders"), keyPrefix: "sys.varfolders")
        ]
    }

    private func scanSystemAndShared(language: AppLanguage) -> [ScannedItem] {
        var results: [ScannedItem] = []
        let fm = FileManager.default

        for target in systemTargets() {
            guard fm.fileExists(atPath: target.url.path) else { continue }
            let measured = DirectorySizer.measure(url: target.url)
            guard measured.sizeBytes >= config.minimumItemSizeBytes || measured.accessDeniedCount > 0 else { continue }
            results.append(
                ScannedItem(
                    id: target.url.path,
                    name: L10n.t("\(target.keyPrefix).name", lang: language),
                    subtitle: target.url.path,
                    url: target.url,
                    category: .systemAndShared,
                    sizeBytes: measured.sizeBytes,
                    fileCount: measured.fileCount,
                    lastModified: measured.latestModificationDate,
                    safetyLevel: .inspectOnly,
                    explanation: L10n.t("\(target.keyPrefix).exp", lang: language),
                    whySystemData: StorageCategory.systemAndShared.whyInSystemData(in: language),
                    removalImpact: L10n.t("sys.shared.impact", lang: language),
                    accessDeniedCount: measured.accessDeniedCount,
                    manualGuidance: L10n.t("\(target.keyPrefix).guidance", lang: language)
                )
            )
        }

        return results
    }

    private func buildSnapshotAndPurgeableItems(
        metrics: VolumeMetrics,
        snapshots: [LocalSnapshotInfo],
        language: AppLanguage
    ) -> [ScannedItem] {
        var results: [ScannedItem] = []
        if metrics.purgeableBytes > 0 {
            results.append(buildPurgeableItem(purgeableBytes: metrics.purgeableBytes, language: language))
        }
        if !snapshots.isEmpty {
            results.append(buildSnapshotsItem(snapshots: snapshots, language: language))
        }
        return results
    }

    private func buildPurgeableItem(purgeableBytes: Int64, language: AppLanguage) -> ScannedItem {
        ScannedItem(
            id: "virtual://apfs-purgeable",
            name: L10n.t("virtual.purgeable.name", lang: language),
            subtitle: L10n.t("virtual.purgeable.subtitle", lang: language),
            url: nil,
            category: .snapshotsAndPurgeable,
            sizeBytes: purgeableBytes,
            fileCount: 0,
            lastModified: Date(),
            safetyLevel: .inspectOnly,
            explanation: L10n.t("virtual.purgeable.explanation", lang: language),
            whySystemData: L10n.t("virtual.purgeable.why", lang: language),
            removalImpact: L10n.t("virtual.purgeable.impact", lang: language),
            isVirtual: true,
            manualGuidance: L10n.t("virtual.purgeable.guidance", lang: language)
        )
    }

    private func buildSnapshotsItem(snapshots: [LocalSnapshotInfo], language: AppLanguage) -> ScannedItem {
        let separator = (language.resolved() == .en || language.resolved() == .ko) ? ", " : "、"
        let previewDates = snapshots.prefix(4).map(\.formattedDate).joined(separator: separator)
        let suffix = snapshots.count > 4
            ? L10n.f("virtual.snapshots.extra", lang: language, Int64(snapshots.count))
            : L10n.f("virtual.snapshots.total_suffix", lang: language, Int64(snapshots.count))
        return ScannedItem(
            id: "virtual://tm-local-snapshots",
            name: L10n.f("virtual.snapshots.name", lang: language, Int64(snapshots.count)),
            subtitle: previewDates + suffix,
            url: nil,
            category: .snapshotsAndPurgeable,
            sizeBytes: 0,
            fileCount: snapshots.count,
            lastModified: Date(),
            safetyLevel: .inspectOnly,
            explanation: L10n.t("virtual.snapshots.explanation", lang: language),
            whySystemData: L10n.t("virtual.snapshots.why", lang: language),
            removalImpact: L10n.t("virtual.snapshots.impact", lang: language),
            isVirtual: true,
            manualGuidance: L10n.t("virtual.snapshots.guidance", lang: language)
        )
    }

    // MARK: - Child Scanner Helpers

    private func scanChildren(
        of directory: URL,
        category: StorageCategory,
        excludingNames: Set<String> = [],
        resolver: AppMetadataResolver,
        readContainerMetadata: Bool = false,
        language: AppLanguage
    ) -> [ScannedItem] {
        let fm = FileManager.default
        guard let children = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isSymbolicLinkKey],
            options: []
        ) else {
            return []
        }

        var items: [ScannedItem] = []
        for child in children {
            if Task.isCancelled { break }
            let name = child.lastPathComponent
            if name == ".DS_Store" || excludingNames.contains(name) {
                continue
            }
            let values = try? child.resourceValues(forKeys: [.isSymbolicLinkKey])
            if values?.isSymbolicLink == true {
                continue
            }

            if let item = measureAndBuildItem(
                for: child,
                category: category,
                resolver: resolver,
                readContainerMetadata: readContainerMetadata,
                language: language
            ) {
                items.append(item)
            }
        }
        return items
    }

    private func measureAndBuildItem(
        for url: URL,
        category: StorageCategory,
        resolver: AppMetadataResolver,
        readContainerMetadata: Bool = false,
        language: AppLanguage
    ) -> ScannedItem? {
        let measured = DirectorySizer.measure(url: url)
        guard measured.sizeBytes >= config.minimumItemSizeBytes else {
            return nil
        }
        return buildItem(
            for: url,
            measured: measured,
            category: category,
            resolver: resolver,
            readContainerMetadata: readContainerMetadata,
            language: language
        )
    }

    private func buildItem(
        for url: URL,
        measured: DirectorySizeResult,
        category: StorageCategory,
        resolver: AppMetadataResolver,
        readContainerMetadata: Bool,
        language: AppLanguage
    ) -> ScannedItem {
        let folderName = url.lastPathComponent
        let containerBundleID = readContainerMetadata ? resolver.readContainerBundleIdentifier(at: url) : nil
        let effectiveIdentifier = containerBundleID ?? folderName
        let resolvedApp = resolver.matchInstalledApp(folderName: folderName, containerBundleID: containerBundleID)
        let isProtected = safetyGuard.isProtectedPath(url)

        let profile: KnownLocationProfile
        if let known = resolver.knownProfile(forFolderName: effectiveIdentifier, category: category, language: language)
            ?? resolver.knownProfile(forFolderName: folderName, category: category, language: language) {
            if isProtected && known.safetyLevel != .inspectOnly {
                profile = KnownLocationProfile(
                    displayName: known.displayName,
                    safetyLevel: .inspectOnly,
                    explanation: known.explanation,
                    whySystemData: known.whySystemData,
                    removalImpact: L10n.t("known.protected_override_impact", lang: language),
                    manualGuidance: known.manualGuidance
                )
            } else {
                profile = known
            }
        } else {
            profile = resolver.genericProfile(
                folderName: effectiveIdentifier,
                resolvedApp: resolvedApp,
                category: category,
                isProtected: isProtected,
                language: language
            )
        }

        let isInstalledFlag: Bool?
        switch category {
        case .appCaches, .applicationSupport, .appContainers:
            if effectiveIdentifier.lowercased().hasPrefix("com.apple.") || effectiveIdentifier.lowercased().hasPrefix("group.com.apple.") {
                isInstalledFlag = true
            } else if resolvedApp != nil {
                isInstalledFlag = true
            } else {
                isInstalledFlag = false
            }
        default:
            isInstalledFlag = resolvedApp != nil ? true : nil
        }

        let subtitle: String?
        if profile.displayName.lowercased() != effectiveIdentifier.lowercased() {
            subtitle = effectiveIdentifier
        } else if folderName != effectiveIdentifier {
            subtitle = folderName
        } else {
            subtitle = nil
        }

        return ScannedItem(
            id: url.path,
            name: profile.displayName,
            subtitle: subtitle,
            url: url,
            appBundleURL: resolvedApp?.appURL,
            category: category,
            sizeBytes: measured.sizeBytes,
            fileCount: measured.fileCount,
            lastModified: measured.latestModificationDate,
            safetyLevel: profile.safetyLevel,
            explanation: profile.explanation,
            whySystemData: profile.whySystemData,
            removalImpact: profile.removalImpact,
            isAppInstalled: isInstalledFlag,
            isVirtual: false,
            accessDeniedCount: measured.accessDeniedCount,
            manualGuidance: profile.manualGuidance
        )
    }

    private static func readIOSBackupLabel(at backupFolder: URL, language: AppLanguage) -> String? {
        let infoPlist = backupFolder.appendingPathComponent("Info.plist")
        guard let data = try? Data(contentsOf: infoPlist),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return nil
        }
        let deviceName = dict["Device Name"] as? String ?? L10n.t("ios.backup.default_device", lang: language)
        let version = dict["Product Version"] as? String
        if let version, !version.isEmpty {
            return L10n.f("ios.backup.device_with_version", lang: language, deviceName, version)
        }
        return L10n.f("ios.backup.device_only", lang: language, deviceName)
    }
}
