import ClearLensCore
import SwiftUI

/// Displays this session's cleanup log with quick access to Trash so users always stay in control.
struct HistoryView: View {
    @Bindable var viewModel: ScannerViewModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("本次工作階段清理紀錄")
                        .font(.title3.bold())
                    Text("所有項目均採「移至垃圾桶」模式，未清空前皆可於 Finder 垃圾桶還原。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    viewModel.openTrashInFinder()
                } label: {
                    Label("開啟垃圾桶", systemImage: "trash")
                }
                .buttonStyle(.bordered)
            }
            .padding(18)

            Divider()

            if viewModel.cleanHistory.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "clock.badge.checkmark")
                        .font(.system(size: 38))
                        .foregroundStyle(.secondary)
                    Text("尚未執行任何清理")
                        .font(.headline)
                    Text("勾選要整理的項目並點擊底部「預覽並移至垃圾桶」後，每次紀錄會顯示於此。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(viewModel.cleanHistory) { report in
                        Section {
                            ForEach(report.results) { entry in
                                HStack {
                                    Text(entry.item.name)
                                        .font(.subheadline)
                                    Spacer()
                                    switch entry.status {
                                    case .trashed:
                                        Text("已移至垃圾桶")
                                            .font(.caption)
                                            .foregroundStyle(.green)
                                    case .blocked(let reason):
                                        Text("攔截：\(reason)")
                                            .font(.caption)
                                            .foregroundStyle(.indigo)
                                    case .failed(let msg):
                                        Text("失敗：\(msg)")
                                            .font(.caption)
                                            .foregroundStyle(.red)
                                    }
                                    Text(ByteFormatter.string(from: entry.item.sizeBytes))
                                        .font(.subheadline.monospacedDigit())
                                        .frame(width: 78, alignment: .trailing)
                                }
                            }
                        } header: {
                            HStack {
                                Text(Self.timestampString(report.timestamp))
                                Spacer()
                                Text("成功 \(report.trashedCount) 項 · \(ByteFormatter.string(from: report.totalFreedBytes))")
                                    .monospacedDigit()
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
    }

    private static func timestampString(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy/MM/dd HH:mm:ss"
        return f.string(from: date)
    }
}
