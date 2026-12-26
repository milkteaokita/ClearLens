import Foundation

/// Outcome for a single item processed by `TrashCleaner`.
public enum CleanItemStatus: Sendable, Equatable {
    case trashed(trashURL: URL?)
    case blocked(reason: String)
    case failed(errorMessage: String)

    public var isSuccess: Bool {
        if case .trashed = self { return true }
        return false
    }
}

public struct CleanItemResult: Identifiable, Sendable {
    public let id: String
    public let item: ScannedItem
    public let status: CleanItemStatus

    public init(item: ScannedItem, status: CleanItemStatus) {
        self.id = item.id
        self.item = item
        self.status = status
    }
}

/// Summary report returned after executing a move-to-Trash batch.
public struct CleanReport: Identifiable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let results: [CleanItemResult]

    public init(id: UUID = UUID(), timestamp: Date = Date(), results: [CleanItemResult]) {
        self.id = id
        self.timestamp = timestamp
        self.results = results
    }

    public var trashedCount: Int {
        results.filter { $0.status.isSuccess }.count
    }

    public var blockedCount: Int {
        results.filter {
            if case .blocked = $0.status { return true }
            return false
        }.count
    }

    public var failedCount: Int {
        results.filter {
            if case .failed = $0.status { return true }
            return false
        }.count
    }

    public var totalFreedBytes: Int64 {
        results
            .filter { $0.status.isSuccess }
            .reduce(0) { $0 + $1.item.sizeBytes }
    }
}

/// Abstraction over moving a URL to Trash, allowing isolated unit testing without touching the user's real `~/.Trash`.
public typealias TrashAction = @Sendable (URL) throws -> URL?

/// Safe Trash-only cleaner that enforces `SafetyGuard` validation on every item before calling `FileManager.trashItem`.
public struct TrashCleaner: Sendable {
    private let safetyGuard: SafetyGuard
    private let trashAction: TrashAction

    public init(
        safetyGuard: SafetyGuard = SafetyGuard(),
        trashAction: @escaping TrashAction = TrashCleaner.systemTrashAction
    ) {
        self.safetyGuard = safetyGuard
        self.trashAction = trashAction
    }

    public static let systemTrashAction: TrashAction = { url in
        var resultingURL: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &resultingURL)
        return resultingURL as URL?
    }

    /// Moves all approved items to Trash, rejecting any protected/inspect-only/virtual item.
    public func moveToTrash(items: [ScannedItem], language: AppLanguage = .system) async -> CleanReport {
        let lang = language.resolved()
        return await Task.detached(priority: .userInitiated) {
            var results: [CleanItemResult] = []
            results.reserveCapacity(items.count)

            for item in items {
                let verdict = safetyGuard.validate(item: item, language: lang)
                switch verdict {
                case .blocked(let reason):
                    results.append(CleanItemResult(item: item, status: .blocked(reason: reason)))
                case .allowed:
                    guard let url = item.url else {
                        results.append(CleanItemResult(item: item, status: .blocked(reason: L10n.t("guard.no_path", lang: lang))))
                        continue
                    }
                    guard FileManager.default.fileExists(atPath: url.path) else {
                        results.append(CleanItemResult(item: item, status: .failed(errorMessage: L10n.t("clean.missing_file", lang: lang))))
                        continue
                    }
                    do {
                        let destination = try trashAction(url)
                        results.append(CleanItemResult(item: item, status: .trashed(trashURL: destination)))
                    } catch {
                        results.append(
                            CleanItemResult(
                                item: item,
                                status: .failed(errorMessage: error.localizedDescription)
                            )
                        )
                    }
                }
            }

            return CleanReport(results: results)
        }.value
    }
}
