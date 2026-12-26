import ClearLensCore
import SwiftUI

struct ContentView: View {
    @Bindable var viewModel: ScannerViewModel
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(viewModel: viewModel)
                .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 300)
        } detail: {
            ZStack(alignment: .bottom) {
                detailContent
                    .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.bottom, viewModel.selectedItems.isEmpty ? 0 : 66)

                if !viewModel.selectedItems.isEmpty {
                    bottomSelectionBar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.2), value: viewModel.selectedItems.isEmpty)
            .navigationTitle(viewModel.currentNavigationTitle)
        }
        .inspector(isPresented: $viewModel.isInspectorPresented) {
            ItemInspectorView(viewModel: viewModel)
                .inspectorColumnWidth(min: 260, ideal: 300, max: 360)
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                ToolbarScanControlView(viewModel: viewModel)

                if let overview = viewModel.scanResult?.overview, !overview.hasFullDiskAccess {
                    Button {
                        viewModel.openFullDiskAccessSettings()
                    } label: {
                        Label("權限受限", systemImage: "lock.shield")
                            .foregroundStyle(.orange)
                    }
                    .help("開啟系統設定以授予「完整磁碟取用權限」")
                }

                Button {
                    viewModel.isInspectorPresented.toggle()
                } label: {
                    Label("檢視器", systemImage: "sidebar.right")
                }
                .help("顯示或隱藏右側詳細說明面板 (⌘⇧I)")
            }
        }
        .sheet(isPresented: $viewModel.showingConfirmationSheet) {
            CleanConfirmationSheet(viewModel: viewModel)
        }
        .sheet(item: $viewModel.latestCleanReport) { report in
            CleanResultSheet(
                report: report,
                onOpenTrash: { viewModel.openTrashInFinder() },
                onClose: { viewModel.latestCleanReport = nil }
            )
        }
        .sheet(isPresented: Binding(
            get: { viewModel.subfolderRootItem != nil },
            set: { if !$0 { viewModel.closeSubfolderInspector() } }
        )) {
            SubfolderSheetView(viewModel: viewModel)
        }
        .overlay {
            if viewModel.isCleaning {
                ZStack {
                    Color.black.opacity(0.22).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView()
                            .controlSize(.large)
                        Text("正在將選取項目安全移至垃圾桶…")
                            .font(.headline)
                    }
                    .padding(26)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
        .task {
            if viewModel.scanResult == nil && !viewModel.isScanning {
                viewModel.startScan()
            }
        }
    }

    // MARK: - Detail Switcher

    @ViewBuilder
    private var detailContent: some View {
        switch viewModel.destination {
        case .overview:
            OverviewView(viewModel: viewModel)
        case .allItems:
            CategoryDetailView(viewModel: viewModel, category: nil)
        case .category(let category):
            CategoryDetailView(viewModel: viewModel, category: category)
        case .history:
            HistoryView(viewModel: viewModel)
        }
    }

    // MARK: - Floating Bottom Selection Bar

    private var bottomSelectionBar: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text("已勾選 \(viewModel.selectedItems.count) 個項目")
                        .font(.headline)
                    Text("·")
                        .foregroundStyle(.secondary)
                    Text("預計釋放 \(ByteFormatter.string(from: viewModel.selectedTotalBytes))")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(Color.accentColor)
                }

                HStack(spacing: 10) {
                    if viewModel.selectedSafeCount > 0 {
                        Label("\(viewModel.selectedSafeCount) 項安全可清", systemImage: SafetyLevel.safe.sfSymbol)
                            .font(.caption)
                            .foregroundStyle(SafetyLevel.safe.color)
                    }
                    if viewModel.selectedCautionCount > 0 {
                        Label("\(viewModel.selectedCautionCount) 項謹慎確認", systemImage: SafetyLevel.caution.sfSymbol)
                            .font(.caption)
                            .foregroundStyle(SafetyLevel.caution.color)
                    }
                    Text("（將移至垃圾桶，可隨時還原）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Button("清除勾選") {
                viewModel.clearSelection()
            }
            .buttonStyle(.bordered)

            Button {
                viewModel.showingConfirmationSheet = true
            } label: {
                Label("預覽並移至垃圾桶…", systemImage: "trash")
            }
            .buttonStyle(.borderedProminent)
            .tint(viewModel.selectedCautionCount > 0 ? .orange : .accentColor)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.regularMaterial)
        .overlay(alignment: .top) {
            Divider()
        }
    }
}

