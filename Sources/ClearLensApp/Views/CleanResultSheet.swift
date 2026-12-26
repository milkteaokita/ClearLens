import ClearLensCore
import SwiftUI

struct CleanResultSheet: View {
    let report: CleanReport
    let language: AppLanguage
    let onOpenTrash: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: report.failedCount == 0 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(report.failedCount == 0 ? .green : .orange)

                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("result.title", lang: language))
                        .font(.title2.bold())
                    Text(L10n.f(
                        "result.subtitle",
                        lang: language,
                        Int64(report.trashedCount),
                        ByteFormatter.string(from: report.totalFreedBytes)
                    ))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
            }

            if report.trashedCount > 0 {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(.blue)
                    Text(L10n.t("result.tip", lang: language))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            List(report.results) { entry in
                HStack(spacing: 10) {
                    statusIcon(for: entry.status)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.item.name)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                        Text(statusDescription(for: entry.status))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer()
                    Text(ByteFormatter.string(from: entry.item.sizeBytes))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }
            .listStyle(.inset)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
            )

            HStack {
                Button {
                    onOpenTrash()
                } label: {
                    Label(L10n.t("result.open_trash", lang: language), systemImage: "trash")
                }
                .buttonStyle(.bordered)

                Spacer()

                Button(L10n.t("result.done", lang: language), action: onClose)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 560, height: 440)
    }

    @ViewBuilder
    private func statusIcon(for status: CleanItemStatus) -> some View {
        switch status {
        case .trashed:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .blocked:
            Image(systemName: "lock.shield.fill").foregroundStyle(.indigo)
        case .failed:
            Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
        }
    }

    private func statusDescription(for status: CleanItemStatus) -> String {
        switch status {
        case .trashed:
            return L10n.t("clean.status.trashed", lang: language)
        case .blocked(let reason):
            return L10n.f("clean.status.blocked", lang: language, reason)
        case .failed(let message):
            return L10n.f("clean.status.failed", lang: language, message)
        }
    }
}
