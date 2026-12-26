# Changelog

All notable changes to **ClearLens** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.1.0] - 2026-12-27

### Added
- Full 5-language localization across both `ClearLensCore` and `ClearLensApp`: **English (`en`)**, **繁體中文 (`zh-Hant`)**, **日本語 (`ja`)**, **简体中文 (`zh-Hans`)**, and **한국어 (`ko`)**.
- Automatic system language detection tracking macOS global language and per-app overrides in **System Settings → General → Language & Region → Applications** (with `.lproj` bundles and `CFBundleLocalizations` embedded in `ClearLens.app`).
- Instant in-app language switching without restart via toolbar Globe menu, Menu Bar submenu, and native macOS Settings window (`⌘,`) — including instant in-memory relocalization of already-scanned items.
- Automated unit tests verifying 100% key and format-specifier parity across all 5 `.lproj/Localizable.strings` files.
- 5-language GitHub README documentation (`README.md`, `docs/README.zh-Hant.md`, `docs/README.ja.md`, `docs/README.zh-Hans.md`, `docs/README.ko.md`).

## [1.0.0] - 2026-12-27

### Added
- Native macOS SwiftUI app dissecting "System Data / Other" into 8 non-overlapping categories.
- Fast POSIX `fts` allocated block size engine (`st_blocks * 512`) with APFS sparse file, iCloud dataless file, hard-link deduplication, and symlink isolation.
- macOS Sequoia UUID sandbox container metadata resolution and iOS local backup `Info.plist` parsing.
- Time Machine local snapshot and APFS Purgeable Space detection.
- 3-tier safety classification, `SafetyGuard` path protection, and Trash-only reversible cleanup with confirmation preview and session history.
- Interactive subfolder drill-down browser, Finder integration, and Full Disk Access onboarding.
- Release packaging scripts and GitHub Actions CI/Release workflows.
