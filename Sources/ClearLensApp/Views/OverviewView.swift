import Charts
import ClearLensCore
import SwiftUI

struct OverviewView: View {
    @Bindable var viewModel: ScannerViewModel

    private var lang: AppLanguage { viewModel.effectiveLanguage }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let result = viewModel.scanResult {
                    let overview = result.overview

                    if !overview.hasFullDiskAccess && !viewModel.dismissPermissionBanner {
                        PermissionBannerView(
                            deniedCount: overview.accessDeniedTotalCount,
                            language: lang,
                            onOpenSettings: { viewModel.openFullDiskAccessSettings() },
                            onRescan: { viewModel.startScan() },
                            onDismiss: { viewModel.dismissPermissionBanner = true }
                        )
                    }

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 205), spacing: 12)], spacing: 12) {
                        metricCard(
                            title: viewModel.t("overview.kpi.total.title"),
                            value: ByteFormatter.string(from: overview.scannedSystemDataBytes),
                            subtitle: viewModel.t("overview.kpi.total.sub"),
                            icon: "magnifyingglass.circle.fill",
                            tint: .accentColor
                        )
                        metricCard(
                            title: viewModel.t("overview.kpi.safe.title"),
                            value: ByteFormatter.string(from: overview.safeCleanableBytes),
                            subtitle: viewModel.t("overview.kpi.safe.sub"),
                            icon: SafetyLevel.safe.sfSymbol,
                            tint: SafetyLevel.safe.color,
                            actionTitle: overview.safeCleanableBytes > 0 ? viewModel.t("overview.kpi.safe.action") : nil,
                            action: { viewModel.selectAllSafe() }
                        )
                        metricCard(
                            title: viewModel.t("overview.kpi.caution.title"),
                            value: ByteFormatter.string(from: overview.cautionCleanableBytes),
                            subtitle: viewModel.t("overview.kpi.caution.sub"),
                            icon: SafetyLevel.caution.sfSymbol,
                            tint: SafetyLevel.caution.color
                        )
                        metricCard(
                            title: viewModel.t("overview.kpi.purgeable.title"),
                            value: ByteFormatter.string(from: overview.purgeableBytes),
                            subtitle: overview.localSnapshotCount > 0
                                ? viewModel.f("overview.kpi.purgeable.sub_snapshots", Int64(overview.localSnapshotCount))
                                : viewModel.t("overview.kpi.purgeable.sub_auto"),
                            icon: StorageCategory.snapshotsAndPurgeable.sfSymbol,
                            tint: StorageCategory.snapshotsAndPurgeable.color
                        )
                    }

                    StorageBarView(
                        overview: overview,
                        categoryTotals: result.categoryTotals,
                        language: lang,
                        onSelectCategory: { category in
                            viewModel.destination = .category(category)
                        }
                    )

                    categoryChartCard(result: result)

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
                Text(viewModel.t("overview.chart.title"))
                    .font(.headline)
                Spacer()
                Text(viewModel.t("overview.chart.hint"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if rows.isEmpty {
                Text(viewModel.t("overview.chart.empty"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 12)
            } else {
                Chart(rows, id: \.category) { row in
                    BarMark(
                        x: .value(viewModel.t("overview.chart.axis_gb"), row.gb),
                        y: .value(viewModel.t("overview.chart.axis_category"), row.category.title(in: lang))
                    )
                    .foregroundStyle(row.category.color.gradient)
                    .cornerRadius(5)
                    .annotation(position: .trailing, alignment: .leading, spacing: 6) {
                        Text(ByteFormatter.string(from: row.bytes))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .chartXAxisLabel(viewModel.t("overview.chart.axis_gb"))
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
                Text(viewModel.t("overview.top10.title"))
                    .font(.headline)
                Spacer()
                Button(viewModel.t("overview.top10.view_all")) {
                    viewModel.destination = .allItems
                }
                .buttonStyle(.link)
            }

            if items.isEmpty {
                Text(viewModel.t("overview.top10.empty"))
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
                            language: lang,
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

            Text(viewModel.progress?.currentStage ?? viewModel.t("overview.scanning.fallback"))
                .font(.headline)

            if let discovered = viewModel.progress?.discoveredBytes, discovered > 0 {
                Text(viewModel.f("overview.scanning.discovered", ByteFormatter.string(from: discovered)))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Button(viewModel.t("overview.scanning.stop")) {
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
            Text(viewModel.t("overview.welcome.title"))
                .font(.title2.bold())
            Text(viewModel.t("overview.welcome.desc"))
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 500)
            Button {
                viewModel.startScan()
            } label: {
                Label(viewModel.t("overview.welcome.cta"), systemImage: "play.fill")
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
