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

/// Resolves macOS app names, bundle IDs, Sequoia UUID container metadata, and human-readable explanations.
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
        // Handle group containers like "group.com.apple.foo" or "TEAMID.com.vendor.app"
        let strippedGroup = lower.hasPrefix("group.") ? String(lower.dropFirst(6)) : lower
        if let exact = byBundleID[strippedGroup] {
            return exact
        }
        if let dotIndex = lower.firstIndex(of: ".") {
            let prefix = lower[..<dotIndex]
            // Apple Team IDs are 10 uppercase alphanumeric characters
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

    /// Returns a curated Traditional Chinese explanation when the folder matches a well-known macOS offender.
    public func knownProfile(forFolderName name: String, category: StorageCategory) -> KnownLocationProfile? {
        let lower = name.lowercased()

        // Developer & tool caches
        if lower == "deriveddata" {
            return KnownLocationProfile(
                displayName: "Xcode 編譯暫存 (DerivedData)",
                safetyLevel: .safe,
                explanation: "Xcode 建置專案時產生的索引、編譯中間檔與預覽快取，長期累積動輒 10–50 GB。",
                whySystemData: "Xcode 開發快取位於 ~/Library/Developer，macOS 不會將其分類到應用程式，而是計入「系統資料」。",
                removalImpact: "移至垃圾桶完全安全；下次在 Xcode 開啟專案時會重新編譯並建立索引（首次編譯會稍慢一次）。"
            )
        }
        if lower.contains("devicesupport") {
            return KnownLocationProfile(
                displayName: "Xcode 裝置除錯符號 (\(name))",
                safetyLevel: .safe,
                explanation: "連接實體 iPhone / iPad / Apple Watch 進行除錯時下載的舊版系統符號檔，通常每個版本佔 2–5 GB。",
                whySystemData: "這些檔案存於 ~/Library/Developer/Xcode，全數歸類在「系統資料」。",
                removalImpact: "安全可清；若未來再次連接相同舊版裝置除錯，Xcode 會自動重新擷取所需符號。"
            )
        }
        if lower == "archives" && category == .developerCaches {
            return KnownLocationProfile(
                displayName: "Xcode 封存建置檔 (Archives)",
                safetyLevel: .caution,
                explanation: "過去打包上傳 App Store 或發佈用的 .xcarchive 封存檔（含 dSYM 除錯符號）。",
                whySystemData: "存放在 ~/Library/Developer/Xcode/Archives，常佔用大量「系統資料」空間。",
                removalImpact: "謹慎確認：若仍需對已上架版本進行崩潰符號化分析，建議保留最新發佈版本的封存檔。"
            )
        }
        if lower == "coresimulator" || lower == "devices" && category == .developerCaches {
            return KnownLocationProfile(
                displayName: "iOS 模擬器資料 (CoreSimulator)",
                safetyLevel: .caution,
                explanation: "Xcode 建立的各版本 iPhone / iPad 模擬器磁碟與其內部安裝的測試 App 資料。",
                whySystemData: "模擬器裝置映像位於 ~/Library/Developer/CoreSimulator，全部算作「系統資料」。",
                removalImpact: "謹慎確認：清理後模擬器內安裝的測試 App 與資料會重置；也可使用終端機指令 `xcrun simctl delete unavailable` 僅清除失效模擬器。"
            )
        }
        if lower == "homebrew" {
            return KnownLocationProfile(
                displayName: "Homebrew 下載快取",
                safetyLevel: .safe,
                explanation: "透過 Homebrew 安裝或更新軟體時保留的舊版壓縮套件與瓶裝檔 (bottles)。",
                whySystemData: "位於 ~/Library/Caches/Homebrew，macOS 將其計入「系統資料」。",
                removalImpact: "安全可清，不會影響任何已安裝的 Homebrew 工具或套件。"
            )
        }
        if lower == "com.docker.docker" || lower == "docker" {
            return KnownLocationProfile(
                displayName: "Docker Desktop 虛擬磁碟與容器資料",
                safetyLevel: .caution,
                explanation: "包含 Docker.raw 虛擬磁碟映像，存放所有本機 Docker images、containers 與 volumes。",
                whySystemData: "Docker 將虛擬磁碟存於 ~/Library/Containers/com.docker.docker，佔用空間全數顯示為「系統資料」。",
                removalImpact: "謹慎確認！直接移除整個資料夾會清除所有本機 Docker Image 與 Volume 資料。建議優先在 Docker Desktop 中執行 `docker system prune` 瘦身。"
            )
        }

        // Browsers & popular apps
        if lower.contains("google") && (lower.contains("chrome") || category == .appCaches) {
            return KnownLocationProfile(
                displayName: "Google Chrome 瀏覽器快取",
                safetyLevel: .safe,
                explanation: "Chrome 儲存的網頁圖片、影音緩衝、程式碼快取與更新暫存。",
                whySystemData: "瀏覽器快取放在 ~/Library/Caches，macOS 統一歸類在「系統資料」。",
                removalImpact: "安全可清，不會刪除書籤、密碼或擴充功能；下次開啟網頁時會重新載入快取。"
            )
        }
        if lower.contains("spotify") {
            return KnownLocationProfile(
                displayName: "Spotify 串流音樂快取",
                safetyLevel: .safe,
                explanation: "Spotify 播放音樂時在本機暫存的音訊檔案，容易膨脹至數 GB。",
                whySystemData: "位於 ~/Library/Caches 或 Application Support 快取區，被歸類為「系統資料」。",
                removalImpact: "安全可清，不會影響歌單或帳號，再次播放時會重新串流下載。"
            )
        }
        if lower.contains("slack") {
            return KnownLocationProfile(
                displayName: category == .appCaches ? "Slack 快取資料" : "Slack 應用程式資料",
                safetyLevel: category == .appCaches ? .safe : .caution,
                explanation: category == .appCaches
                    ? "Slack 下載的圖片、預覽縮圖與介面快取。"
                    : "Slack 的工作區快取、Service Worker 與本機儲存資料（常肥大達數 GB）。",
                whySystemData: "Electron 應用程式會把大量 Chromium 快取寫入 Library，全部算進「系統資料」。",
                removalImpact: category == .appCaches
                    ? "安全可清，重新開啟 Slack 後會自動重建。"
                    : "移至垃圾桶後可能需要重新登入 Slack 工作區，雲端訊息紀錄不會遺失。"
            )
        }
        if lower.contains("discord") {
            return KnownLocationProfile(
                displayName: category == .appCaches ? "Discord 媒體快取" : "Discord 應用程式資料",
                safetyLevel: category == .appCaches ? .safe : .caution,
                explanation: "Discord 瀏覽頻道時暫存的圖片、GIF、影片與介面快取。",
                whySystemData: "存放於 ~/Library 下，macOS 將其計入「系統資料」。",
                removalImpact: category == .appCaches
                    ? "安全可清，不影響帳號與伺服器紀錄。"
                    : "移除後需重新登入 Discord 帳號，所有聊天紀錄皆存於雲端不受影響。"
            )
        }
        if lower.contains("line") && lower.contains("naver") {
            return KnownLocationProfile(
                displayName: "LINE 沙盒資料與聊天媒體",
                safetyLevel: .caution,
                explanation: "Mac 版 LINE 儲存的聊天圖片、影片、貼圖快取與本機訊息資料庫。",
                whySystemData: "LINE 屬 Mac App Store 沙盒 App，所有資料皆放在 ~/Library/Containers，系統設定會歸入「系統資料」。",
                removalImpact: "謹慎確認！移除整個容器會登出 LINE 並刪除未備份的本機聊天媒體；建議先展開子資料夾只清理 Cache 或在 LINE 設定中清除快取。"
            )
        }
        if lower.contains("telegram") {
            return KnownLocationProfile(
                displayName: "Telegram 媒體快取與資料",
                safetyLevel: .caution,
                explanation: "Telegram 自動下載的群組影片、圖片與檔案快取，經常佔用 10 GB 以上。",
                whySystemData: "存放在 App 群組容器或 Application Support 中，被 macOS 歸類為「系統資料」。",
                removalImpact: "謹慎確認：雲端對話可重新下載，但移除整個容器需重新登入；也可在 Telegram「設定 → 資料與儲存空間」中單獨清除快取。"
            )
        }
        if lower == "mobilesync" {
            return KnownLocationProfile(
                displayName: "iPhone / iPad 本機備份 (MobileSync)",
                safetyLevel: .caution,
                explanation: "透過 Finder / iTunes 備份到這台 Mac 的 iPhone 或 iPad 整機備份檔，單份常佔 20–100+ GB。",
                whySystemData: "存放在 ~/Library/Application Support/MobileSync/Backup，常被歸類在「iOS 檔案」或「系統資料」。",
                removalImpact: "謹慎確認！刪除後會移除對應裝置的本機備份。建議確認 iCloud 備份正常或只需保留最新一份後再清理。"
            )
        }
        if lower == "attachments" && category == .messagesMailBackups {
            return KnownLocationProfile(
                displayName: "「訊息 (Messages)」本機附件快取",
                safetyLevel: .caution,
                explanation: "iMessage / 簡訊中收發的照片、影片、語音與檔案附件（不會觸碰 chat.db 對話文字庫）。",
                whySystemData: "位於 ~/Library/Messages/Attachments，若未完整歸類到訊息常會佔用大量空間。",
                removalImpact: "謹慎確認：移至垃圾桶會移除本機訊息中的照片與影片附件（若已開啟 iCloud 訊息，仍可從雲端或原裝置查看）。"
            )
        }
        if lower == "saved application state" {
            return KnownLocationProfile(
                displayName: "應用程式視窗還原狀態 (Saved Application State)",
                safetyLevel: .safe,
                explanation: "記錄各 App 關閉前的視窗大小、位置與開啟狀態。",
                whySystemData: "存放在 ~/Library/Saved Application State，全數歸類在「系統資料」。",
                removalImpact: "安全可清；App 下次開啟時僅會以預設視窗位置啟動，不影響任何文件或設定。"
            )
        }
        if lower.contains("adobe") {
            return KnownLocationProfile(
                displayName: category == .appCaches ? "Adobe 媒體與預覽快取" : "Adobe 應用程式資料",
                safetyLevel: category == .appCaches ? .safe : .caution,
                explanation: "Photoshop / Premiere / After Effects 等 Adobe 軟體產生的媒體快取、字型與支援元件。",
                whySystemData: "存於 Library 之下，未計入主程式體積而全部算作「系統資料」。",
                removalImpact: category == .appCaches
                    ? "安全可清，開啟專案時 Adobe 會重新產生預覽快取。"
                    : "謹慎確認：可能包含外掛、預設集或 Creative Cloud 元件，建議先在 Finder 檢視子資料夾。"
            )
        }
        if lower == "com.apple.bird" || lower == "clouddocs" {
            return KnownLocationProfile(
                displayName: "iCloud 雲端同步快取 (CloudDocs / bird)",
                safetyLevel: .inspectOnly,
                explanation: "macOS 管理 iCloud 雲碟同步所需的本機暫存與資料庫。",
                whySystemData: "由系統背景服務 bird 管理，常被計入「系統資料」。",
                removalImpact: "受保護項目：禁止手動刪除，以免造成 iCloud 雲碟同步衝突或檔案遺失。",
                manualGuidance: "可於「系統設定 → Apple 帳號 → iCloud」中開啟「最佳化 Mac 儲存空間」，由系統自動釋放本機副本。"
            )
        }

        return nil
    }

    /// Generates an informative fallback description when an item isn't in the curated dictionary.
    public func genericProfile(
        folderName: String,
        resolvedApp: InstalledAppInfo?,
        category: StorageCategory,
        isProtected: Bool
    ) -> KnownLocationProfile {
        let displayName: String
        if let app = resolvedApp {
            displayName = app.name
        } else {
            displayName = Self.humanizeIdentifier(folderName)
        }

        if isProtected {
            return KnownLocationProfile(
                displayName: displayName,
                safetyLevel: .inspectOnly,
                explanation: "此目錄位於 macOS 受保護或系統管理的路徑，用於維持系統與關鍵服務運作。",
                whySystemData: category.whyInSystemData,
                removalImpact: "受保護項目：ClearLens 禁止移至垃圾桶，僅供檢視空間佔用來源。"
            )
        }

        switch category {
        case .appCaches:
            let appNote = resolvedApp != nil
                ? "「\(displayName)」運行時產生的暫存快取檔案（如縮圖、網路資源快取）。"
                : "應用程式（\(folderName)）留下的快取資料夾。"
            return KnownLocationProfile(
                displayName: displayName,
                safetyLevel: .safe,
                explanation: appNote,
                whySystemData: category.whyInSystemData,
                removalImpact: "安全可清：移至垃圾桶後通常不影響資料與設定，軟體下次啟動時會按需重建。"
            )

        case .logsAndDiagnostics:
            return KnownLocationProfile(
                displayName: displayName,
                safetyLevel: .safe,
                explanation: "記錄「\(displayName)」運作歷程、除錯訊息或崩潰堆疊的日誌檔案。",
                whySystemData: category.whyInSystemData,
                removalImpact: "安全可清：清除舊日誌完全不影響軟體功能與個人檔案。"
            )

        case .developerCaches:
            return KnownLocationProfile(
                displayName: displayName,
                safetyLevel: .safe,
                explanation: "開發工具或套件管理器（\(folderName)）在本機留存的建置快取與下載套件。",
                whySystemData: category.whyInSystemData,
                removalImpact: "通常安全可清：下次建置專案或安裝套件時會自動重新下載所需依賴。"
            )

        case .applicationSupport:
            let leftoverNote = resolvedApp == nil
                ? "目前未在「應用程式」資料夾中偵測到對應主程式，可能是已移除軟體的殘留資料或背景工具元件。"
                : "「\(displayName)」存放設定資料庫、外掛、離線資料或內建快取的支援目錄。"
            return KnownLocationProfile(
                displayName: displayName,
                safetyLevel: .caution,
                explanation: leftoverNote,
                whySystemData: category.whyInSystemData,
                removalImpact: "謹慎確認：可能包含軟體授權、外掛、離線資料或登入狀態。建議先展開子資料夾或於 Finder 確認後再移至垃圾桶。"
            )

        case .appContainers:
            let containerNote = resolvedApp == nil
                ? "沙盒容器（\(folderName)）。未偵測到對應的已安裝主程式，可能為系統內建延伸功能或已刪除 App 的遺留容器。"
                : "「\(displayName)」的 macOS 沙盒資料容器，集中存放該 App 的快取、偏好設定與文件資料庫。"
            return KnownLocationProfile(
                displayName: displayName,
                safetyLevel: .caution,
                explanation: containerNote,
                whySystemData: category.whyInSystemData,
                removalImpact: "謹慎確認：整個容器包含該 App 的所有沙盒資料。若只想清快取，建議點開子資料夾檢查 `Data/Library/Caches`。"
            )

        case .messagesMailBackups:
            return KnownLocationProfile(
                displayName: displayName,
                safetyLevel: .caution,
                explanation: "郵件、訊息附件或裝置備份相關資料。",
                whySystemData: category.whyInSystemData,
                removalImpact: "謹慎確認：請先確認雲端或其他裝置留有備份後再決定是否移至垃圾桶。"
            )

        case .systemAndShared:
            return KnownLocationProfile(
                displayName: displayName,
                safetyLevel: .inspectOnly,
                explanation: "位於系統層級 /Library 或 /private/var 的跨帳號共用快取與支援檔案。",
                whySystemData: category.whyInSystemData,
                removalImpact: "僅供檢視：系統層級檔案常受權限或 SIP 保護，建議透過對應軟體的官方解除安裝工具或 macOS 系統更新流程釋放。"
            )

        case .snapshotsAndPurgeable:
            return KnownLocationProfile(
                displayName: displayName,
                safetyLevel: .inspectOnly,
                explanation: "macOS APFS 檔案系統與 Time Machine 動態管理的快照或可清除空間。",
                whySystemData: category.whyInSystemData,
                removalImpact: "僅供檢視：當硬碟空間不足時 macOS 會自動回收部分空間，或透過系統內建 Time Machine 工具管理。"
            )
        }
    }

    /// Best-effort conversion of reverse-DNS identifiers like `com.google.Chrome` into `Chrome (com.google.Chrome)`.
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
