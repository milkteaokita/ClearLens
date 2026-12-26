import AppKit
import ClearLensCore
import SwiftUI

extension SafetyLevel {
    var color: Color {
        switch self {
        case .safe: return .green
        case .caution: return .orange
        case .inspectOnly: return .indigo
        }
    }

    var badgeBackground: Color {
        color.opacity(0.14)
    }
}

extension StorageCategory {
    var color: Color {
        switch self {
        case .appCaches: return Color(red: 0.20, green: 0.62, blue: 0.98)
        case .developerCaches: return Color(red: 0.58, green: 0.36, blue: 0.96)
        case .applicationSupport: return Color(red: 0.96, green: 0.56, blue: 0.16)
        case .appContainers: return Color(red: 0.14, green: 0.72, blue: 0.62)
        case .logsAndDiagnostics: return Color(red: 0.93, green: 0.36, blue: 0.45)
        case .messagesMailBackups: return Color(red: 0.94, green: 0.72, blue: 0.15)
        case .systemAndShared: return Color(red: 0.48, green: 0.54, blue: 0.62)
        case .snapshotsAndPurgeable: return Color(red: 0.38, green: 0.46, blue: 0.88)
        }
    }
}

struct SafetyBadge: View {
    let level: SafetyLevel
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: level.sfSymbol)
                .font(.system(size: compact ? 10 : 11, weight: .semibold))
            Text(compact ? level.shortLabel : level.displayName)
                .font(.system(size: compact ? 11 : 12, weight: .medium))
        }
        .foregroundStyle(level.color)
        .padding(.horizontal, compact ? 6 : 8)
        .padding(.vertical, compact ? 2 : 3)
        .background(level.badgeBackground, in: Capsule())
    }
}

struct ItemIconView: View {
    let item: ScannedItem
    var size: CGFloat = 28

    var body: some View {
        Group {
            if let appURL = item.appBundleURL {
                Image(nsImage: NSWorkspace.shared.icon(forFile: appURL.path))
                    .resizable()
                    .interpolation(.high)
            } else if let url = item.url {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .interpolation(.high)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                        .fill(item.category.color.opacity(0.18))
                    Image(systemName: item.category.sfSymbol)
                        .font(.system(size: size * 0.48, weight: .semibold))
                        .foregroundStyle(item.category.color)
                }
            }
        }
        .frame(width: size, height: size)
    }
}

struct PermissionBannerView: View {
    let deniedCount: Int
    let onOpenSettings: () -> Void
    let onRescan: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 24))
                .foregroundStyle(.orange)
                .frame(width: 36, height: 36)
                .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text("尚未開啟「完整磁碟取用權限」")
                    .font(.headline)
                Text(deniedMessage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            HStack(spacing: 8) {
                Button("開啟系統設定") {
                    onOpenSettings()
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)

                Button("重新掃描") {
                    onRescan()
                }
                .buttonStyle(.bordered)

                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("暫時隱藏此提示")
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.orange.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.25), lineWidth: 1)
                )
        )
    }

    private var deniedMessage: String {
        if deniedCount > 0 {
            return "掃描期間有 \(deniedCount) 個受保護子目錄（如郵件、訊息附件、iPhone 備份或部分沙盒容器）因權限限制未能完整讀取。授權後即可完整揭露所有「系統資料」。"
        }
        return "macOS 會保護郵件、訊息附件、Safari 與 iPhone 本機備份等目錄。在「隱私權與安全性 → 完整磁碟取用權限」勾選 ClearLens 後即可完整透視。"
    }
}
