# Changelog

All notable changes to **ClearLens** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2026-12-27

### Added
- 原生 macOS SwiftUI App，將「系統資料 / 其他」拆解為 8 大非重疊分類（應用程式快取、開發者與工具快取、應用程式資料、App 沙盒容器、日誌與診斷報告、郵件/訊息與備份、系統共享與暫存、本機快照與可清除空間）。
- 高速 POSIX `fts` 空間計算引擎，依實際磁碟配置區塊（`st_blocks * 512`）統計，正確處理 APFS 稀疏檔、iCloud dataless 檔與硬連結去重。
- macOS Sequoia UUID 沙盒容器解析（`.com.apple.containermanagerd.metadata.plist`）與 iOS 本機備份 `Info.plist` 裝置名稱解析。
- Time Machine 本機快照與 APFS 可清除空間偵測（`tmutil listlocalsnapshots /`）。
- 三級安全分級（安全可清 / 謹慎確認 / 僅供檢視）、`SafetyGuard` 受保護路徑防呆，以及原生移至垃圾桶清理流程與預覽/紀錄介面。
- 大型資料夾子目錄逐層透視瀏覽器與 Finder 整合。
- 完整磁碟取用權限（Full Disk Access）偵測與快速引導。
- 自動化建置腳本（`bundle_app.sh`、`package_release.sh`）與 GitHub Actions CI / Release 工作流。
