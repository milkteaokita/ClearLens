import Foundation

/// Categories that break down what macOS Settings vaguely lumps under "系統資料 / 其他".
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

    public var title: String {
        switch self {
        case .appCaches:
            return "應用程式快取"
        case .developerCaches:
            return "開發者與工具快取"
        case .applicationSupport:
            return "應用程式資料"
        case .appContainers:
            return "App 沙盒容器"
        case .logsAndDiagnostics:
            return "日誌與診斷報告"
        case .messagesMailBackups:
            return "郵件、訊息與備份"
        case .systemAndShared:
            return "系統共享與暫存"
        case .snapshotsAndPurgeable:
            return "本機快照與可清除空間"
        }
    }

    public var subtitle: String {
        switch self {
        case .appCaches:
            return "~/Library/Caches 中的瀏覽器與 App 暫存快取"
        case .developerCaches:
            return "Xcode、模擬器、Homebrew、Docker 與套件快取"
        case .applicationSupport:
            return "~/Library/Application Support 的 App 支援資料與殘留檔"
        case .appContainers:
            return "~/Library/Containers 與 Group Containers 沙盒資料"
        case .logsAndDiagnostics:
            return "App 運行日誌、崩潰紀錄與系統診斷報告"
        case .messagesMailBackups:
            return "iOS 裝置備份、訊息附件、郵件快取與視窗狀態"
        case .systemAndShared:
            return "/Library 系統共用快取、更新暫存與系統暫存目錄"
        case .snapshotsAndPurgeable:
            return "Time Machine 本機快照與 APFS 動態可清除空間"
        }
    }

    public var whyInSystemData: String {
        switch self {
        case .appCaches:
            return "macOS 儲存空間設定不會將 ~/Library/Caches 歸類到「應用程式」，而是全部併入「系統資料 / 其他」，長期累積常達數十 GB。"
        case .developerCaches:
            return "Xcode 編譯產物 (DerivedData)、iOS 模擬器映像、套件管理器與 Docker 虛擬磁碟皆不屬於一般文件，macOS 會將它們全部算進「系統資料」。"
        case .applicationSupport:
            return "各軟體存放在 Application Support 的離線快取、外掛、資料庫與已移除 App 的遺留資料夾，全都會被歸入「系統資料」。"
        case .appContainers:
            return "Mac App Store 與沙盒化軟體會把資料與快取放在 Containers（許多在 macOS Sequoia 中以 UUID 命名），系統設定不會拆開顯示。"
        case .logsAndDiagnostics:
            return "App 與系統背景程序產生的錯誤記錄與崩潰報表會長期堆積在 Library/Logs 中，被計入「系統資料」。"
        case .messagesMailBackups:
            return "本機 iPhone/iPad 備份、訊息媒體附件與郵件離線資料常被部分或完整併入「系統資料」，且容易佔用大量空間。"
        case .systemAndShared:
            return "系統層級 /Library 下的共享快取、軟體更新暫存與 /private/var/folders 暫存檔由系統或跨帳號共用，統一顯示在「系統資料」。"
        case .snapshotsAndPurgeable:
            return "Time Machine 在未接備份硬碟時會於本機建立 APFS 快照，加上系統標記的「可清除空間」，是造成「系統資料」突然暴增的頭號元兇之一。"
        }
    }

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
