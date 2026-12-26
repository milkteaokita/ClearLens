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

    public var displayName: String {
        switch self {
        case .safe:
            return "安全可清"
        case .caution:
            return "謹慎確認"
        case .inspectOnly:
            return "僅供檢視"
        }
    }

    public var shortLabel: String {
        switch self {
        case .safe:
            return "安全"
        case .caution:
            return "謹慎"
        case .inspectOnly:
            return "受保護"
        }
    }

    public var guidance: String {
        switch self {
        case .safe:
            return "屬於快取、日誌或可重建的暫存資料，移至垃圾桶後通常不會影響個人檔案，App 下次開啟時會自動重新建立。"
        case .caution:
            return "可能包含 App 登入狀態、離線檔案、模型快取、訊息附件或裝置備份。建議先點擊「在 Finder 顯示」或展開子資料夾確認後再決定。"
        case .inspectOnly:
            return "屬於 macOS 系統管理區域、核心資料或需要透過系統內建工具處理的項目。ClearLens 僅提供空間透視與說明，禁止直接清理以確保系統安全。"
        }
    }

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
