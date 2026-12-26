import AppKit
import ClearLensCore
import SwiftUI

/// Interactive folder drill-down browser so users can inspect what is actually inside
/// large "System Data" folders (e.g., Application Support, Containers, Xcode, ~/.cache).
struct SubfolderSheetView: View {
    @Bindable var viewModel: ScannerViewModel

    private var maxEntryBytes: Int64 {
        max(1, viewModel.subfolderEntries.map(\.sizeBytes).max() ?? 1)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top bar
            HStack(spacing: 12) {
                if let root = viewModel.subfolderRootItem {
                    ItemIconView(item: root, size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("透視內部空間：\(root.name)")
                            .font(.headline)
                        Text("點選子資料夾可繼續向下鑽取，找出真正吃掉空間的檔案")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let currentURL = viewModel.subfolderBreadcrumbs.last {
                    Button {
                        viewModel.revealInFinder(currentURL)
                    } label: {
                        Label("在 Finder 開啟目前目錄", systemImage: "folder")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                Button("關閉") {
                    viewModel.closeSubfolderInspector()
                }
                .keyboardShortcut(.cancelAction)
            }
            .padding(16)

            // Breadcrumb bar
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(Array(viewModel.subfolderBreadcrumbs.enumerated()), id: \.offset) { idx, url in
                        if idx > 0 {
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        Button(url.lastPathComponent) {
                            viewModel.navigateSubfolder(to: url)
                        }
                        .buttonStyle(.plain)
                        .font(.caption.weight(idx == viewModel.subfolderBreadcrumbs.count - 1 ? .semibold : .regular))
                        .foregroundStyle(idx == viewModel.subfolderBreadcrumbs.count - 1 ? .primary : .secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(
                            idx == viewModel.subfolderBreadcrumbs.count - 1
                                ? Color.accentColor.opacity(0.14)
                                : Color.primary.opacity(0.05),
                            in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            }

            Divider()

            // Content list
            if viewModel.isLoadingSubfolders {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("正在計算子項目實際磁碟佔用…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.subfolderEntries.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "folder")
                        .font(.system(size: 32))
                        .foregroundStyle(.secondary)
                    Text("此目錄為空或受權限限制無法讀取")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(viewModel.subfolderEntries) { entry in
                    HStack(spacing: 10) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: entry.url.path))
                            .resizable()
                            .frame(width: 22, height: 22)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(entry.name)
                                    .font(.body)
                                    .lineLimit(1)
                                if entry.accessDeniedCount > 0 {
                                    Image(systemName: "lock.trianglebadge.exclamationmark.fill")
                                        .font(.caption2)
                                        .foregroundStyle(.orange)
                                        .help("含 \(entry.accessDeniedCount) 個受權限保護子路徑")
                                }
                            }
                            if entry.isDirectory {
                                Text("\(entry.fileCount.formatted()) 個檔案")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Spacer()

                        GeometryReader { geo in
                            let ratio = min(1.0, max(0.02, Double(entry.sizeBytes) / Double(maxEntryBytes)))
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.primary.opacity(0.08))
                                Capsule().fill(Color.accentColor.opacity(0.75))
                                    .frame(width: geo.size.width * ratio)
                            }
                        }
                        .frame(width: 90, height: 5)

                        Text(ByteFormatter.string(from: entry.sizeBytes))
                            .font(.body.monospacedDigit().weight(.medium))
                            .frame(width: 78, alignment: .trailing)

                        Button {
                            viewModel.revealInFinder(entry.url)
                        } label: {
                            Image(systemName: "arrow.up.forward.square")
                        }
                        .buttonStyle(.borderless)
                        .help("在 Finder 顯示")

                        if entry.isDirectory {
                            Button {
                                viewModel.navigateSubfolder(to: entry.url)
                            } label: {
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.borderless)
                            .help("進入資料夾")
                        } else {
                            Spacer().frame(width: 16)
                        }
                    }
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        if entry.isDirectory {
                            viewModel.navigateSubfolder(to: entry.url)
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .frame(width: 720, height: 520)
    }
}
