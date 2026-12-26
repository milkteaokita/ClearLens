import ClearLensCore
import SwiftUI

struct CategoryDetailView: View {
    @Bindable var viewModel: ScannerViewModel
    let category: StorageCategory?

    private var items: [ScannedItem] {
        viewModel.filteredItems(for: category)
    }

    private var maxBytes: Int64 {
        max(1, items.map(\.sizeBytes).max() ?? 1)
    }

    private var showsLeftoverToggle: Bool {
        guard let category else { return true }
        return category == .appCaches || category == .applicationSupport || category == .appContainers
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header & Explanation Card
            headerBanner
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 10)

            // Filter & Controls Bar
            filterBar
                .padding(.horizontal, 18)
                .padding(.bottom, 10)

            Divider()

            // Main Scrollable List
            if items.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(items) { item in
                            ScannedItemRowView(
                                item: item,
                                maxBytes: maxBytes,
                                isSelectedForTrash: viewModel.isSelected(item),
                                isInspected: viewModel.inspectedItemID == item.id,
                                showCategoryTag: category == nil,
                                onToggleTrashSelection: { viewModel.toggleSelection(for: item) },
                                onInspect: { viewModel.inspect(item) },
                                onOpenSubfolders: { viewModel.openSubfolderInspector(for: item) },
                                onRevealInFinder: {
                                    if let url = item.url { viewModel.revealInFinder(url) }
                                }
                            )
                            Divider().padding(.leading, 48)
                        }

                        // Extra detailed list for Time Machine local snapshots when viewing that category
                        if category == .snapshotsAndPurgeable,
                           let snapshots = viewModel.scanResult?.localSnapshots,
                           !snapshots.isEmpty {
                            snapshotDetailList(snapshots: snapshots)
                                .padding(18)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                }
                .id(category?.rawValue ?? "__all__")
            }
        }
    }

    private var headerBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill((category?.color ?? .accentColor).opacity(0.16))
                        .frame(width: 40, height: 40)
                    Image(systemName: category?.sfSymbol ?? "square.grid.2x2.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(category?.color ?? .accentColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(category?.title ?? "全部系統資料項目")
                        .font(.title3.bold())
                    Text(category?.subtitle ?? "跨所有類別的完整「系統資料 / 其他」細項清單（已自動排除重疊路徑）")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    let total = category.map { viewModel.totalBytes(for: $0) }
                        ?? (viewModel.scanResult?.overview.scannedSystemDataBytes ?? 0)
                    Text(ByteFormatter.string(from: total))
                        .font(.title3.bold().monospacedDigit())
                    Text("共 \(items.count) 個項目")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if let category {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(category.color)
                        .padding(.top, 1)
                    Text("為何被歸在「系統資料」：\(category.whyInSystemData)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }

    private var filterBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Row 1: Flexible search + sort + quick safe select (stable min width across all categories)
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("搜尋名稱、路徑或說明…", text: $viewModel.searchText)
                        .textFieldStyle(.plain)
                    if !viewModel.searchText.isEmpty {
                        Button {
                            viewModel.searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .frame(minWidth: 140, maxWidth: .infinity)

                Picker("排序", selection: $viewModel.sortOrder) {
                    ForEach(ItemSortOrder.allCases) { order in
                        Text(order.title).tag(order)
                    }
                }
                .labelsHidden()
                .frame(width: 120)

                if category?.isVirtualCategory != true {
                    Button("勾選安全項目") {
                        viewModel.selectAllSafe(in: category)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("自動勾選本分類中所有標示為「安全可清」的項目")
                }
            }

            // Row 2: Safety filter pills + leftover toggle
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    filterPill(title: "全部", isActive: viewModel.safetyFilter == nil, tint: .accentColor) {
                        viewModel.safetyFilter = nil
                    }
                    ForEach(SafetyLevel.allCases) { level in
                        filterPill(title: level.displayName, isActive: viewModel.safetyFilter == level, tint: level.color) {
                            viewModel.safetyFilter = (viewModel.safetyFilter == level) ? nil : level
                        }
                    }
                }

                if showsLeftoverToggle {
                    Toggle("僅看疑似殘留", isOn: $viewModel.onlyPossibleLeftovers)
                        .toggleStyle(.checkbox)
                        .controlSize(.small)
                        .help("僅顯示未在「應用程式」中偵測到對應主程式的資料夾")
                }

                Spacer(minLength: 0)
            }
        }
    }

    private func filterPill(title: String, isActive: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(isActive ? .semibold : .regular))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .foregroundStyle(isActive ? .white : .primary)
                .background(
                    isActive ? tint : Color.primary.opacity(0.06),
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }

    private func snapshotDetailList(snapshots: [LocalSnapshotInfo]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("偵測到的 Time Machine 本機快照清單（\(snapshots.count) 份）", systemImage: "clock.arrow.circlepath")
                .font(.headline)
            Text("以下快照由 macOS APFS 檔案系統維護，屬於唯讀檢視資訊。建議接上備份硬碟或使用終端機 `tmutil thinlocalsnapshots /` 由系統安全管理。")
                .font(.caption)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 6) {
                ForEach(snapshots) { snap in
                    HStack {
                        Image(systemName: "camera.metering.center.weighted")
                            .foregroundStyle(.indigo)
                        Text(snap.formattedDate)
                            .font(.subheadline.monospacedDigit().weight(.medium))
                        Text(snap.rawName)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                    }
                    .padding(.vertical, 4)
                }
            }
            .padding(12)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "tray")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)
            Text("此條件下沒有符合的項目")
                .font(.headline)
            Text("可嘗試切換安全分級篩選、清空搜尋關鍵字，或點擊「重新掃描」。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
    }
}

