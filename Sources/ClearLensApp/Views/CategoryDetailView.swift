import ClearLensCore
import SwiftUI

struct CategoryDetailView: View {
    @Bindable var viewModel: ScannerViewModel
    let category: StorageCategory?

    private var lang: AppLanguage { viewModel.effectiveLanguage }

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
            headerBanner
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 10)

            filterBar
                .padding(.horizontal, 18)
                .padding(.bottom, 10)

            Divider()

            if items.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(items) { item in
                            ScannedItemRowView(
                                item: item,
                                maxBytes: maxBytes,
                                language: lang,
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
                    Text(category?.title(in: lang) ?? viewModel.t("category_detail.all.title"))
                        .font(.title3.bold())
                    Text(category?.subtitle(in: lang) ?? viewModel.t("category_detail.all.subtitle"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    let total = category.map { viewModel.totalBytes(for: $0) }
                        ?? (viewModel.scanResult?.overview.scannedSystemDataBytes ?? 0)
                    Text(ByteFormatter.string(from: total))
                        .font(.title3.bold().monospacedDigit())
                    Text(viewModel.f("category_detail.count", Int64(items.count)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if let category {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(category.color)
                        .padding(.top, 1)
                    Text(viewModel.f("category_detail.why_prefix", category.whyInSystemData(in: lang)))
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
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField(viewModel.t("category_detail.search_placeholder"), text: $viewModel.searchText)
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

                Picker(viewModel.t("category_detail.sort.label"), selection: $viewModel.sortOrder) {
                    ForEach(ItemSortOrder.allCases) { order in
                        Text(order.title(in: lang)).tag(order)
                    }
                }
                .labelsHidden()
                .frame(width: 135)

                if category?.isVirtualCategory != true {
                    Button(viewModel.t("category_detail.select_safe")) {
                        viewModel.selectAllSafe(in: category)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help(viewModel.t("category_detail.select_safe_help"))
                }
            }

            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    filterPill(
                        title: viewModel.t("category_detail.filter.all"),
                        isActive: viewModel.safetyFilter == nil,
                        tint: .accentColor
                    ) {
                        viewModel.safetyFilter = nil
                    }
                    ForEach(SafetyLevel.allCases) { level in
                        filterPill(
                            title: level.displayName(in: lang),
                            isActive: viewModel.safetyFilter == level,
                            tint: level.color
                        ) {
                            viewModel.safetyFilter = (viewModel.safetyFilter == level) ? nil : level
                        }
                    }
                }

                if showsLeftoverToggle {
                    Toggle(viewModel.t("category_detail.filter.leftovers"), isOn: $viewModel.onlyPossibleLeftovers)
                        .toggleStyle(.checkbox)
                        .controlSize(.small)
                        .help(viewModel.t("category_detail.filter.leftovers_help"))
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
            Label(viewModel.f("category_detail.snapshots.header", Int64(snapshots.count)), systemImage: "clock.arrow.circlepath")
                .font(.headline)
            Text(viewModel.t("category_detail.snapshots.note"))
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
            Text(viewModel.t("category_detail.empty.title"))
                .font(.headline)
            Text(viewModel.t("category_detail.empty.desc"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
    }
}

struct ScannedItemRowView: View {
    let item: ScannedItem
    let maxBytes: Int64
    let language: AppLanguage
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
            if item.isSelectableForTrash {
                Button(action: onToggleTrashSelection) {
                    Image(systemName: isSelectedForTrash ? "checkmark.square.fill" : "square")
                        .font(.system(size: 17))
                        .foregroundStyle(isSelectedForTrash ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
                .help(L10n.t(isSelectedForTrash ? "row.remove_from_queue" : "row.add_to_queue", lang: language))
            } else {
                Image(systemName: "lock.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary.opacity(0.75))
                    .frame(width: 17)
                    .help(L10n.t("row.locked_help", lang: language))
            }

            ItemIconView(item: item, size: 30)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.body.weight(.medium))
                        .lineLimit(1)

                    if showCategoryTag {
                        Text(item.category.title(in: language))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(item.category.color)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(item.category.color.opacity(0.13), in: Capsule())
                    }

                    if item.isAppInstalled == false {
                        Text(L10n.t("row.leftover_badge", lang: language))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.purple)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Color.purple.opacity(0.12), in: Capsule())
                            .help(L10n.t("row.leftover_help", lang: language))
                    }

                    if item.accessDeniedCount > 0 {
                        Image(systemName: "lock.trianglebadge.exclamationmark.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .help(L10n.f("row.denied_help", lang: language, Int64(item.accessDeniedCount)))
                    }
                }

                HStack(spacing: 8) {
                    Text(item.subtitle ?? item.displayPath(in: language))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    if item.fileCount > 0 {
                        Text(L10n.f("row.file_count", lang: language, item.fileCount.formatted()))
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            Spacer(minLength: 8)

            if !item.isVirtual && item.url != nil {
                HStack(spacing: 6) {
                    Button(action: onOpenSubfolders) {
                        Image(systemName: "folder.badge.questionmark")
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.borderless)
                    .help(L10n.t("row.inspect_subfolders_help", lang: language))

                    Button(action: onRevealInFinder) {
                        Image(systemName: "arrow.up.forward.square")
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.borderless)
                    .help(L10n.t("row.reveal_finder_help", lang: language))
                }
                .opacity(isHovered || isInspected ? 1 : 0.35)
            }

            SafetyBadge(level: item.safetyLevel, language: language, compact: true)

            VStack(alignment: .trailing, spacing: 4) {
                Text(item.sizeBytes > 0
                    ? ByteFormatter.string(from: item.sizeBytes)
                    : (item.isVirtual ? L10n.t("row.system_managed", lang: language) : "0 B"))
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
