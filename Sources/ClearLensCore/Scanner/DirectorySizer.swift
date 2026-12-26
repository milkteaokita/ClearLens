import Darwin
import Foundation

/// Result of measuring a file or directory tree's actual allocated disk usage.
public struct DirectorySizeResult: Sendable {
    public let sizeBytes: Int64
    public let fileCount: Int
    public let latestModificationDate: Date?
    public let accessDeniedCount: Int

    public init(
        sizeBytes: Int64,
        fileCount: Int,
        latestModificationDate: Date?,
        accessDeniedCount: Int
    ) {
        self.sizeBytes = sizeBytes
        self.fileCount = fileCount
        self.latestModificationDate = latestModificationDate
        self.accessDeniedCount = accessDeniedCount
    }
}

private struct InodeKey: Hashable {
    let device: dev_t
    let inode: ino_t
}

/// High-speed POSIX `fts`-based directory sizer that:
/// - measures true allocated disk space (`st_blocks * 512`), handling APFS sparse files & dataless iCloud files accurately;
/// - never follows symlinks (`FTS_PHYSICAL`) and never crosses mount points (`FTS_XDEV`);
/// - deduplicates hard links by `(st_dev, st_ino)`;
/// - skips excluded canonical subpaths in O(1) to prevent double-counting;
/// - tracks permission-denied errors (`FTS_DNR` / `EACCES` / `EPERM`) cleanly.
public enum DirectorySizer {
    public static func measure(
        url: URL,
        excludedPaths: Set<String> = []
    ) -> DirectorySizeResult {
        let rootPath = SafetyGuard.normalizePath(url.path)

        var rootStat = stat()
        if lstat(rootPath, &rootStat) != 0 {
            let denied = (errno == EACCES || errno == EPERM) ? 1 : 0
            return DirectorySizeResult(
                sizeBytes: 0,
                fileCount: 0,
                latestModificationDate: nil,
                accessDeniedCount: denied
            )
        }

        let mode = rootStat.st_mode & S_IFMT
        if mode == S_IFLNK {
            return DirectorySizeResult(sizeBytes: 0, fileCount: 0, latestModificationDate: nil, accessDeniedCount: 0)
        }

        if mode == S_IFREG {
            let bytes = allocatedBytes(from: rootStat)
            let modDate = modificationDate(from: rootStat)
            return DirectorySizeResult(
                sizeBytes: bytes,
                fileCount: 1,
                latestModificationDate: modDate,
                accessDeniedCount: 0
            )
        }

        guard mode == S_IFDIR else {
            return DirectorySizeResult(sizeBytes: 0, fileCount: 0, latestModificationDate: nil, accessDeniedCount: 0)
        }

        let cPath = strdup(rootPath)
        defer { free(cPath) }

        var argv: [UnsafeMutablePointer<CChar>?] = [cPath, nil]
        let options = FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV

        guard let tree = argv.withUnsafeMutableBufferPointer({ buf in
            fts_open(buf.baseAddress, options, nil)
        }) else {
            let denied = (errno == EACCES || errno == EPERM) ? 1 : 0
            return DirectorySizeResult(
                sizeBytes: 0,
                fileCount: 0,
                latestModificationDate: nil,
                accessDeniedCount: denied
            )
        }
        defer { fts_close(tree) }

        var totalBytes: Int64 = 0
        var fileCount = 0
        var accessDenied = 0
        var latestMTime: time_t = rootStat.st_mtimespec.tv_sec
        var seenHardLinks = Set<InodeKey>()
        var iteration = 0

        while let entryPtr = fts_read(tree) {
            iteration &+= 1
            if (iteration & 0xFF) == 0, Task.isCancelled {
                break
            }

            let info = Int32(entryPtr.pointee.fts_info)

            if info == FTS_D {
                if !excludedPaths.isEmpty, entryPtr.pointee.fts_level > 0, let pathPtr = entryPtr.pointee.fts_path {
                    let currentPath = SafetyGuard.normalizePath(String(cString: pathPtr))
                    if excludedPaths.contains(currentPath) {
                        fts_set(tree, entryPtr, FTS_SKIP)
                        continue
                    }
                }
                if let statPtr = entryPtr.pointee.fts_statp {
                    let sec = statPtr.pointee.st_mtimespec.tv_sec
                    if sec > latestMTime { latestMTime = sec }
                }
                continue
            }

            if info == FTS_DNR || info == FTS_ERR || info == FTS_NS {
                let err = entryPtr.pointee.fts_errno
                if err == EACCES || err == EPERM {
                    accessDenied += 1
                }
                continue
            }

            if info == FTS_F || info == FTS_DEFAULT {
                guard let statPtr = entryPtr.pointee.fts_statp else { continue }
                let st = statPtr.pointee

                if !excludedPaths.isEmpty, let pathPtr = entryPtr.pointee.fts_path {
                    let currentPath = SafetyGuard.normalizePath(String(cString: pathPtr))
                    if excludedPaths.contains(currentPath) {
                        continue
                    }
                }

                if st.st_nlink > 1 {
                    let key = InodeKey(device: st.st_dev, inode: st.st_ino)
                    if !seenHardLinks.insert(key).inserted {
                        continue
                    }
                }

                totalBytes += allocatedBytes(from: st)
                fileCount += 1
                if st.st_mtimespec.tv_sec > latestMTime {
                    latestMTime = st.st_mtimespec.tv_sec
                }
            }
        }

        let modDate = latestMTime > 0 ? Date(timeIntervalSince1970: TimeInterval(latestMTime)) : nil
        return DirectorySizeResult(
            sizeBytes: totalBytes,
            fileCount: fileCount,
            latestModificationDate: modDate,
            accessDeniedCount: accessDenied
        )
    }

    /// Lists direct children of a directory and computes each child's size sorted descending.
    public static func inspectDirectChildren(
        of url: URL,
        excludedPaths: Set<String> = [],
        limit: Int = 60
    ) -> [SubfolderEntry] {
        let fm = FileManager.default
        guard let children = try? fm.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: []
        ) else {
            return []
        }

        var entries: [SubfolderEntry] = []
        entries.reserveCapacity(children.count)

        for child in children {
            if Task.isCancelled { break }
            let normalized = SafetyGuard.normalizePath(child.path)
            if excludedPaths.contains(normalized) { continue }

            let values = try? child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            if values?.isSymbolicLink == true { continue }

            let isDir = values?.isDirectory ?? false
            let result = measure(url: child, excludedPaths: excludedPaths)
            entries.append(
                SubfolderEntry(
                    url: child,
                    isDirectory: isDir,
                    sizeBytes: result.sizeBytes,
                    fileCount: result.fileCount,
                    lastModified: result.latestModificationDate,
                    accessDeniedCount: result.accessDeniedCount
                )
            )
        }

        entries.sort { $0.sizeBytes > $1.sizeBytes }
        if entries.count > limit {
            return Array(entries.prefix(limit))
        }
        return entries
    }

    private static func allocatedBytes(from st: stat) -> Int64 {
        // Dataless iCloud files live remotely and occupy 0 local disk blocks.
        let datalessFlag: UInt32 = 0x4000_0000 // SF_DATALESS
        if (st.st_flags & datalessFlag) != 0 {
            return 0
        }
        if st.st_blocks > 0 {
            return Int64(st.st_blocks) * 512
        }
        return 0
    }

    private static func modificationDate(from st: stat) -> Date? {
        let sec = st.st_mtimespec.tv_sec
        guard sec > 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(sec))
    }
}
