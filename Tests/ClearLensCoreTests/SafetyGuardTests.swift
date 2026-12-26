import ClearLensCore
import Foundation
import Testing

@Suite("SafetyGuard Protection Tests")
struct SafetyGuardTests {
    private func makeSandboxHome() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClearLensSafetyTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test("Blocks system roots, user personal roots, and parent Library roots")
    func blocksCriticalPaths() throws {
        let home = try makeSandboxHome()
        defer { try? FileManager.default.removeItem(at: home) }

        let guardEngine = SafetyGuard(homeDirectory: home)

        let blockedPaths: [URL] = [
            URL(fileURLWithPath: "/"),
            URL(fileURLWithPath: "/System"),
            URL(fileURLWithPath: "/System/Library/CoreServices"),
            URL(fileURLWithPath: "/usr/bin/env"),
            URL(fileURLWithPath: "/Library/Keychains/System.keychain"),
            URL(fileURLWithPath: "/Library/Caches"),
            home,
            home.appendingPathComponent("Desktop"),
            home.appendingPathComponent("Documents"),
            home.appendingPathComponent("Downloads"),
            home.appendingPathComponent("Library"),
            home.appendingPathComponent("Library/Caches"),
            home.appendingPathComponent("Library/Logs"),
            home.appendingPathComponent("Library/Application Support"),
            home.appendingPathComponent("Library/Containers"),
            home.appendingPathComponent("Library/Keychains/login.keychain-db"),
            home.appendingPathComponent("Library/Preferences/com.apple.finder.plist"),
            home.appendingPathComponent("Library/Messages"),
            home.appendingPathComponent("Library/Messages/chat.db"),
            home.appendingPathComponent("Library/Mail/V10"),
            home.appendingPathComponent("Library/Safari/Bookmarks.plist"),
            home.appendingPathComponent("Library/Application Support/MobileSync/Backup"),
            home.appendingPathComponent("Library/Caches/FakeApp.app"),
            home.appendingPathComponent(".ssh/id_ed25519")
        ]

        for url in blockedPaths {
            let verdict = guardEngine.validate(url: url)
            #expect(!verdict.isAllowed, "Expected path to be blocked: \(url.path)")
        }
    }

    @Test("Allows vetted child caches and individual device backups")
    func allowsVettedChildPaths() throws {
        let home = try makeSandboxHome()
        defer { try? FileManager.default.removeItem(at: home) }

        let guardEngine = SafetyGuard(homeDirectory: home)

        let allowedPaths: [URL] = [
            home.appendingPathComponent("Library/Caches/com.google.Chrome"),
            home.appendingPathComponent("Library/Logs/Slack"),
            home.appendingPathComponent("Library/Developer/Xcode/DerivedData"),
            home.appendingPathComponent("Library/Application Support/Slack"),
            home.appendingPathComponent("Library/Messages/Attachments"),
            home.appendingPathComponent("Library/Application Support/MobileSync/Backup/00008110-TESTUDID")
        ]

        for url in allowedPaths {
            let verdict = guardEngine.validate(url: url)
            #expect(verdict.isAllowed, "Expected path to be allowed: \(url.path)")
        }
    }

    @Test("Blocks symlink pointing into protected directory")
    func blocksSymlinkEscape() throws {
        let home = try makeSandboxHome()
        defer { try? FileManager.default.removeItem(at: home) }

        let caches = home.appendingPathComponent("Library/Caches")
        let keychains = home.appendingPathComponent("Library/Keychains")
        try FileManager.default.createDirectory(at: caches, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: keychains, withIntermediateDirectories: true)

        let sneakyLink = caches.appendingPathComponent("innocent-cache")
        try FileManager.default.createSymbolicLink(at: sneakyLink, withDestinationURL: keychains)

        let guardEngine = SafetyGuard(homeDirectory: home)
        let verdict = guardEngine.validate(url: sneakyLink)
        #expect(!verdict.isAllowed, "Symlink to Keychains must be blocked")
    }

    @Test("Blocks inspectOnly and virtual ScannedItems regardless of URL")
    func blocksInspectOnlyAndVirtualItems() throws {
        let home = try makeSandboxHome()
        defer { try? FileManager.default.removeItem(at: home) }

        let guardEngine = SafetyGuard(homeDirectory: home)
        let safeURL = home.appendingPathComponent("Library/Caches/SomeApp")

        let inspectOnlyItem = ScannedItem(
            id: safeURL.path,
            name: "Locked Item",
            url: safeURL,
            category: .systemAndShared,
            sizeBytes: 1024,
            safetyLevel: .inspectOnly,
            explanation: "",
            whySystemData: "",
            removalImpact: ""
        )
        #expect(!guardEngine.validate(item: inspectOnlyItem).isAllowed)

        let virtualItem = ScannedItem(
            id: "virtual://test",
            name: "Virtual Space",
            url: nil,
            category: .snapshotsAndPurgeable,
            sizeBytes: 5_000_000,
            safetyLevel: .safe,
            explanation: "",
            whySystemData: "",
            removalImpact: "",
            isVirtual: true
        )
        #expect(!guardEngine.validate(item: virtualItem).isAllowed)
    }
}