/// Reusable high-density item row shared by Overview Top 10 and CategoryDetailView.
struct ScannedItemRowView: View {
    let item: ScannedItem
    let maxBytes: Int64
    let isSelectedForTrash: Bool
    let isInspected: Bool
    let showCategoryTag: Bool
    let onToggleTrashSelection: () -> Void
    let onInspect: () -> Void
    let onOpenSubfolders: () -> Void
    let onRevealInFinder: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 12) {
            // Checkbox or Lock indicator
            if item.isSelectableForTrash {
                Button(action: onToggleTrashSelection) {
                    Image(systemName: isSelectedForTrash ? "checkmark.square.fill" : "square")
                        .font(.system(size: 17))
                        .foregroundStyle(isSelectedForTrash ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
                .help(isSelectedForTrash ? "從清理清單移除" : "加入清理清單（移至垃圾桶）")
            } else {
                Image(systemName: "lock.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary.opacity(0.75))
                    .frame(width: 17)
                    .help("此項目為「僅供檢視」，受防呆保護不可直接清理")
            }

            // Real App / Folder Icon
            ItemIconView(item: item, size: 30)

            // Main Info Column
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.body.weight(.medium))
                        .lineLimit(1)

                    if showCategoryTag {
                        Text(item.category.title)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(item.category.color)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(item.category.color.opacity(0.13), in: Capsule())
                    }

                    if item.isAppInstalled == false {
                        Text("疑似殘留")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.purple)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Color.purple.opacity(0.12), in: Capsule())
                            .help("未於「應用程式」資料夾中找到對應主程式")
                    }

                    if item.accessDeniedCount > 0 {
                        Image(systemName: "lock.trianglebadge.exclamationmark.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .help("有 \(item.accessDeniedCount) 個子目錄因權限限制未能讀取，大小可能低估")
                    }
                }

                HStack(spacing: 8) {
                    Text(item.subtitle ?? item.displayPath)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    if item.fileCount > 0 {
                        Text("· \(item.fileCount.formatted()) 個檔案")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            Spacer(minLength: 8)

            // Quick Actions on Hover
            if !item.isVirtual && item.url != nil {
                HStack(spacing: 6) {
                    Button(action: onOpenSubfolders) {
                        Image(systemName: "folder.badge.questionmark")
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.borderless)
                    .help("展開內部子資料夾佔用分布")

                    Button(action: onRevealInFinder) {
                        Image(systemName: "arrow.up.forward.square")
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.borderless)
                    .help("在 Finder 中顯示")
                }
                .opacity(isHovered || isInspected ? 1 : 0.35)
            }

            // Safety Level Badge
            SafetyBadge(level: item.safetyLevel, compact: true)

            // Size + Relative Bar
            VStack(alignment: .trailing, spacing: 4) {
                Text(item.sizeBytes > 0 ? ByteFormatter.string(from: item.sizeBytes) : (item.isVirtual ? "系統管理" : "0 B"))
                    .font(.body.weight(.semibold).monospacedDigit())
                    .frame(minWidth: 74, alignment: .trailing)

                GeometryReader { geo in
                    let ratio = item.sizeBytes > 0 ? min(1.0, max(0.03, Double(item.sizeBytes) / Double(maxBytes))) : 0
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.08))
                        Capsule()
                            .fill(item.safetyLevel.color.opacity(0.75))
                            .frame(width: geo.size.width * ratio)
                    }
                }
                .frame(width: 74, height: 4)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isInspected ? Color.accentColor.opacity(0.11) : (isHovered ? Color.primary.opacity(0.04) : Color.clear))
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture {
            onInspect()
        }
    }
}
