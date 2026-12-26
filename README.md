# ClearLens

**English** | [繁體中文](./docs/README.zh-Hant.md) | [日本語](./docs/README.ja.md) | [简体中文](./docs/README.zh-Hans.md) | [한국어](./docs/README.ko.md)

A native macOS SwiftUI utility that dissects macOS Storage Settings' opaque **"System Data / Other"** bucket into transparent categories with plain-language explanations, safety ratings, and Trash-only reversible cleanup.

![Platform: macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple)
![Swift: 6.0](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)
![Languages: EN · 繁中 · 日本語 · 简中 · 한국어](https://img.shields.io/badge/i18n-EN%20%7C%20繁中%20%7C%20日本語%20%7C%20简中%20%7C%20한국어-2563EB)
![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)

---

## Features

- **8 Non-Overlapping "System Data / Other" Categories (Zero Double-Counting)**
  - **App Caches**: `~/Library/Caches` (browsers, streaming apps, thumbnails)
  - **Developer & Tool Caches**: Xcode DerivedData / DeviceSupport / Archives / CoreSimulator, Homebrew, Docker virtual disk (`Docker.raw`), `~/.npm`, `~/.pnpm-store`, `~/.yarn`, `~/.cache`, `~/.gradle`, `~/.m2`, `~/.cargo`, `~/.ollama/models`, and more
  - **Application Support**: `~/Library/Application Support` with possible uninstalled-app leftover detection
  - **App Sandbox Containers**: `~/Library/Containers` & `Group Containers` — reads `.com.apple.containermanagerd.metadata.plist` to resolve opaque macOS Sequoia UUID containers back to real app names and icons
  - **Logs & Diagnostics**: `~/Library/Logs` and `~/Library/DiagnosticReports`
  - **Mail, Messages & Backups**: parses iPhone/iPad device names & iOS versions inside `MobileSync/Backup`, isolates `Messages/Attachments` (never touches `chat.db`), and shows `~/Library/Mail` read-only
  - **System & Shared Space**: read-only inspection of `/Library/Caches`, `/Library/Logs`, `/Library/Updates`, `/Library/Application Support`, and `/private/var/folders`
  - **Snapshots & Purgeable**: inspects Time Machine local APFS snapshots (`tmutil listlocalsnapshots /`) and APFS Purgeable Space
- **Accurate Block-Level Sizing**: Fast POSIX `fts` traversal using allocated disk blocks (`st_blocks * 512`), handling APFS sparse files, iCloud dataless files, hard-link deduplication, and symlink isolation.
- **Plain-Language Inspector & Drill-Down**: Every item explains *what it is*, *why macOS counts it under System Data*, and *what happens if trashed*, plus an interactive subfolder browser and Reveal in Finder.
- **Safety-First Guardrails**:
  - 3-tier safety ratings: **Safe to Clean**, **Review First**, and **Inspect Only (Locked)**
  - **Trash-Only Cleanup**: Uses `FileManager.trashItem` (reversible via Finder "Put Back") — never permanent `rm -rf`
  - **`SafetyGuard` Path Protection**: Blocks `/`, `/System`, `/usr`, personal folders, parent `Library` roots, Keychains, Preferences, `chat.db`, `~/Library/Mail`, `.app` bundles, and symlink escapes
  - **100% Local**: Zero telemetry, zero accounts, zero network calls

---

## Installation

### Option 1: Download from GitHub Releases (Recommended)

1. Download the latest `ClearLens-vX.Y.Z-macOS-arm64.zip` from [Releases](https://github.com/milkteaokita/ClearLens/releases).
2. Verify the SHA-256 checksum against `SHA256SUMS.txt`:
   ```bash
   shasum -a 256 ClearLens-v*.zip
   ```
3. Unzip and drag `ClearLens.app` into `/Applications`.
4. **First Launch (Unsigned / Ad-hoc Open-Source Build)**:
   Because this open-source release is ad-hoc signed rather than Apple Developer ID notarized, macOS Gatekeeper may block first launch. Run:
   ```bash
   xattr -dr com.apple.quarantine /Applications/ClearLens.app
   ```
   Or go to **System Settings → Privacy & Security** and click **Open Anyway**.

### Option 2: Build from Source

**Requirements**: macOS 14.0+, Xcode 16+ (Swift 6.0+)

```bash
git clone https://github.com/milkteaokita/ClearLens.git
cd ClearLens

# Run unit tests
swift test

# Build release bundle (dist/ClearLens.app with icon, 5 .lproj bundles, ad-hoc signing)
./Scripts/bundle_app.sh

# Launch
open dist/ClearLens.app
```

---

## Languages

ClearLens ships with **5 built-in languages**: **English**, **繁體中文**, **日本語**, **简体中文**, and **한국어**.

- **Automatic**: Follows your current macOS language out of the box.
- **In-App Instant Switch**: Use the **Globe** button in the toolbar, menu bar (`Scan & Clean → Language`), or **Settings (`⌘,`)** to switch immediately without restarting.
- **macOS System Settings**: ClearLens includes native `.lproj` bundles and `CFBundleLocalizations`, so you can also set a per-app language in **System Settings → General → Language & Region → Applications**.

---

## Permissions (Full Disk Access)

- **Works without Full Disk Access**: Scans `~/Library/Caches`, `Application Support`, developer caches, and most containers normally.
- **Recommended for full visibility**: macOS TCC restricts `~/Library/Mail`, `~/Library/Messages`, `~/Library/Safari`, and `MobileSync/Backup`. Enable ClearLens under **System Settings → Privacy & Security → Full Disk Access**, then press `⌘R` to rescan.

---

## Release Workflow

### Automated Release (GitHub Actions)

Push a semantic version tag matching `v*` to trigger [`.github/workflows/release.yml`](./.github/workflows/release.yml):

```bash
git tag -a v1.1.0 -m "Release v1.1.0"
git push origin v1.1.0
```

GitHub Actions runs `swift test`, packages `ClearLens-<tag>-macOS-<arch>.zip` via `ditto`, generates `SHA256SUMS.txt`, and publishes/updates the GitHub Release.

### Local Release Packaging

```bash
./Scripts/package_release.sh v1.1.0
```

Outputs `dist/ClearLens-v1.1.0-macOS-arm64.zip` and `dist/SHA256SUMS.txt`.

---

## Disclaimer

1. **Provided "AS IS"**: Licensed under the [MIT License](./LICENSE) without warranty of any kind, express or implied, including merchantability, fitness for a particular purpose, or non-infringement.
2. **Use at Your Own Risk**: Disk cleanup operates on local files. Although ClearLens only moves items to macOS Trash and enforces `SafetyGuard` path protections, it cannot account for every third-party application's custom storage behavior.
3. **Review & Back Up First**:
   - Carefully inspect items marked **Review First** (e.g., Application Support, sandbox containers, Docker disks, local AI models, message attachments, iOS backups) before trashing.
   - Maintain a current **Time Machine** or cloud backup of important data before cleaning.
   - Verify your apps work properly before emptying Trash.
4. **Limitation of Liability**: In no event shall the authors or contributors be liable for any direct, indirect, incidental, special, or consequential damages (including data loss, reset app preferences, or system issues) arising from use of this software.

---

## More Documentation

- [MIT License](./LICENSE)
- [Security Policy](./SECURITY.md)
- [Contributing Guide](./CONTRIBUTING.md)
- [Changelog](./CHANGELOG.md)
