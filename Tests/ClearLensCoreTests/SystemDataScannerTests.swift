import ClearLensCore
import Foundation
import Testing

@Suite("SystemDataScanner & SnapshotInspector Tests")
struct SystemDataScannerTests {
    private func createFile(at url: URL, size: Int = 32_768) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0x55, count: size).write(to: url)
    }

    @Test("Dissects synthetic ~/Library with zero double-counting, UUID container resolution, and iOS backup parsing")
    func scansSyntheticHomeCleanly() async throws {
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appendingPathComponent("ClearLensHome-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: home) }

        let lib = home.appendingPathComponent("Library")

        // 1. App Cache (Chrome)
        try createFile(at: lib.appendingPathComponent("Caches/com.google.Chrome/cache.dat"))

        // 2. Homebrew inside ~/Library/Caches -> MUST route ONLY to developerCaches (no double count!)
        try createFile(at: lib.appendingPathComponent("Caches/Homebrew/bottle.tar.gz"))

        // 3. Xcode DerivedData -> developerCaches (.safe)
        try createFile(at: lib.appendingPathComponent("Developer/Xcode/DerivedData/MyApp/build.o"))

        // 4. Docker inside ~/Library/Containers -> MUST route ONLY to developerCaches (no double count!)
        try createFile(at: lib.appendingPathComponent("Containers/com.docker.docker/Data/vms/Docker.raw"))

        // 5. Sequoia UUID Container with metadata plist -> resolves to `jp.naver.line.mac`
        let uuidContainer = lib.appendingPathComponent("Containers/12345678-ABCD-EF01-2345-6789ABCDEF01")
        try createFile(at: uuidContainer.appendingPathComponent("Data/media.dat"))
        let containerMeta: [String: Any] = ["MCMMetadataIdentifier": "jp.naver.line.mac"]
        let metaData = try PropertyListSerialization.data(fromPropertyList: containerMeta, format: .binary, options: 0)
        try metaData.write(to: uuidContainer.appendingPathComponent(".com.apple.containermanagerd.metadata.plist"))

        // 6. Application Support (Slack)
        try createFile(at: lib.appendingPathComponent("Application Support/Slack/Cache/blob.dat"))

        // 7. iOS Device Backup inside MobileSync/Backup -> MUST route ONLY to messagesMailBackups!
        let backupFolder = lib.appendingPathComponent("Application Support/MobileSync/Backup/00008130-TEST")
        try createFile(at: backupFolder.appendingPathComponent("backup.bin"))
        let backupInfo: [String: Any] = ["Device Name": "Demo iPhone", "Product Version": "18.2"]
        let backupPlist = try PropertyListSerialization.data(fromPropertyList: backupInfo, format: .xml, options: 0)
        try backupPlist.write(to: backupFolder.appendingPathComponent("Info.plist"))

        // 8. Logs
        try createFile(at: lib.appendingPathComponent("Logs/TestApp/app.log"))

        // 9. Mail (MUST be inspectOnly)
        try createFile(at: lib.appendingPathComponent("Mail/V10/mail.mbox"))

        let config = ScannerConfiguration(
            homeDirectory: home,
            includeSystemLocations: false,
            includeSnapshots: false,
            minimumItemSizeBytes: 1,
            scanInstalledApps: false
        )

        let scanner = SystemDataScanner(configuration: config)
        let result = await scanner.scan()

        // Verify zero duplicate paths across all items
        let physicalItems = result.items.filter { !$0.isVirtual }
        let uniqueIDs = Set(physicalItems.map(\.id))
        #expect(uniqueIDs.count == physicalItems.count, "No item path should ever be double-counted")

        // Verify exact sum invariant
        let manualSum = physicalItems.reduce(0) { $0 + $1.sizeBytes }
        #expect(result.overview.scannedSystemDataBytes == manualSum)

        // Verify Homebrew is ONLY in developerCaches
        let homebrewItems = physicalItems.filter { $0.url?.lastPathComponent == "Homebrew" }
        #expect(homebrewItems.count == 1)
        #expect(homebrewItems.first?.category == .developerCaches)
        #expect(homebrewItems.first?.safetyLevel == .safe)

        // Verify Docker is ONLY in developerCaches
        let dockerItems = physicalItems.filter { $0.url?.lastPathComponent == "com.docker.docker" }
        #expect(dockerItems.count == 1)
        #expect(dockerItems.first?.category == .developerCaches)
        #expect(dockerItems.first?.safetyLevel == .caution)

        // Verify Sequoia UUID container resolved to LINE profile
        let uuidItems = physicalItems.filter { $0.url?.lastPathComponent == "12345678-ABCD-EF01-2345-6789ABCDEF01" }
        #expect(uuidItems.count == 1)
        #expect(uuidItems.first?.category == .appContainers)
        #expect(uuidItems.first?.name.contains("LINE") == true)

        // Verify MobileSync backup parsed device name and did not double-count into applicationSupport
        let mobileSyncInAppSupport = physicalItems.filter {
            $0.category == .applicationSupport && ($0.url?.path.contains("MobileSync") == true)
        }
        #expect(mobileSyncInAppSupport.isEmpty)

        let backupItems = physicalItems.filter { $0.category == .messagesMailBackups && $0.name.contains("Demo iPhone") }
        #expect(backupItems.count == 1)
        #expect(backupItems.first?.safetyLevel == .caution)

        // Verify Mail is strictly inspectOnly
        let mailItems = physicalItems.filter { $0.url?.lastPathComponent == "Mail" }
        #expect(mailItems.count == 1)
        #expect(mailItems.first?.safetyLevel == .inspectOnly)
    }

    @Test("Parses tmutil listlocalsnapshots output accurately")
    func parsesTmutilSnapshots() {
        let sample = """
        Snapshots for disk /:
        com.apple.TimeMachine.2026-12-25-091530.local
        com.apple.TimeMachine.2026-12-26-184500.local
        """

        let parsed = SnapshotInspector.parseSnapshots(from: sample)
        #expect(parsed.count == 2)
        #expect(parsed[0].formattedDate == "2026-12-25 09:15:30")
        #expect(parsed[1].formattedDate == "2026-12-26 18:45:00")
    }
}
