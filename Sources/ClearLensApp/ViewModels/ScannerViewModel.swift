import AppKit
import ClearLensCore
import Foundation
import Observation

public enum SidebarDestination: Hashable {
    case overview
    case allItems
    case category(StorageCategory)
    case history
}

public enum ItemSortOrder: String, CaseIterable, Identifiable {
    case sizeDescending
    case nameAscending
    case lastModifiedDescending

    public var id: String { rawValue }

    public func title(in language: AppLanguage) -> String {
        switch self {
        case .sizeDescending: return L10n.t("category_detail.sort.size", lang: language)
        case .nameAscending: return L10n.t("category_detail.sort.name", lang: language)
        case .lastModifiedDescending: return L10n.t("category_detail.sort.modified", lang: language)
        }
    }
}

@MainActor
@Observable
public final class ScannerViewModel {
    // MARK: - Language Preference
    public var selectedLanguage: AppLanguage {
        didSet {
            guard selectedLanguage != oldValue else { return }
            L10n.savePreference(selectedLanguage)
            relocalizeCurrentResult()
        }
    }

    public var effectiveLanguage: AppLanguage {
        selectedLanguage.resolved()
    }

    public var systemResolvedLanguage: AppLanguage {
        AppLanguage.resolveSystemLanguage()
    }

    // MARK: - Navigation & Selection
    public var destination: SidebarDestination = .overview
    public var inspectedItemID: String?
    public var isInspectorPresented: Bool = true
    public var selectedItemIDs: Set<String> = []

    // MARK: - Scan State
    public var isScanning: Bool = false
    public var progress: ScanProgress?
    public var scanResult: ScanResult?
    public var dismissPermissionBanner: Bool = false

    // MARK: - Filtering & Sorting
    public var searchText: String = ""
    public var safetyFilter: SafetyLevel? = nil
    public var sortOrder: ItemSortOrder = .sizeDescending
    public var onlyPossibleLeftovers: Bool = false

    // MARK: - Clean Workflow
    public var showingConfirmationSheet: Bool = false
    public var isCleaning: Bool = false
    public var latestCleanReport: CleanReport?
    public var cleanHistory: [CleanReport] = []

    // MARK: - Subfolder Drill-Down
    public var subfolderRootItem: ScannedItem?
    public var subfolderBreadcrumbs: [URL] = []
    public var subfolderEntries: [SubfolderEntry] = []
    public var isLoadingSubfolders: Bool = false

    private let scanner: SystemDataScanner
    private let cleaner: TrashCleaner
    private var scanTask: Task<Void, Never>?
    private var subfolderTask: Task<Void, Never>?

    public init(
        scanner: SystemDataScanner = SystemDataScanner(),
        cleaner: TrashCleaner = TrashCleaner()
    ) {
        self.selectedLanguage = L10n.savedPreference()
        self.scanner = scanner
        self.cleaner = cleaner
    }

    // MARK: - Localization Helpers

    public func t(_ key: String) -> String {
        L10n.t(key, lang: effectiveLanguage)
    }

    public func f(_ key: String, _ args: CVarArg...) -> String {
        let template = L10n.t(key, lang: effectiveLanguage)
        return String(format: template, locale: effectiveLanguage.locale, arguments: args)
    }

    public func labelForLanguageOption(_ option: AppLanguage) -> String {
        if option == .system {
            return f("lang.system_auto_detail", systemResolvedLanguage.nativeDisplayName)
        }
        return option.nativeDisplayName
    }

    private func relocalizeCurrentResult() {
        guard let current = scanResult else { return }
        let updated = scanner.relocalize(result: current, to: effectiveLanguage)
        self.scanResult = updated
        if let root = subfolderRootItem,
           let refreshed = updated.items.first(where: { $0.id == root.id }) {
            self.subfolderRootItem = refreshed
        }
    }

    // MARK: - Computed Properties

    public var currentNavigationTitle: String {
        switch destination {
        case .overview:
            return t("nav.overview")
        case .allItems:
            return t("nav.all_items")
        case .category(let category):
            return category.title(in: effectiveLanguage)
        case .history:
            return t("nav.history")
        }
    }

    public var allItems: [ScannedItem] {
        scanResult?.items ?? []
    }

    public var inspectedItem: ScannedItem? {
        guard let id = inspectedItemID else { return nil }
        return allItems.first(where: { $0.id == id })
    }

    public var selectedItems: [ScannedItem] {
        allItems.filter { selectedItemIDs.contains($0.id) && $0.isSelectableForTrash }
            .sorted { $0.sizeBytes > $1.sizeBytes }
    }

