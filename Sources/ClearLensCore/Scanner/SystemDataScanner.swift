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
        minimumItemSizeBytes: Int64 = 1_000_000, // 1 MB keeps results crisp and focused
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

/// Core orchestrator that dissects macOS "系統資料 / 其他" into clear, non-overlapping categories
/// with human-readable explanations and safety ratings.
public final class SystemDataScanner: Sendable {
    private let config: ScannerConfiguration
    private let safetyGuard: SafetyGuard

    public init(configuration: ScannerConfiguration = ScannerConfiguration()) {
        self.config = configuration
        self.safetyGuard = SafetyGuard(homeDirectory: configuration.homeDirectory)
    }

    public func scan(
        onProgress: (@Sendable (ScanProgress) -> Void)? = nil
    ) async -> ScanResult {
        let resolver = AppMetadataResolver(scanInstalledApps: config.scanInstalledApps)
        let home = config.homeDirectory
        let userLibrary = home.appendingPathComponent("Library")

        // Canonical exclusions prevent double-counting overlapping subtrees across categories.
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

        let appSupportExcludedChildren: Set<String> = [
            "MobileSync" // Counted under Messages, Mail & Backups
        ]

        let containerExcludedChildren: Set<String> = [
            "com.docker.docker" // Counted under Developer & Tool Caches
        ]

        let stages: [(String, @Sendable () -> [ScannedItem])] = [
            ("掃描應用程式快取 (~/Library/Caches)", {
                self.scanAppCaches(
                    userLibrary: userLibrary,
                    devCacheNames: devCacheNamesInUserCaches,
                    resolver: resolver
                )
            }),
            ("掃描開發者與工具快取 (Xcode / Docker / 套件快取)", {
                self.scanDeveloperCaches(
                    home: home,
                    userLibrary: userLibrary,
                    devCacheNames: devCacheNamesInUserCaches,
                    resolver: resolver
                )
            }),
            ("掃描應用程式支援資料 (Application Support)", {
                self.scanApplicationSupport(
                    userLibrary: userLibrary,
                    excludedNames: appSupportExcludedChildren,
                    resolver: resolver
                )
            }),
            ("解析 App 沙盒與群組容器 (Containers)", {
                self.scanContainers(
                    userLibrary: userLibrary,
                    excludedNames: containerExcludedChildren,
                    resolver: resolver
                )
            }),
            ("掃描日誌與診斷報告 (Logs & Diagnostics)", {
                self.scanLogsAndDiagnostics(
                    userLibrary: userLibrary,
                    resolver: resolver
                )
            }),
            ("掃描郵件、訊息附件與裝置備份", {
                self.scanMessagesMailAndBackups(
                    userLibrary: userLibrary,
                    resolver: resolver
                )
            }),
            ("透視系統共享空間 (/Library 與系統暫存)", {
                self.config.includeSystemLocations
                    ? self.scanSystemAndShared(resolver: resolver)
                    : []
            })
        ]

        let totalSteps = stages.count + 1
        var allItems: [ScannedItem] = []
        var completed = 0
        var discoveredBytes: Int64 = 0

        onProgress?(ScanProgress(completedSteps: 0, totalSteps: totalSteps, currentStage: "準備掃描「系統資料 / 其他」…", discoveredBytes: 0))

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
                        currentStage: "已完成：\(label)",
                        discoveredBytes: discoveredBytes
                    )
                )
            }
        }

        // Snapshot & APFS volume overview stage
        onProgress?(
            ScanProgress(
                completedSteps: completed,
                totalSteps: totalSteps,
                currentStage: "讀取 APFS 磁碟狀態與 Time Machine 本機快照…",
                discoveredBytes: discoveredBytes
            )
        )

        let volumeMetrics = SnapshotInspector.readBootVolumeMetrics()
        let snapshots = config.includeSnapshots ? SnapshotInspector.listLocalSnapshots() : []
        let snapshotItems = buildSnapshotAndPurgeableItems(metrics: volumeMetrics, snapshots: snapshots)
        allItems.append(contentsOf: snapshotItems)

        // Sort globally by descending size
        allItems.sort { $0.sizeBytes > $1.sizeBytes }

        // Compute category totals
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
                currentStage: "掃描完成",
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
        resolver: AppMetadataResolver
    ) -> [ScannedItem] {
        let cachesDir = userLibrary.appendingPathComponent("Caches")
        return scanChildren(
            of: cachesDir,
            category: .appCaches,
            excludingNames: devCacheNames,
            resolver: resolver
        )
    }

    private func scanDeveloperCaches(
        home: URL,
        userLibrary: URL,
        devCacheNames: Set<String>,
        resolver: AppMetadataResolver
    ) -> [ScannedItem] {
        var results: [ScannedItem] = []
        let fm = FileManager.default

        // 1. Developer-related folders inside ~/Library/Caches
        let cachesDir = userLibrary.appendingPathComponent("Caches")
        for name in devCacheNames {
            let url = cachesDir.appendingPathComponent(name)
            guard fm.fileExists(atPath: url.path) else { continue }
            if let item = buildItem(for: url, category: .developerCaches, resolver: resolver) {
                results.append(item)
            }
        }

        // 2. ~/Library/Developer/Xcode sub-areas (DerivedData, iOS DeviceSupport, Archives, etc.)
        let xcodeDir = userLibrary.appendingPathComponent("Developer/Xcode")
        if fm.fileExists(atPath: xcodeDir.path) {
            results.append(contentsOf: scanChildren(of: xcodeDir, category: .developerCaches, resolver: resolver))
        }

        // 3. ~/Library/Developer/CoreSimulator
        let simDir = userLibrary.appendingPathComponent("Developer/CoreSimulator")
        if fm.fileExists(atPath: simDir.path) {
            if let item = buildItem(for: simDir, category: .developerCaches, resolver: resolver) {
                results.append(item)
            }
        }

        // 4. Other directories directly under ~/Library/Developer (excluding Xcode & CoreSimulator)
        let devDir = userLibrary.appendingPathComponent("Developer")
        if fm.fileExists(atPath: devDir.path) {
            results.append(
                contentsOf: scanChildren(
                    of: devDir,
                    category: .developerCaches,
                    excludingNames: ["Xcode", "CoreSimulator"],
                    resolver: resolver
                )
            )
        }

        // 5. Docker Desktop container (excluded from Containers category so no double count)
        let dockerContainer = userLibrary.appendingPathComponent("Containers/com.docker.docker")
        if fm.fileExists(atPath: dockerContainer.path) {
            if let item = buildItem(for: dockerContainer, category: .developerCaches, resolver: resolver) {
                results.append(item)
            }
        }

        // 6. Common CLI & package manager hidden caches in home directory
        let cliTargets: [(relativePath: String, title: String, safety: SafetyLevel, explanation: String, impact: String)] = [
            (".npm", "npm 套件快取 (~/.npm)", .safe,
             "Node.js npm 安裝套件時留存的本機快取檔案。",
             "安全可清，下次執行 npm install 時會自動重新下載所需套件。"),
            (".pnpm-store", "pnpm 全域套件快取 (~/.pnpm-store)", .safe,
             "pnpm 內容定址套件儲存庫，累積多個舊專案未使用的套件版本。",
             "安全可清，不影響已建立的 node_modules，但再次安裝會重新下載。"),
            (".yarn", "Yarn 快取 (~/.yarn)", .safe,
             "Yarn 套件管理器在本機留存的離線快取與版本檔案。",
             "安全可清，下次安裝依賴時會自動重建。"),
            (".cache", "CLI 與 AI 工具通用快取 (~/.cache)", .safe,
             "集中存放 pip、uv、Hugging Face 模型、Playwright、pre-commit、mypy 等開發工具快取，經常佔用數十 GB。",
             "安全可清（若內含大型本地 AI 模型如 Hugging Face，建議先展開子資料夾確認後再清理）。"),
            (".gradle/caches", "Gradle 建置快取 (~/.gradle/caches)", .safe,
             "Android / Java 專案使用 Gradle 編譯時下載的套件與快取。",
             "安全可清，下次建置專案時 Gradle 會自動重新下載。"),
            (".m2/repository", "Maven 本機套件庫 (~/.m2/repository)", .safe,
             "Maven 下載的所有 Java 依賴套件與舊版本檔案。",
             "安全可清，下次建置時會自動重新下載。"),
            (".cargo/registry", "Rust Cargo 套件快取 (~/.cargo/registry)", .safe,
             "Rust 編譯專案時下載的 crates 原始碼與索引快取。",
             "安全可清，重新編譯時 Cargo 會按需重新抓回。"),
            (".cocoapods", "CocoaPods 快取 (~/.cocoapods)", .safe,
             "iOS/macOS 開發用的 CocoaPods Specs 索引與快取。",
             "安全可清，下次 `pod install` 會重新同步。"),
            (".pub-cache", "Dart / Flutter 套件快取 (~/.pub-cache)", .safe,
             "Flutter 與 Dart 下載的套件原始碼快取。",
             "安全可清，下次 `flutter pub get` 會自動抓回。"),
            ("go/pkg/mod/cache", "Go Module 下載快取 (~/go/pkg/mod/cache)", .safe,
             "Go 語言模組下載壓縮檔快取。",
             "安全可清，下次 `go build` 會按需重新下載。"),
            (".ollama/models", "Ollama 本地 LLM 模型 (~/.ollama/models)", .caution,
             "透過 Ollama 下載的大型語言模型權重檔，單一模型常佔 4–40 GB。",
             "謹慎確認：移至垃圾桶會移除已下載的本地 AI 模型，需重新 `ollama pull` 才能使用。")
        ]

        for target in cliTargets {
            let url = home.appendingPathComponent(target.relativePath)
            guard fm.fileExists(atPath: url.path) else { continue }
            let measured = DirectorySizer.measure(url: url)
            guard measured.sizeBytes >= config.minimumItemSizeBytes else { continue }
            let finalSafety: SafetyLevel = safetyGuard.isProtectedPath(url) ? .inspectOnly : target.safety
            results.append(
                ScannedItem(
                    id: url.path,
                    name: target.title,
                    subtitle: "~/" + target.relativePath,
                    url: url,
                    appBundleURL: nil,
                    category: .developerCaches,
                    sizeBytes: measured.sizeBytes,
                    fileCount: measured.fileCount,
                    lastModified: measured.latestModificationDate,
                    safetyLevel: finalSafety,
                    explanation: target.explanation,
                    whySystemData: StorageCategory.developerCaches.whyInSystemData,
                    removalImpact: target.impact,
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
        resolver: AppMetadataResolver
    ) -> [ScannedItem] {
        let dir = userLibrary.appendingPathComponent("Application Support")
        return scanChildren(
            of: dir,
            category: .applicationSupport,
            excludingNames: excludedNames,
            resolver: resolver
        )
    }

    private func scanContainers(
        userLibrary: URL,
        excludedNames: Set<String>,
        resolver: AppMetadataResolver
    ) -> [ScannedItem] {
        var results: [ScannedItem] = []
        let containersDir = userLibrary.appendingPathComponent("Containers")
        results.append(
            contentsOf: scanChildren(
                of: containersDir,
                category: .appContainers,
                excludingNames: excludedNames,
                resolver: resolver,
                readContainerMetadata: true
            )
        )

        let groupContainersDir = userLibrary.appendingPathComponent("Group Containers")
        results.append(
            contentsOf: scanChildren(
                of: groupContainersDir,
                category: .appContainers,
                excludingNames: [],
                resolver: resolver,
                readContainerMetadata: false
            )
        )
        return results
    }

    private func scanLogsAndDiagnostics(
        userLibrary: URL,
        resolver: AppMetadataResolver
    ) -> [ScannedItem] {
        var results: [ScannedItem] = []
        let logsDir = userLibrary.appendingPathComponent("Logs")
        results.append(contentsOf: scanChildren(of: logsDir, category: .logsAndDiagnostics, resolver: resolver))

        let crashDir = userLibrary.appendingPathComponent("Application Support/CrashReporter")
        // Note: CrashReporter inside Application Support is small normally; if it exists we don't duplicate
        // because Application Support already scans it. Instead check ~/Library/DiagnosticReports if present:
        let diagDir = userLibrary.appendingPathComponent("DiagnosticReports")
        if FileManager.default.fileExists(atPath: diagDir.path) {
            if let item = buildItem(for: diagDir, category: .logsAndDiagnostics, resolver: resolver) {
                results.append(item)
            }
        }
        _ = crashDir
        return results
    }

    private func scanMessagesMailAndBackups(
        userLibrary: URL,
        resolver: AppMetadataResolver
    ) -> [ScannedItem] {
        var results: [ScannedItem] = []
        let fm = FileManager.default

        // 1. iOS / iPadOS Backups (~/Library/Application Support/MobileSync/Backup/<UDID>)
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
                    let deviceLabel = Self.readIOSBackupLabel(at: backupFolder)
                    let profile = resolver.knownProfile(forFolderName: "MobileSync", category: .messagesMailBackups)
                    results.append(
                        ScannedItem(
                            id: backupFolder.path,
                            name: deviceLabel ?? "iPhone / iPad 本機備份 (\(backupFolder.lastPathComponent.prefix(8))…)",
                            subtitle: backupFolder.lastPathComponent,
                            url: backupFolder,
                            category: .messagesMailBackups,
                            sizeBytes: measured.sizeBytes,
                            fileCount: measured.fileCount,
                            lastModified: measured.latestModificationDate,
                            safetyLevel: safetyGuard.isProtectedPath(backupFolder) ? .inspectOnly : .caution,
                            explanation: profile?.explanation ?? "iOS 裝置本機備份檔。",
                            whySystemData: StorageCategory.messagesMailBackups.whyInSystemData,
                            removalImpact: profile?.removalImpact ?? "謹慎確認：會移除對應裝置的本機備份。",
                            accessDeniedCount: measured.accessDeniedCount
                        )
                    )
                }
            } else {
                // Permission denied (no Full Disk Access) — still surface so user knows why it couldn't be read
                let measured = DirectorySizer.measure(url: mobileSyncBackup)
                if measured.accessDeniedCount > 0 {
                    results.append(
                        ScannedItem(
                            id: mobileSyncBackup.path,
                            name: "iPhone / iPad 本機備份（需完整磁碟取用權限）",
                            subtitle: "~/Library/Application Support/MobileSync/Backup",
                            url: mobileSyncBackup,
                            category: .messagesMailBackups,
                            sizeBytes: measured.sizeBytes,
                            fileCount: measured.fileCount,
                            lastModified: measured.latestModificationDate,
                            safetyLevel: .inspectOnly,
                            explanation: "此資料夾受 macOS 隱私權限保護，開啟「完整磁碟取用權限」後即可分析各裝置備份大小。",
                            whySystemData: StorageCategory.messagesMailBackups.whyInSystemData,
                            removalImpact: "需授權後重新掃描才能檢視實際大小與清理。",
                            accessDeniedCount: measured.accessDeniedCount
                        )
                    )
                }
            }
        }

        // 2. Messages Attachments (safe target inside Messages — NEVER touches chat.db!)
        let msgAttachments = userLibrary.appendingPathComponent("Messages/Attachments")
        if fm.fileExists(atPath: msgAttachments.path) {
            let measured = DirectorySizer.measure(url: msgAttachments)
            if measured.sizeBytes >= config.minimumItemSizeBytes || measured.accessDeniedCount > 0 {
                let profile = resolver.knownProfile(forFolderName: "Attachments", category: .messagesMailBackups)
                results.append(
                    ScannedItem(
                        id: msgAttachments.path,
                        name: profile?.displayName ?? "訊息 (Messages) 附件",
                        subtitle: "~/Library/Messages/Attachments",
                        url: msgAttachments,
                        category: .messagesMailBackups,
                        sizeBytes: measured.sizeBytes,
                        fileCount: measured.fileCount,
                        lastModified: measured.latestModificationDate,
                        safetyLevel: .caution,
                        explanation: profile?.explanation ?? "iMessage 照片、影片與檔案附件。",
                        whySystemData: StorageCategory.messagesMailBackups.whyInSystemData,
                        removalImpact: profile?.removalImpact ?? "移至垃圾桶會移除本機附件，但不影響文字對話紀錄。",
                        accessDeniedCount: measured.accessDeniedCount
                    )
                )
            }
        }

        // 3. Mail folder (Inspect Only — protected by SafetyGuard so user can see its size safely!)
        let mailDir = userLibrary.appendingPathComponent("Mail")
        if fm.fileExists(atPath: mailDir.path) {
            let measured = DirectorySizer.measure(url: mailDir)
            if measured.sizeBytes >= config.minimumItemSizeBytes || measured.accessDeniedCount > 0 {
                results.append(
                    ScannedItem(
                        id: mailDir.path,
                        name: "Apple 郵件離線資料與附件 (Mail)",
                        subtitle: "~/Library/Mail",
                        url: mailDir,
                        category: .messagesMailBackups,
                        sizeBytes: measured.sizeBytes,
                        fileCount: measured.fileCount,
                        lastModified: measured.latestModificationDate,
                        safetyLevel: .inspectOnly,
                        explanation: "Apple 內建「郵件」App 下載的信件資料庫與附件檔案。",
                        whySystemData: "郵件附件與索引資料庫有時會佔用大量空間且不易於系統設定中逐一檢視。",
                        removalImpact: "僅供檢視：直接刪除 ~/Library/Mail 會導致本機信件遺失。請在「郵件」App 中刪除大型附件或清除垃圾信件。",
                        accessDeniedCount: measured.accessDeniedCount,
                        manualGuidance: "開啟「郵件」App → 帳號設定 → 停用自動下載所有附件，或清除舊信箱。"
                    )
                )
            }
        }

        // 4. Saved Application State
        let savedState = userLibrary.appendingPathComponent("Saved Application State")
        if fm.fileExists(atPath: savedState.path) {
            let measured = DirectorySizer.measure(url: savedState)
            if measured.sizeBytes >= config.minimumItemSizeBytes {
                let profile = resolver.knownProfile(forFolderName: "Saved Application State", category: .messagesMailBackups)
                results.append(
                    ScannedItem(
                        id: savedState.path,
                        name: profile?.displayName ?? "應用程式視窗還原狀態",
                        subtitle: "~/Library/Saved Application State",
                        url: savedState,
                        category: .messagesMailBackups,
                        sizeBytes: measured.sizeBytes,
                        fileCount: measured.fileCount,
                        lastModified: measured.latestModificationDate,
                        safetyLevel: .safe,
                        explanation: profile?.explanation ?? "記錄 App 關閉時的視窗位置與狀態。",
                        whySystemData: StorageCategory.messagesMailBackups.whyInSystemData,
                        removalImpact: profile?.removalImpact ?? "安全可清，不影響檔案與設定。",
                        accessDeniedCount: measured.accessDeniedCount
                    )
                )
            }
        }

        return results
    }

    private func scanSystemAndShared(resolver: AppMetadataResolver) -> [ScannedItem] {
        var results: [ScannedItem] = []
        let fm = FileManager.default
        let sysLib = config.systemLibraryDirectory

        let targets: [(url: URL, name: String, explanation: String, guidance: String)] = [
            (sysLib.appendingPathComponent("Caches"),
             "系統共用快取 (/Library/Caches)",
             "全機跨使用者共用的系統與第三方驅動快取檔案。",
             "系統層級目錄建議僅供檢視；重開機或進入安全模式時 macOS 會自動清理過期的系統快取。"),
            (sysLib.appendingPathComponent("Logs"),
             "系統層級日誌 (/Library/Logs)",
             "系統服務、安裝程式與診斷報表產生的全域日誌。",
             "多數舊日誌會由 macOS 定期輪替清除；如需手動檢查可點擊「在 Finder 顯示」。"),
            (sysLib.appendingPathComponent("Updates"),
             "macOS 更新下載暫存 (/Library/Updates)",
             "下載中或尚未完成清理的 macOS 與系統元件更新檔。",
             "完成系統更新並重新開機後，macOS 通常會自動清除此目錄。"),
            (sysLib.appendingPathComponent("Application Support"),
             "全機共享軟體資料 (/Library/Application Support)",
             "供全機帳號共用的大型軟體素材庫（例如 GarageBand / Logic 樂器音色庫、Adobe 共用元件、印表機驅動）。",
             "建議點擊「檢視內部空間」找出佔空間的素材庫，並透過對應軟體內建管理員移除。"),
            (URL(fileURLWithPath: "/private/var/folders"),
             "macOS 系統執行期暫存 (/private/var/folders)",
             "macOS 與各 App 執行期間使用的每使用者暫存目錄與 dyld 快取。",
             "切勿手動刪除執行中的暫存檔！重新啟動 Mac 是最安全且能立即回收此區空間的方式。")
        ]

        for target in targets {
            guard fm.fileExists(atPath: target.url.path) else { continue }
            let measured = DirectorySizer.measure(url: target.url)
            guard measured.sizeBytes >= config.minimumItemSizeBytes || measured.accessDeniedCount > 0 else { continue }
            results.append(
                ScannedItem(
                    id: target.url.path,
                    name: target.name,
                    subtitle: target.url.path,
                    url: target.url,
                    category: .systemAndShared,
                    sizeBytes: measured.sizeBytes,
                    fileCount: measured.fileCount,
                    lastModified: measured.latestModificationDate,
                    safetyLevel: .inspectOnly,
                    explanation: target.explanation,
                    whySystemData: StorageCategory.systemAndShared.whyInSystemData,
                    removalImpact: "僅供檢視：系統層級目錄受到嚴格保護，避免手動誤刪導致 App 損毀或系統異常。",
                    accessDeniedCount: measured.accessDeniedCount,
                    manualGuidance: target.guidance
                )
            )
        }

        _ = resolver
        return results
    }

    private func buildSnapshotAndPurgeableItems(
        metrics: VolumeMetrics,
        snapshots: [LocalSnapshotInfo]
    ) -> [ScannedItem] {
        var results: [ScannedItem] = []

        if metrics.purgeableBytes > 0 {
            results.append(
                ScannedItem(
                    id: "virtual://apfs-purgeable",
                    name: "APFS 可清除空間 (Purgeable Space)",
                    subtitle: "由 macOS 動態管理，需求空間時自動回收",
                    url: nil,
                    category: .snapshotsAndPurgeable,
                    sizeBytes: metrics.purgeableBytes,
                    fileCount: 0,
                    lastModified: Date(),
                    safetyLevel: .inspectOnly,
                    explanation: "APFS 標記為「必要時可自動釋放」的空間，包含已同步至 iCloud 的本機副本、舊快取與部分 Time Machine 快照。Finder 會把它計入「可用空間」，但許多工具與系統設定會暫時顯示在「系統資料」中。",
                    whySystemData: "macOS 為了提升速度不會立刻覆寫這些空間，直到硬碟接近滿載或系統需要大量寫入時才會自動釋放。",
                    removalImpact: "僅供檢視：不需要手動強制刪除，當你需要空間時 macOS 會自動回收。",
                    isVirtual: true,
                    manualGuidance: "若需快速回收，可接上 Time Machine 備份硬碟完成一次備份，或重新啟動 Mac。"
                )
            )
        }

        if !snapshots.isEmpty {
            let previewDates = snapshots.prefix(4).map(\.formattedDate).joined(separator: "、")
            let extra = snapshots.count > 4 ? " 等共 \(snapshots.count) 份" : "（共 \(snapshots.count) 份）"
            results.append(
                ScannedItem(
                    id: "virtual://tm-local-snapshots",
                    name: "Time Machine 本機快照（\(snapshots.count) 份）",
                    subtitle: previewDates + extra,
                    url: nil,
                    category: .snapshotsAndPurgeable,
                    sizeBytes: 0, // APFS snapshot delta is accounted inside APFS purgeable/used space
                    fileCount: snapshots.count,
                    lastModified: Date(),
                    safetyLevel: .inspectOnly,
                    explanation: "當你開啟 Time Machine 但未接上外接備份磁碟時，macOS 會在本機 SSD 保留每小時的 APFS 快照，讓你能隨時回復誤刪的檔案。大量刪除或修改大檔後，這些快照會暫時鎖住舊區塊，讓「系統資料」看起來居高不下。",
                    whySystemData: "本機快照屬於 APFS 檔案系統層級元資料，不會出現在任何一般資料夾中，因此全數被 macOS 算進「系統資料」。",
                    removalImpact: "僅供檢視：刪除本機快照需要系統層級指令（`tmutil`），ClearLens 在安全模式下不會自動執行刪除。",
                    isVirtual: true,
                    manualGuidance: "建議接上 Time Machine 外接硬碟完成備份，或於終端機執行 `tmutil thinlocalsnapshots / 10000000000 4` 由系統安全瘦身。"
                )
            )
        }

        return results
    }

    // MARK: - Child Scanner Helpers

    private func scanChildren(
        of directory: URL,
        category: StorageCategory,
        excludingNames: Set<String> = [],
        resolver: AppMetadataResolver,
        readContainerMetadata: Bool = false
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

            if let item = buildItem(
                for: child,
                category: category,
                resolver: resolver,
                readContainerMetadata: readContainerMetadata
            ) {
                items.append(item)
            }
        }
        return items
    }

    private func buildItem(
        for url: URL,
        category: StorageCategory,
        resolver: AppMetadataResolver,
        readContainerMetadata: Bool = false
    ) -> ScannedItem? {
        let measured = DirectorySizer.measure(url: url)
        guard measured.sizeBytes >= config.minimumItemSizeBytes else {
            return nil
        }

        let folderName = url.lastPathComponent
        let containerBundleID = readContainerMetadata ? resolver.readContainerBundleIdentifier(at: url) : nil
        let effectiveIdentifier = containerBundleID ?? folderName
        let resolvedApp = resolver.matchInstalledApp(folderName: folderName, containerBundleID: containerBundleID)
        let isProtected = safetyGuard.isProtectedPath(url)

        let profile: KnownLocationProfile
        if let known = resolver.knownProfile(forFolderName: effectiveIdentifier, category: category)
            ?? resolver.knownProfile(forFolderName: folderName, category: category) {
            // Always respect SafetyGuard even if a profile suggests otherwise
            if isProtected && known.safetyLevel != .inspectOnly {
                profile = KnownLocationProfile(
                    displayName: known.displayName,
                    safetyLevel: .inspectOnly,
                    explanation: known.explanation,
                    whySystemData: known.whySystemData,
                    removalImpact: "受保護路徑：ClearLens 已自動鎖定為「僅供檢視」。",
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
                isProtected: isProtected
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

    private static func readIOSBackupLabel(at backupFolder: URL) -> String? {
        let infoPlist = backupFolder.appendingPathComponent("Info.plist")
        guard let data = try? Data(contentsOf: infoPlist),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return nil
        }
        let deviceName = dict["Device Name"] as? String ?? "iOS 裝置"
        let version = dict["Product Version"] as? String
        if let version, !version.isEmpty {
            return "\(deviceName) 備份 (iOS \(version))"
        }
        return "\(deviceName) 本機備份"
    }
}
