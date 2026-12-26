import ClearLensCore
import Foundation
import Testing

@Suite("Localization & Multi-Language Tests")
struct LocalizationTests {
    @Test("Resolves BCP-47 system language tags accurately")
    func resolvesSystemLanguages() {
        #expect(AppLanguage.resolveSystemLanguage(preferredLanguages: ["zh-Hant-TW", "en-US"]) == .zhHant)
        #expect(AppLanguage.resolveSystemLanguage(preferredLanguages: ["zh-HK"]) == .zhHant)
        #expect(AppLanguage.resolveSystemLanguage(preferredLanguages: ["zh-Hans-CN", "en-US"]) == .zhHans)
        #expect(AppLanguage.resolveSystemLanguage(preferredLanguages: ["zh-SG"]) == .zhHans)
        #expect(AppLanguage.resolveSystemLanguage(preferredLanguages: ["ja-JP", "en-US"]) == .ja)
        #expect(AppLanguage.resolveSystemLanguage(preferredLanguages: ["ko-KR"]) == .ko)
        #expect(AppLanguage.resolveSystemLanguage(preferredLanguages: ["en-US"]) == .en)
        #expect(AppLanguage.resolveSystemLanguage(preferredLanguages: ["fr-FR", "de-DE"]) == .en)
        #expect(AppLanguage.resolveSystemLanguage(preferredLanguages: ["fr-FR", "ja-JP"]) == .ja)
    }

    @Test("All 5 localization tables exist with 100% identical keys and format specifiers")
    func localizationParityAcrossAllLanguages() throws {
        let baseTable = try #require(L10n.rawTable(for: .en), "English Localizable.strings must load")
        #expect(!baseTable.isEmpty)
        let baseKeys = Set(baseTable.keys)

        let regex = try NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:lld|ld|d|@|f)")

        func formatTokens(in value: String) -> [String] {
            let range = NSRange(value.startIndex..<value.endIndex, in: value)
            return regex.matches(in: value, range: range).compactMap { match in
                Range(match.range, in: value).map { String(value[$0]) }
            }
        }

        for lang in AppLanguage.concreteLanguages {
            let table = try #require(L10n.rawTable(for: lang), "Missing Localizable.strings for \(lang.rawValue)")
            let keys = Set(table.keys)

            let missing = baseKeys.subtracting(keys).sorted()
            let extra = keys.subtracting(baseKeys).sorted()
            #expect(missing.isEmpty, "Language \(lang.rawValue) is missing keys: \(missing)")
            #expect(extra.isEmpty, "Language \(lang.rawValue) has unexpected extra keys: \(extra)")

            for (key, baseValue) in baseTable {
                guard let localizedValue = table[key] else { continue }
                #expect(!localizedValue.isEmpty, "Empty value for key '\(key)' in \(lang.rawValue)")
                let expectedTokens = formatTokens(in: baseValue)
                let actualTokens = formatTokens(in: localizedValue)
                #expect(
                    expectedTokens == actualTokens,
                    "Format specifier mismatch for '\(key)' in \(lang.rawValue): expected \(expectedTokens), got \(actualTokens)"
                )
            }
        }
    }

    @Test("Relocalizes scan results in-memory across all 5 languages")
    func relocalizesScanResults() async throws {
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appendingPathComponent("ClearLensI18n-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: home) }

        let derived = home.appendingPathComponent("Library/Developer/Xcode/DerivedData/Demo/build.o")
        try fm.createDirectory(at: derived.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0x22, count: 32_768).write(to: derived)

        let config = ScannerConfiguration(
            homeDirectory: home,
            includeSystemLocations: false,
            includeSnapshots: false,
            minimumItemSizeBytes: 1,
            scanInstalledApps: false
        )
        let scanner = SystemDataScanner(configuration: config)
        let initial = await scanner.scan(language: .zhHant)
        let zhItem = try #require(initial.items.first(where: { $0.url?.lastPathComponent == "DerivedData" }))
        #expect(zhItem.name.contains("編譯暫存"))

        let enResult = scanner.relocalize(result: initial, to: .en)
        let enItem = try #require(enResult.items.first(where: { $0.url?.lastPathComponent == "DerivedData" }))
        #expect(enItem.name.contains("Build Cache"))

        let jaResult = scanner.relocalize(result: initial, to: .ja)
        let jaItem = try #require(jaResult.items.first(where: { $0.url?.lastPathComponent == "DerivedData" }))
        #expect(jaItem.name.contains("ビルドキャッシュ"))

        let zhHansResult = scanner.relocalize(result: initial, to: .zhHans)
        let zhHansItem = try #require(zhHansResult.items.first(where: { $0.url?.lastPathComponent == "DerivedData" }))
        #expect(zhHansItem.name.contains("编译缓存"))

        let koResult = scanner.relocalize(result: initial, to: .ko)
        let koItem = try #require(koResult.items.first(where: { $0.url?.lastPathComponent == "DerivedData" }))
        #expect(koItem.name.contains("빌드 캐시"))
    }
}