    public var selectedTotalBytes: Int64 {
        selectedItems.reduce(0) { $0 + $1.sizeBytes }
    }

    public var selectedSafeCount: Int {
        selectedItems.filter { $0.safetyLevel == .safe }.count
    }

    public var selectedCautionCount: Int {
        selectedItems.filter { $0.safetyLevel == .caution }.count
    }

    public var topOffenders: [ScannedItem] {
        allItems
            .filter { !$0.isVirtual && $0.sizeBytes > 0 }
            .prefix(10)
            .map { $0 }
    }

    public func totalBytes(for category: StorageCategory) -> Int64 {
        scanResult?.categoryTotals[category] ?? 0
    }

    public func itemCount(for category: StorageCategory) -> Int {
        allItems.filter { $0.category == category }.count
    }

    public func filteredItems(for category: StorageCategory?) -> [ScannedItem] {
        var list = category.map { cat in
            allItems.filter { $0.category == cat }
        } ?? allItems

        if let safetyFilter {
            list = list.filter { $0.safetyLevel == safetyFilter }
        }

        if onlyPossibleLeftovers {
            list = list.filter { $0.isAppInstalled == false }
        }

        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            list = list.filter { item in
                item.name.localizedCaseInsensitiveContains(trimmed)
                    || (item.subtitle?.localizedCaseInsensitiveContains(trimmed) ?? false)
                    || item.displayPath(in: effectiveLanguage).localizedCaseInsensitiveContains(trimmed)
                    || item.explanation.localizedCaseInsensitiveContains(trimmed)
            }
        }

        switch sortOrder {
        case .sizeDescending:
            list.sort { $0.sizeBytes > $1.sizeBytes }
        case .nameAscending:
            list.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .lastModifiedDescending:
            list.sort { ($0.lastModified ?? .distantPast) > ($1.lastModified ?? .distantPast) }
        }