// MARK: - Isolated Sidebar View

/// Dedicated sidebar using optional `List(selection:)` with uniform `SidebarDestination` tags
/// (no `NavigationLink(value:)` conflict and no `.safeAreaInset` scroll jitter).
private struct SidebarView: View {
    @Bindable var viewModel: ScannerViewModel

    private var selectionBinding: Binding<SidebarDestination?> {
        Binding(
            get: { viewModel.destination },
            set: { newValue in
                guard let newValue, newValue != viewModel.destination else { return }
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    viewModel.destination = newValue
                }
            }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            List(selection: selectionBinding) {
                Section("總覽") {
                    sidebarRow(
                        title: "系統資料總覽",
                        symbol: "chart.bar.doc.horizontal.fill",
                        tint: .accentColor,
                        trailingText: viewModel.scanResult.map {
                            ByteFormatter.string(from: $0.overview.scannedSystemDataBytes)
                        }
                    )
                    .tag(SidebarDestination.overview)

                    sidebarRow(
                        title: "全部細項清單",
                        symbol: "list.bullet.rectangle.portrait",
                        tint: .secondary,
                        trailingText: viewModel.allItems.isEmpty ? nil : "\(viewModel.allItems.count)"
                    )
                    .tag(SidebarDestination.allItems)
                }

                Section("「系統資料 / 其他」拆解") {
                    ForEach(StorageCategory.allCases, id: \.sidebarDestination) { category in
                        sidebarRow(
                            title: category.title,
                            symbol: category.sfSymbol,
                            tint: category.color,
                            trailingText: categoryTrailingText(for: category)
                        )
                        .tag(category.sidebarDestination)
                    }
                }

                Section("安全與紀錄") {
                    sidebarRow(
                        title: "清理紀錄",
                        symbol: "list.bullet.clipboard",
                        tint: .secondary,
                        trailingText: viewModel.cleanHistory.isEmpty ? nil : "\(viewModel.cleanHistory.count)"
                    )
                    .tag(SidebarDestination.history)
                }
            }
            .listStyle(.sidebar)
            .frame(maxHeight: .infinity)

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                        .foregroundStyle(.green)
                    Text("垃圾桶安全模式啟用中")
                        .font(.caption.weight(.medium))
                }
                Text("受保護路徑自動鎖定，清理皆可還原")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial)
        }
    }

    private func sidebarRow(
        title: String,
        symbol: String,
        tint: Color,
        trailingText: String?
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .frame(width: 18)
            Text(title)
                .lineLimit(1)
            Spacer(minLength: 4)
            if let trailingText {
                Text(trailingText)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }

    private func categoryTrailingText(for category: StorageCategory) -> String? {
        let bytes = viewModel.totalBytes(for: category)
        if bytes > 0 {
            return ByteFormatter.string(from: bytes)
        }
        if category == .snapshotsAndPurgeable,
           let snapCount = viewModel.scanResult?.localSnapshots.count,
           snapCount > 0 {
            return "\(snapCount) 份"
        }
        return nil
    }
}

private extension StorageCategory {
    var sidebarDestination: SidebarDestination {
        .category(self)
    }
}

// MARK: - Isolated Toolbar Scan Control

/// Isolates high-frequency `viewModel.progress` updates so they never invalidate the sidebar or split view.
private struct ToolbarScanControlView: View {
    @Bindable var viewModel: ScannerViewModel

    var body: some View {
        if viewModel.isScanning {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(viewModel.progress?.currentStage ?? "掃描中…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(width: 190, alignment: .leading)
                Button("停止") {
                    viewModel.cancelScan()
                }
                .controlSize(.small)
            }
        } else {
            Button {
                viewModel.startScan()
            } label: {
                Label("重新掃描", systemImage: "arrow.clockwise")
            }
            .help("重新掃描「系統資料 / 其他」(⌘R)")
        }
    }
}
