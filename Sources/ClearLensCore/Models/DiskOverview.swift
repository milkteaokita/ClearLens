import Foundation

/// High-level disk capacity and "System Data / Other" summary for the boot volume.
public struct DiskOverview: Sendable {
    public let volumeName: String
    public let totalCapacityBytes: Int64
    /// Strictly free bytes on APFS (excluding purgeable space).
    public let availableBytes: Int64
    /// Free + purgeable bytes (matches Finder / macOS available for important usage).
    public let importantAvailableBytes: Int64
    /// Purgeable space that macOS can reclaim on demand (including APFS snapshots / evictable caches).
    public let purgeableBytes: Int64
    /// Physical used bytes (`total - available`).
    public let physicalUsedBytes: Int64
    /// Effective used bytes excluding purgeable (`total - importantAvailable`).
    public let effectiveUsedBytes: Int64
    /// Sum of all deduplicated non-virtual items scanned across "System Data / Other" locations.
    public let scannedSystemDataBytes: Int64
    public let safeCleanableBytes: Int64
    public let cautionCleanableBytes: Int64
    public let inspectOnlyBytes: Int64
    public let hasFullDiskAccess: Bool
    public let localSnapshotCount: Int
    public let accessDeniedTotalCount: Int
    public let scannedAt: Date

    public init(
        volumeName: String,
        totalCapacityBytes: Int64,
        availableBytes: Int64,
        importantAvailableBytes: Int64,
        purgeableBytes: Int64,
        physicalUsedBytes: Int64,
        effectiveUsedBytes: Int64,
        scannedSystemDataBytes: Int64,
        safeCleanableBytes: Int64,
        cautionCleanableBytes: Int64,
        inspectOnlyBytes: Int64,
        hasFullDiskAccess: Bool,
        localSnapshotCount: Int,
        accessDeniedTotalCount: Int,
        scannedAt: Date = Date()
    ) {
        self.volumeName = volumeName
        self.totalCapacityBytes = totalCapacityBytes
        self.availableBytes = availableBytes
        self.importantAvailableBytes = importantAvailableBytes
        self.purgeableBytes = purgeableBytes
        self.physicalUsedBytes = physicalUsedBytes
        self.effectiveUsedBytes = effectiveUsedBytes
        self.scannedSystemDataBytes = scannedSystemDataBytes
        self.safeCleanableBytes = safeCleanableBytes
        self.cautionCleanableBytes = cautionCleanableBytes
        self.inspectOnlyBytes = inspectOnlyBytes
        self.hasFullDiskAccess = hasFullDiskAccess
        self.localSnapshotCount = localSnapshotCount
        self.accessDeniedTotalCount = accessDeniedTotalCount
        self.scannedAt = scannedAt
    }

    public var usedFraction: Double {
        guard totalCapacityBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(physicalUsedBytes) / Double(totalCapacityBytes)))
    }
}

/// Real-time progress snapshot emitted while scanning.
public struct ScanProgress: Sendable {
    public let completedSteps: Int
    public let totalSteps: Int
    public let currentStage: String
    public let discoveredBytes: Int64

    public init(completedSteps: Int, totalSteps: Int, currentStage: String, discoveredBytes: Int64) {
        self.completedSteps = completedSteps
        self.totalSteps = totalSteps
        self.currentStage = currentStage
        self.discoveredBytes = discoveredBytes
    }

    public var fraction: Double {
        guard totalSteps > 0 else { return 0 }
        return min(1.0, max(0.0, Double(completedSteps) / Double(totalSteps)))
    }
}

/// Complete output of a System Data scan.
public struct ScanResult: Sendable {
    public let overview: DiskOverview
    public let items: [ScannedItem]
    public let categoryTotals: [StorageCategory: Int64]
    public let localSnapshots: [LocalSnapshotInfo]

    public init(
        overview: DiskOverview,
        items: [ScannedItem],
        categoryTotals: [StorageCategory: Int64],
        localSnapshots: [LocalSnapshotInfo]
    ) {
        self.overview = overview
        self.items = items
        self.categoryTotals = categoryTotals
        self.localSnapshots = localSnapshots
    }

    public func items(in category: StorageCategory) -> [ScannedItem] {
        items
            .filter { $0.category == category }
            .sorted { $0.sizeBytes > $1.sizeBytes }
    }
}

/// Parsed metadata for a single Time Machine APFS local snapshot.
public struct LocalSnapshotInfo: Identifiable, Hashable, Sendable {
    public let id: String
    public let rawName: String
    public let formattedDate: String

    public init(rawName: String, formattedDate: String) {
        self.id = rawName
        self.rawName = rawName
        self.formattedDate = formattedDate
    }
}
