import ClearLensCore
import Foundation
import Testing

@Suite("TrashCleaner Tests")
struct TrashCleanerTests {
    @Test("Moves vetted items to isolated mock Trash and blocks protected/inspectOnly items")
    func movesSafeAndBlocksProtected() async throws {
        let fm = FileManager.default
        let sandbox = fm.temporaryDirectory.appendingPathComponent("ClearLensCleaner-\(UUID().uuidString)")
        let mockTrash = sandbox.appendingPathComponent("MockTrash")
        let home = sandbox.appendingPathComponent("Home")
        defer { try? fm.removeItem(at: sandbox) }

        let cacheTarget = home.appendingPathComponent("Library/Caches/com.example.TempCache")
        let protectedTarget = home.appendingPathComponent("Library/Keychains/login.keychain-db")
        let inspectOnlyTarget = home.appendingPathComponent("Library/Caches/com.example.Locked")

        try fm.createDirectory(at: mockTrash, withIntermediateDirectories: true)
        try fm.createDirectory(at: cacheTarget, withIntermediateDirectories: true)
        try fm.createDirectory(at: protectedTarget.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.createDirectory(at: inspectOnlyTarget, withIntermediateDirectories: true)

        try Data(repeating: 1, count: 16_384).write(to: cacheTarget.appendingPathComponent("data.bin"))
        try Data(repeating: 2, count: 4_096).write(to: protectedTarget)
        try Data(repeating: 3, count: 4_096).write(to: inspectOnlyTarget.appendingPathComponent("keep.bin"))

        let guardEngine = SafetyGuard(homeDirectory: home)
        let cleaner = TrashCleaner(safetyGuard: guardEngine) { sourceURL in
            let dest = mockTrash.appendingPathComponent(sourceURL.lastPathComponent)
            try FileManager.default.moveItem(at: sourceURL, to: dest)
            return dest
        }

        let safeItem = ScannedItem(
            id: cacheTarget.path,
            name: "Temp Cache",
            url: cacheTarget,
            category: .appCaches,
            sizeBytes: 16_384,
            safetyLevel: .safe,
            explanation: "",
            whySystemData: "",
            removalImpact: ""
        )

        // Even if someone forcibly marks a Keychain file as `.safe`, SafetyGuard must still block it!
        let sneakyProtectedItem = ScannedItem(
            id: protectedTarget.path,
            name: "Keychain",
            url: protectedTarget,
            category: .appCaches,
            sizeBytes: 4_096,
            safetyLevel: .safe,
            explanation: "",
            whySystemData: "",
            removalImpact: ""
        )

        let inspectOnlyItem = ScannedItem(
            id: inspectOnlyTarget.path,
            name: "Inspect Only",
            url: inspectOnlyTarget,
            category: .systemAndShared,
            sizeBytes: 4_096,
            safetyLevel: .inspectOnly,
            explanation: "",
            whySystemData: "",
            removalImpact: ""
        )

        let report = await cleaner.moveToTrash(items: [safeItem, sneakyProtectedItem, inspectOnlyItem])

        #expect(report.trashedCount == 1)
        #expect(report.blockedCount == 2)
        #expect(report.failedCount == 0)
        #expect(report.totalFreedBytes == 16_384)

        // Verify disk side effects
        #expect(!fm.fileExists(atPath: cacheTarget.path))
        #expect(fm.fileExists(atPath: mockTrash.appendingPathComponent("com.example.TempCache").path))
        #expect(fm.fileExists(atPath: protectedTarget.path))
        #expect(fm.fileExists(atPath: inspectOnlyTarget.path))
    }
}
