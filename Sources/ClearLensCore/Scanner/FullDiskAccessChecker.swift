import Foundation

/// Detects whether ClearLens currently has macOS Full Disk Access (完整磁碟取用權限)
/// using safe read-only directory checks against TCC-protected locations.
public enum FullDiskAccessChecker {
    public static func hasFullDiskAccess(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        let fm = FileManager.default

        // 1. `/Library/Application Support/com.apple.TCC` exists on every macOS install
        // and strictly requires Full Disk Access to enumerate.
        let tccPath = "/Library/Application Support/com.apple.TCC"
        if fm.fileExists(atPath: tccPath) {
            do {
                _ = try fm.contentsOfDirectory(atPath: tccPath)
                return true
            } catch {
                return false
            }
        }

        // 2. Fallback checks on user TCC-protected Library directories.
        let probes = [
            homeDirectory.appendingPathComponent("Library/Safari"),
            homeDirectory.appendingPathComponent("Library/Mail"),
            homeDirectory.appendingPathComponent("Library/Messages")
        ]

        var testedAny = false
        for probe in probes where fm.fileExists(atPath: probe.path) {
            testedAny = true
            do {
                _ = try fm.contentsOfDirectory(atPath: probe.path)
            } catch {
                return false
            }
        }
        return testedAny
    }
}