        return list
    }

    // MARK: - Scan Lifecycle

    public func startScan() {
        scanTask?.cancel()
        isScanning = true
        let lang = effectiveLanguage
        progress = ScanProgress(
            completedSteps: 0,
            totalSteps: 8,
            currentStage: L10n.t("scan.stage.analyzing", lang: lang),
            discoveredBytes: 0
        )

        let scannerRef = self.scanner
        scanTask = Task {
            let result = await scannerRef.scan(language: lang) { [weak self] update in
                Task { @MainActor in
                    self?.progress = update
                }
            }
            guard !Task.isCancelled else { return }
            let finalResult = (self.effectiveLanguage == lang)
                ? result
                : scannerRef.relocalize(result: result, to: self.effectiveLanguage)
            self.scanResult = finalResult
            self.isScanning = false
            let validIDs = Set(finalResult.items.filter(\.isSelectableForTrash).map(\.id))
            self.selectedItemIDs.formIntersection(validIDs)
            if self.inspectedItemID == nil || !finalResult.items.contains(where: { $0.id == self.inspectedItemID }) {
                self.inspectedItemID = finalResult.items.first(where: { !$0.isVirtual })?.id
            }
        }
    }

    public func cancelScan() {
        scanTask?.cancel()
        isScanning = false
    }

    // MARK: - Selection Helpers

    public func isSelected(_ item: ScannedItem) -> Bool {
        selectedItemIDs.contains(item.id)
    }

    public func toggleSelection(for item: ScannedItem) {
        guard item.isSelectableForTrash else { return }
        if selectedItemIDs.contains(item.id) {
            selectedItemIDs.remove(item.id)
        } else {
            selectedItemIDs.insert(item.id)
        }
    }

    public func selectAllSafe(in category: StorageCategory? = nil) {
        let targets = (category == nil ? allItems : allItems.filter { $0.category == category })
            .filter { $0.safetyLevel == .safe && $0.isSelectableForTrash }
        for item in targets {
            selectedItemIDs.insert(item.id)
        }
    }

    public func clearSelection() {
        selectedItemIDs.removeAll()
    }

    public func inspect(_ item: ScannedItem) {
        inspectedItemID = item.id
        isInspectorPresented = true
    }

    // MARK: - Trash Cleanup Execution

    public func confirmAndMoveSelectedToTrash() {
        let targets = selectedItems
        guard !targets.isEmpty else { return }
        showingConfirmationSheet = false
        isCleaning = true

        let cleanerRef = self.cleaner
        let lang = effectiveLanguage
        Task {
            let report = await cleanerRef.moveToTrash(items: targets, language: lang)
            self.isCleaning = false
            self.latestCleanReport = report
            self.cleanHistory.insert(report, at: 0)

            let succeededIDs = Set(
                report.results
                    .filter { $0.status.isSuccess }
                    .map(\.item.id)
            )
            self.selectedItemIDs.subtract(succeededIDs)
            self.applyCleanedItemsLocally(removedIDs: succeededIDs, freedBytes: report.totalFreedBytes)
        }
    }

    private func applyCleanedItemsLocally(removedIDs: Set<String>, freedBytes: Int64) {
        guard let current = scanResult, !removedIDs.isEmpty else { return }
        let remainingItems = current.items.filter { !removedIDs.contains($0.id) }

        var newTotals: [StorageCategory: Int64] = [:]
        for cat in StorageCategory.allCases {
            newTotals[cat] = 0
        }
        for item in remainingItems {
            newTotals[item.category, default: 0] += item.sizeBytes
        }

        let nonVirtual = remainingItems.filter { !$0.isVirtual }
        let scannedTotal = nonVirtual.reduce(0) { $0 + $1.sizeBytes }
        let safeBytes = nonVirtual.filter { $0.safetyLevel == .safe }.reduce(0) { $0 + $1.sizeBytes }
        let cautionBytes = nonVirtual.filter { $0.safetyLevel == .caution }.reduce(0) { $0 + $1.sizeBytes }
        let inspectBytes = nonVirtual.filter { $0.safetyLevel == .inspectOnly }.reduce(0) { $0 + $1.sizeBytes }

        let prev = current.overview
        let updatedOverview = DiskOverview(
            volumeName: prev.volumeName,
            totalCapacityBytes: prev.totalCapacityBytes,
            availableBytes: prev.availableBytes,
            importantAvailableBytes: prev.importantAvailableBytes,
            purgeableBytes: prev.purgeableBytes,
            physicalUsedBytes: prev.physicalUsedBytes,
            effectiveUsedBytes: prev.effectiveUsedBytes,
            scannedSystemDataBytes: scannedTotal,
            safeCleanableBytes: safeBytes,
            cautionCleanableBytes: cautionBytes,
            inspectOnlyBytes: inspectBytes,
            hasFullDiskAccess: prev.hasFullDiskAccess,
            localSnapshotCount: prev.localSnapshotCount,
            accessDeniedTotalCount: nonVirtual.reduce(0) { $0 + $1.accessDeniedCount },
            scannedAt: prev.scannedAt
        )

        self.scanResult = ScanResult(
            overview: updatedOverview,
            items: remainingItems,
            categoryTotals: newTotals,
            localSnapshots: current.localSnapshots
        )

        if let currentInspected = inspectedItemID, removedIDs.contains(currentInspected) {
            inspectedItemID = remainingItems.first(where: { !$0.isVirtual })?.id
        }
        _ = freedBytes
    }

    // MARK: - Subfolder Inspector

    public func openSubfolderInspector(for item: ScannedItem) {
        guard let url = item.url else { return }
        subfolderRootItem = item
        subfolderBreadcrumbs = [url]
        loadSubfolders(at: url)
    }

    public func navigateSubfolder(to url: URL) {
        if let existingIndex = subfolderBreadcrumbs.firstIndex(of: url) {
            subfolderBreadcrumbs = Array(subfolderBreadcrumbs.prefix(through: existingIndex))
        } else {
            subfolderBreadcrumbs.append(url)
        }
        loadSubfolders(at: url)
    }

    public func closeSubfolderInspector() {
        subfolderTask?.cancel()
        subfolderRootItem = nil
        subfolderBreadcrumbs = []
        subfolderEntries = []
        isLoadingSubfolders = false
    }

    private func loadSubfolders(at url: URL) {
        subfolderTask?.cancel()
        isLoadingSubfolders = true
        subfolderEntries = []
        let scannerRef = self.scanner
        subfolderTask = Task {
            let entries = await scannerRef.inspectSubfolders(of: url, limit: 80)
            guard !Task.isCancelled else { return }
            self.subfolderEntries = entries
            self.isLoadingSubfolders = false
        }
    }

    // MARK: - System Integration

    public func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    public func openTrashInFinder() {
        let trashURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        NSWorkspace.shared.open(trashURL)
    }

    public func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    public func openSystemLanguageSettings() {
        // Opens macOS System Settings → General → Language & Region (supports per-app language override)
        let urls = [
            "x-apple.systempreferences:com.apple.Localization-Settings.extension",
            "x-apple.systempreferences:com.apple.preference.language"
        ]
        for raw in urls {
            if let url = URL(string: raw), NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    public func copyToClipboard(_ value: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(value, forType: .string)
    }
}
