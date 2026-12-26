import ClearLensCore
import SwiftUI

struct HistoryView: View {
    @Bindable var viewModel: ScannerViewModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.t("history.title"))
                        .font(.title3.bold())
                    Text(viewModel.t("history.subtitle"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    viewModel.openTrashInFinder()
                } label: {
                    Label(viewModel.t("history.open_trash"), systemImage: "trash")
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
                    Text(viewModel.t("history.empty.title"))
                        .font(.headline)
                    Text(viewModel.t("history.empty.desc"))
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
                                        Text(viewModel.t("clean.history.trashed_short"))
                                            .font(.caption)
                                            .foregroundStyle(.green)
                                    case .blocked(let reason):
                                        Text(viewModel.f("clean.history.blocked_short", reason))
                                            .font(.caption)
                                            .foregroundStyle(.indigo)
                                    case .failed(let msg):
                                        Text(viewModel.f("clean.history.failed_short", msg))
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
                                Text(viewModel.f(
                                    "history.section_summary",
                                    Int64(report.trashedCount),
                                    ByteFormatter.string(from: report.totalFreedBytes)
                                ))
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
