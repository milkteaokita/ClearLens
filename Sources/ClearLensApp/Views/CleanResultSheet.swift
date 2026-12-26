import ClearLensCore
import SwiftUI

/// Post-cleanup summary modal showing moved-to-Trash items, freed space, and any protected/failed items.
struct CleanResultSheet: View {
    let report: CleanReport
    let onOpenTrash: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: report.failedCount == 0 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(report.failedCount == 0 ? .green : .orange)

                VStack(alignment: .leading, spacing: 3) {
                    Text("已移至垃圾桶")
                        .font(.title2.bold())
                    Text("成功移動 \(report.trashedCount) 個項目，共計 \(ByteFormatter.string(from: report.totalFreedBytes))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            if report.trashedCount > 0 {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(.blue)
                    Text("檔案目前已安全存放於 macOS 垃圾桶中。確認各 App 運作正常後，再清空垃圾桶即可實際收回硬碟空間。")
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
                    Label("開啟垃圾桶檢視", systemImage: "trash")
                }
                .buttonStyle(.bordered)

                Spacer()

                Button("完成", action: onClose)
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
            return "已安全移至垃圾桶（可於垃圾桶還原）"
        case .blocked(let reason):
            return "安全防呆攔截：\(reason)"
        case .failed(let message):
            return "無法移動：\(message)"
        }
    }
}
