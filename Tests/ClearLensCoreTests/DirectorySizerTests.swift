import ClearLensCore
import Foundation
import Testing

@Suite("DirectorySizer Tests")
struct DirectorySizerTests {
    private func writeBytes(_ count: Int, to url: URL) throws {
        let data = Data(repeating: 0x41, count: count)
        try data.write(to: url)
    }

    @Test("Measures nested files accurately and skips excluded subpaths")
    func measuresAndSkipsExcluded() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("ClearLensSizer-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root) }

        let keptDir = root.appendingPathComponent("Kept")
        let skippedDir = root.appendingPathComponent("Skipped")
        try fm.createDirectory(at: keptDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: skippedDir, withIntermediateDirectories: true)

        try writeBytes(65_536, to: keptDir.appendingPathComponent("a.bin"))
        try writeBytes(32_768, to: keptDir.appendingPathComponent("b.bin"))
        try writeBytes(131_072, to: skippedDir.appendingPathComponent("huge.bin"))

        let full = DirectorySizer.measure(url: root)
        #expect(full.fileCount == 3)
        #expect(full.sizeBytes >= 229_376)

        let excluded = Set([SafetyGuard.normalizePath(skippedDir.path)])
        let partial = DirectorySizer.measure(url: root, excludedPaths: excluded)
        #expect(partial.fileCount == 2)
        #expect(partial.sizeBytes < full.sizeBytes)
        #expect(partial.sizeBytes >= 98_304)
    }

    @Test("Does not follow symlinks and deduplicates hard links")
    func symlinkAndHardlinkSafety() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("ClearLensLinks-\(UUID().uuidString)")
        let outside = fm.temporaryDirectory.appendingPathComponent("ClearLensOutside-\(UUID().uuidString)")
        defer {
            try? fm.removeItem(at: root)
            try? fm.removeItem(at: outside)
        }

        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        try fm.createDirectory(at: outside, withIntermediateDirectories: true)

        // Large file outside root referenced via symlink
        try writeBytes(262_144, to: outside.appendingPathComponent("outside.bin"))
        try fm.createSymbolicLink(
            at: root.appendingPathComponent("link-to-outside"),
            withDestinationURL: outside
        )

        // Real file + hard link inside root
        let original = root.appendingPathComponent("real.bin")
        let hardlink = root.appendingPathComponent("hardlink.bin")
        try writeBytes(65_536, to: original)
        try fm.linkItem(at: original, to: hardlink)

        let measured = DirectorySizer.measure(url: root)
        // Hard link should only be counted once, and symlink target should NOT be counted at all
        #expect(measured.fileCount == 1)
        #expect(measured.sizeBytes >= 65_536)
        #expect(measured.sizeBytes < 200_000)
    }

    @Test("Inspects direct children sorted descending by size")
    func inspectsDirectChildrenSorted() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("ClearLensChildren-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root) }

        let smallDir = root.appendingPathComponent("Small")
        let largeDir = root.appendingPathComponent("Large")
        try fm.createDirectory(at: smallDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: largeDir, withIntermediateDirectories: true)

        try writeBytes(8_192, to: smallDir.appendingPathComponent("s.bin"))
        try writeBytes(131_072, to: largeDir.appendingPathComponent("l.bin"))

        let children = DirectorySizer.inspectDirectChildren(of: root)
        #expect(children.count == 2)
        #expect(children[0].name == "Large")
        #expect(children[1].name == "Small")
        #expect(children[0].sizeBytes > children[1].sizeBytes)
    }
}
