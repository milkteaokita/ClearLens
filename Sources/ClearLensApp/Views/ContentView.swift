import ClearLensCore
import SwiftUI

struct ContentView: View {
    @Bindable var viewModel: ScannerViewModel
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(viewModel: viewModel)
                .navigationSplitViewColumnWidth(min: 220, ideal: 255, max: 310)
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
                        Label(viewModel.t("toolbar.limited_access"), systemImage: "lock.shield")
                            .foregroundStyle(.orange)
                    }
                    .help(viewModel.t("toolbar.limited_access_help"))
                }

                // Live Language Switcher Menu (Auto / In-App / macOS System Settings)
                Menu {
                    Button {
                        viewModel.selectedLanguage = .system
                    } label: {
                        HStack {
                            Text(viewModel.labelForLanguageOption(.system))
                            if viewModel.selectedLanguage == .system {
                                Image(systemName: "checkmark")
                            }
                        }
                    }

                    Divider()

                    ForEach(AppLanguage.concreteLanguages) { lang in
                        Button {
                            viewModel.selectedLanguage = lang
                        } label: {
                            HStack {
                                Text(lang.nativeDisplayName)
                                if viewModel.selectedLanguage == lang {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }

                    Divider()

                    Button {
                        viewModel.openSystemLanguageSettings()
                    } label: {
                        Label(viewModel.t("app.menu.system_language_settings"), systemImage: "gear")
                    }
                } label: {
                    Label(viewModel.effectiveLanguage.nativeDisplayName, systemImage: "globe")
                }
                .help(viewModel.t("toolbar.language_help"))

                Button {
                    viewModel.isInspectorPresented.toggle()
                } label: {
                    Label(viewModel.t("toolbar.inspector"), systemImage: "sidebar.right")
                }
                .help(viewModel.t("toolbar.inspector_help"))
            }
        }
        .sheet(isPresented: $viewModel.showingConfirmationSheet) {
            CleanConfirmationSheet(viewModel: viewModel)
        }
        .sheet(item: $viewModel.latestCleanReport) { report in
            CleanResultSheet(
                report: report,
                language: viewModel.effectiveLanguage,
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
                        Text(viewModel.t("toolbar.cleaning_overlay"))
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

    private var bottomSelectionBar: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(viewModel.f("bar.selected_count", Int64(viewModel.selectedItems.count)))
                        .font(.headline)
                    Text("·")
                        .foregroundStyle(.secondary)
                    Text(viewModel.f("bar.estimated_free", ByteFormatter.string(from: viewModel.selectedTotalBytes)))
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(Color.accentColor)
                }

                HStack(spacing: 10) {
                    if viewModel.selectedSafeCount > 0 {
                        Label(
                            viewModel.f("bar.safe_count", Int64(viewModel.selectedSafeCount)),
                            systemImage: SafetyLevel.safe.sfSymbol
                        )
                        .font(.caption)
                        .foregroundStyle(SafetyLevel.safe.color)
                    }
                    if viewModel.selectedCautionCount > 0 {
                        Label(
                            viewModel.f("bar.caution_count", Int64(viewModel.selectedCautionCount)),
                            systemImage: SafetyLevel.caution.sfSymbol
                        )
                        .font(.caption)
                        .foregroundStyle(SafetyLevel.caution.color)
                    }
                    Text(viewModel.t("bar.trash_note"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Button(viewModel.t("bar.clear")) {
                viewModel.clearSelection()
            }
            .buttonStyle(.bordered)

            Button {
                viewModel.showingConfirmationSheet = true
            } label: {
                Label(viewModel.t("bar.review_trash"), systemImage: "trash")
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

private struct SidebarView: View {
    @Bindable var viewModel: ScannerViewModel

    private var lang: AppLanguage { viewModel.effectiveLanguage }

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
                Section(viewModel.t("sidebar.section.overview")) {
                    sidebarRow(
                        title: viewModel.t("sidebar.item.overview"),
                        symbol: "chart.bar.doc.horizontal.fill",
                        tint: .accentColor,
                        trailingText: viewModel.scanResult.map {
                            ByteFormatter.string(from: $0.overview.scannedSystemDataBytes)
                        }
                    )
                    .tag(SidebarDestination.overview)

                    sidebarRow(
                        title: viewModel.t("sidebar.item.all_items"),
                        symbol: "list.bullet.rectangle.portrait",
                        tint: .secondary,
                        trailingText: viewModel.allItems.isEmpty ? nil : "\(viewModel.allItems.count)"
                    )
                    .tag(SidebarDestination.allItems)
                }

                Section(viewModel.t("sidebar.section.breakdown")) {
                    ForEach(StorageCategory.allCases, id: \.sidebarDestination) { category in
                        sidebarRow(
                            title: category.title(in: lang),
                            symbol: category.sfSymbol,
                            tint: category.color,
                            trailingText: categoryTrailingText(for: category)
                        )
                        .tag(category.sidebarDestination)
                    }
                }

                Section(viewModel.t("sidebar.section.safety")) {
                    sidebarRow(
                        title: viewModel.t("sidebar.item.history"),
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
                    Text(viewModel.t("sidebar.footer.title"))
                        .font(.caption.weight(.medium))
                }
                Text(viewModel.t("sidebar.footer.subtitle"))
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
            return viewModel.f("sidebar.snapshots_count", Int64(snapCount))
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

private struct ToolbarScanControlView: View {
    @Bindable var viewModel: ScannerViewModel

    var body: some View {
        if viewModel.isScanning {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(viewModel.progress?.currentStage ?? viewModel.t("toolbar.scanning_fallback"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(width: 190, alignment: .leading)
                Button(viewModel.t("toolbar.stop")) {
                    viewModel.cancelScan()
                }
                .controlSize(.small)
            }
        } else {
            Button {
                viewModel.startScan()
            } label: {
                Label(viewModel.t("toolbar.rescan"), systemImage: "arrow.clockwise")
            }
            .help(viewModel.t("toolbar.rescan_help"))
        }
    }
}
