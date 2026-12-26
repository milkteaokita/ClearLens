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
    let language: AppLanguage
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: level.sfSymbol)
                .font(.system(size: compact ? 10 : 11, weight: .semibold))
            Text(compact ? level.shortLabel(in: language) : level.displayName(in: language))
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
    let language: AppLanguage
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
                Text(L10n.t("banner.fda.title", lang: language))
                    .font(.headline)
                Text(deniedMessage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            HStack(spacing: 8) {
                Button(L10n.t("banner.fda.open_settings", lang: language)) {
                    onOpenSettings()
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)

                Button(L10n.t("banner.fda.rescan", lang: language)) {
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
                .help(L10n.t("banner.fda.dismiss_help", lang: language))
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
            return L10n.f("banner.fda.desc_with_count", lang: language, Int64(deniedCount))
        }
        return L10n.t("banner.fda.desc_generic", lang: language)
    }
}
