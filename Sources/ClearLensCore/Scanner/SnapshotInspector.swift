import Foundation

/// Volume metrics read directly from the macOS boot APFS volume.
public struct VolumeMetrics: Sendable {
    public let volumeName: String
    public let totalCapacityBytes: Int64
    public let availableBytes: Int64
    public let importantAvailableBytes: Int64
    public let purgeableBytes: Int64
}

/// Inspects APFS volume capacity, macOS purgeable space, and Time Machine local snapshots.
public enum SnapshotInspector {
    public static func readBootVolumeMetrics(volumeURL: URL = URL(fileURLWithPath: "/")) -> VolumeMetrics {
        let keys: Set<URLResourceKey> = [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey
        ]

        let values = try? volumeURL.resourceValues(forKeys: keys)
        let name = values?.volumeName ?? "Macintosh HD"
        let total = Int64(values?.volumeTotalCapacity ?? 0)
        let strictAvailable = Int64(values?.volumeAvailableCapacity ?? 0)
        let importantAvailable = values?.volumeAvailableCapacityForImportantUsage ?? strictAvailable
        let purgeable = max(0, importantAvailable - strictAvailable)

        return VolumeMetrics(
            volumeName: name,
            totalCapacityBytes: total,
            availableBytes: strictAvailable,
            importantAvailableBytes: importantAvailable,
            purgeableBytes: purgeable
        )
    }

    /// Lists Time Machine local APFS snapshots via `/usr/bin/tmutil listlocalsnapshots /`.
    public static func listLocalSnapshots() -> [LocalSnapshotInfo] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tmutil")
        process.arguments = ["listlocalsnapshots", "/"]

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return []
        }

        guard process.terminationStatus == 0 else { return [] }
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        guard let output = String(data: data, encoding: .utf8) else { return [] }

        return parseSnapshots(from: output)
    }

    /// Parses `tmutil listlocalsnapshots` stdout into structured entries (pure function for easy unit testing).
    public static func parseSnapshots(from output: String) -> [LocalSnapshotInfo] {
        var snapshots: [LocalSnapshotInfo] = []
        for rawLine in output.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard line.hasPrefix("com.apple.TimeMachine.") else { continue }
            let formatted = formatSnapshotDate(from: line)
            snapshots.append(LocalSnapshotInfo(rawName: line, formattedDate: formatted))
        }
        return snapshots
    }

    private static func formatSnapshotDate(from name: String) -> String {
        // Format: com.apple.TimeMachine.2026-12-26-183045.local
        let stripped = name
            .replacingOccurrences(of: "com.apple.TimeMachine.", with: "")
            .replacingOccurrences(of: ".local", with: "")
        let parts = stripped.split(separator: "-")
        guard parts.count == 4, parts[3].count == 6 else {
            return stripped
        }
        let time = parts[3]
        let hh = time.prefix(2)
        let mm = time.dropFirst(2).prefix(2)
        let ss = time.dropFirst(4).prefix(2)
        return "\(parts[0])-\(parts[1])-\(parts[2]) \(hh):\(mm):\(ss)"
    }
}
