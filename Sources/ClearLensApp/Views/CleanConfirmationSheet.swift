import ClearLensCore
import SwiftUI

/// Pre-cleanup confirmation sheet showing exact items, paths, safety breakdown,
/// and ClearLens's explicit Move-to-Trash guarantee.
struct CleanConfirmationSheet: View {
    @Bindable var viewModel: ScannerViewModel

    private var safeItems: [ScannedItem] {
        viewModel.selectedItems.filter { $0.safetyLevel == .safe }
    }

    private var cautionItems: [ScannedItem] {
        viewModel.selectedItems.filter { $0.safetyLevel == .caution }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack(spacing: 12) {
                Image(systemName: "trash.circle.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(cautionItems.isEmpty ? .green : .orange)

                VStack(alignment: .leading, spacing: 3) {
                    Text("確認移至垃圾桶")
                        .font(.title2.bold())
                    Text("已選取 \(viewModel.selectedItems.count) 個項目，預計釋放 \(ByteFormatter.string(from: viewModel.selectedTotalBytes))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            // Reversible Trash Guarantee Banner
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "checkmark.shield.fill")
                    .foregroundStyle(.green)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text("安全保護：僅移至 macOS 垃圾桶，不會永久刪除")
                        .font(.subheadline.weight(.semibold))
                    Text("若清理後發現需要某個項目，隨時可以開啟 Finder 垃圾桶並選擇「還原」。需清空垃圾桶後，硬碟可用空間才會完全釋出。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.green.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            // Caution Warning if any Caution items are included
            if !cautionItems.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .padding(.top, 1)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("包含 \(cautionItems.count) 個「謹慎確認」項目")
                            .font(.subheadline.weight(.semibold))
                        Text("這些項目可能包含 App 登入資訊、離線資料、訊息附件或裝置備份。建議先確認下方清單無誤後再執行。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            // Preview List grouped by safety level
            List {
                if !cautionItems.isEmpty {
                    Section("謹慎確認項目（\(cautionItems.count)）") {
                        ForEach(cautionItems) { item in
                            previewRow(item)
                        }
                    }
                }
                if !safeItems.isEmpty {
                    Section("安全可清項目（\(safeItems.count)）") {
                        ForEach(safeItems) { item in
                            previewRow(item)
                        }
                    }
                }
            }
            .listStyle(.inset)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
            )

            // Action Buttons
            HStack {
                Button("取消") {
                    viewModel.showingConfirmationSheet = false
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button {
                    viewModel.confirmAndMoveSelectedToTrash()
                } label: {
                    Label(
                        "移至垃圾桶（\(ByteFormatter.string(from: viewModel.selectedTotalBytes))）",
                        systemImage: "trash"
                    )
                }
                .buttonStyle(.borderedProminent)
                .tint(cautionItems.isEmpty ? .accentColor : .orange)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 620, height: 500)
    }

    private func previewRow(_ item: ScannedItem) -> some View {
        HStack(spacing: 10) {
            ItemIconView(item: item, size: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text(item.displayPath)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            SafetyBadge(level: item.safetyLevel, compact: true)
            Text(ByteFormatter.string(from: item.sizeBytes))
                .font(.subheadline.monospacedDigit().weight(.medium))
                .frame(width: 72, alignment: .trailing)
        }
        .padding(.vertical, 2)
    }
}
