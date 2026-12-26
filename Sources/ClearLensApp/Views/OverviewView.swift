import Charts
import ClearLensCore
import SwiftUI

struct OverviewView: View {
    @Bindable var viewModel: ScannerViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let result = viewModel.scanResult {
                    let overview = result.overview

                    if !overview.hasFullDiskAccess && !viewModel.dismissPermissionBanner {
                        PermissionBannerView(
                            deniedCount: overview.accessDeniedTotalCount,
                            onOpenSettings: { viewModel.openFullDiskAccessSettings() },
                            onRescan: { viewModel.startScan() },
                            onDismiss: { viewModel.dismissPermissionBanner = true }
                        )
                    }

                    // 4 Executive KPI Cards
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 205), spacing: 12)], spacing: 12) {
                        metricCard(
                            title: "已拆解「系統資料 / 其他」",
                            value: ByteFormatter.string(from: overview.scannedSystemDataBytes),
                            subtitle: "跨 7 大實體目錄精準去重統計",
                            icon: "magnifyingglass.circle.fill",
                            tint: .accentColor
                        )
                        metricCard(
                            title: "安全可清空間",
                            value: ByteFormatter.string(from: overview.safeCleanableBytes),
                            subtitle: "快取、日誌與編譯暫存（可移至垃圾桶）",
                            icon: SafetyLevel.safe.sfSymbol,
                            tint: SafetyLevel.safe.color,
                            actionTitle: overview.safeCleanableBytes > 0 ? "一鍵勾選安全項目" : nil,
                            action: {
                                viewModel.selectAllSafe()
                            }
                        )
                        metricCard(
                            title: "謹慎確認空間",
                            value: ByteFormatter.string(from: overview.cautionCleanableBytes),
                            subtitle: "App 支援資料、容器、附件與備份",
                            icon: SafetyLevel.caution.sfSymbol,
                            tint: SafetyLevel.caution.color
                        )
                        metricCard(
                            title: "APFS 可清除與快照",
                            value: ByteFormatter.string(from: overview.purgeableBytes),
                            subtitle: overview.localSnapshotCount > 0
                                ? "含 \(overview.localSnapshotCount) 份 Time Machine 本機快照"
                                : "由 macOS 自動管理與按需釋放",
                            icon: StorageCategory.snapshotsAndPurgeable.sfSymbol,
                            tint: StorageCategory.snapshotsAndPurgeable.color
                        )
                    }

                    // Dual macOS Storage-style Segmented Bars
                    StorageBarView(
                        overview: overview,
                        categoryTotals: result.categoryTotals,
                        onSelectCategory: { category in
                            viewModel.destination = .category(category)
                        }
                    )

                    // Category Horizontal Bar Chart (Swift Charts)
                    categoryChartCard(result: result)

                    // Top 10 Space Hogs Across All Categories
                    topOffendersCard(items: viewModel.topOffenders)
                } else if viewModel.isScanning {
                    scanningHero
                } else {
                    emptyWelcomeView
                }
            }
            .padding(22)
        }
    }

    private func metricCard(
        title: String,
        value: String,
        subtitle: String,
        icon: String,
        tint: Color,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.primary)

            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            if let actionTitle, let action {
                Spacer(minLength: 2)
                Button(actionTitle, action: action)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(tint)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private func categoryChartCard(result: ScanResult) -> some View {
        let rows: [(category: StorageCategory, bytes: Int64, gb: Double)] = StorageCategory.allCases
            .filter { !$0.isVirtualCategory }
            .map { cat in
                let bytes = result.categoryTotals[cat] ?? 0
                return (cat, bytes, Double(bytes) / 1_000_000_000.0)
            }
            .filter { $0.bytes > 0 }
            .sorted { $0.bytes > $1.bytes }

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("各類別空間排行")
                    .font(.headline)
                Spacer()
                Text("點擊類別可深入檢視細項與說明")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if rows.isEmpty {
                Text("目前未發現大於 1 MB 的系統資料項目。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 12)
            } else {
                Chart(rows, id: \.category) { row in
                    BarMark(
                        x: .value("容量 (GB)", row.gb),
                        y: .value("分類", row.category.title)
                    )
                    .foregroundStyle(row.category.color.gradient)
                    .cornerRadius(5)
                    .annotation(position: .trailing, alignment: .leading, spacing: 6) {
                        Text(ByteFormatter.string(from: row.bytes))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .chartXAxisLabel("容量 (GB)")
                .chartYAxis {
                    AxisMarks(position: .leading)
                }
                .frame(height: CGFloat(max(160, rows.count * 38)))
            }
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private func topOffendersCard(items: [ScannedItem]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("最大空間佔用元兇 Top 10")
                    .font(.headline)
                Spacer()
                Button("查看全部項目") {
                    viewModel.destination = .allItems
                }
                .buttonStyle(.link)
            }

            if items.isEmpty {
                Text("尚無佔用空間項目。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                let maxBytes = max(1, items.first?.sizeBytes ?? 1)
                VStack(spacing: 0) {
                    ForEach(items) { item in
                        ScannedItemRowView(
                            item: item,
                            maxBytes: maxBytes,
                            isSelectedForTrash: viewModel.isSelected(item),
                            isInspected: viewModel.inspectedItemID == item.id,
                            showCategoryTag: true,
                            onToggleTrashSelection: { viewModel.toggleSelection(for: item) },
                            onInspect: { viewModel.inspect(item) },
                            onOpenSubfolders: { viewModel.openSubfolderInspector(for: item) },
                            onRevealInFinder: {
                                if let url = item.url { viewModel.revealInFinder(url) }
                            }
                        )
                        if item.id != items.last?.id {
                            Divider().padding(.leading, 44)
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var scanningHero: some View {
        VStack(spacing: 16) {
            ProgressView(value: viewModel.progress?.fraction ?? 0)
                .progressViewStyle(.linear)
                .frame(maxWidth: 360)

            Text(viewModel.progress?.currentStage ?? "正在掃描磁碟…")
                .font(.headline)

            if let discovered = viewModel.progress?.discoveredBytes, discovered > 0 {
                Text("目前已剖析 \(ByteFormatter.string(from: discovered))")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Button("停止掃描") {
                viewModel.cancelScan()
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, minHeight: 360)
        .padding(32)
    }

    private var emptyWelcomeView: some View {
        VStack(spacing: 16) {
            Image(systemName: "sparkle.magnifyingglass")
                .font(.system(size: 52))
                .foregroundStyle(Color.accentColor)
            Text("拆解 macOS「系統資料 / 其他」黑盒子")
                .font(.title2.bold())
            Text("ClearLens 會安全透視 ~/Library 快取、開發者工具、沙盒容器、日誌、裝置備份與 Time Machine 本機快照，並為每個項目提供白話說明與安全分級。")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 500)
            Button {
                viewModel.startScan()
            } label: {
                Label("立即開始掃描", systemImage: "play.fill")
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, minHeight: 380)
        .padding(32)
    }
}
