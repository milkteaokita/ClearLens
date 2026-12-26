# ClearLens

原生 macOS SwiftUI 工具，將 macOS 儲存空間設定中籠統的「系統資料 / 其他」拆解為清楚的分類、用途說明與安全等級，並僅透過系統垃圾桶執行可還原清理。

![Platform: macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple)
![Swift: 6.0](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)
![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)

---

## 功能摘要

- **8 大「系統資料 / 其他」拆解（零重複計算）**
  - **應用程式快取**：`~/Library/Caches`（瀏覽器、串流與 App 快取）
  - **開發者與工具快取**：Xcode DerivedData / DeviceSupport / Archives / CoreSimulator、Homebrew、Docker 虛擬磁碟、`~/.npm`、`~/.pnpm-store`、`~/.yarn`、`~/.cache`、`~/.gradle`、`~/.m2`、`~/.cargo`、`~/.ollama/models` 等
  - **應用程式資料**：`~/Library/Application Support`（標示疑似已移除 App 殘留）
  - **App 沙盒容器**：`~/Library/Containers` 與 `Group Containers`（自動讀取 `.com.apple.containermanagerd.metadata.plist`，還原 macOS Sequoia UUID 容器名稱）
  - **日誌與診斷報告**：`~/Library/Logs` 與 `~/Library/DiagnosticReports`
  - **郵件、訊息與裝置備份**：解析 `MobileSync/Backup` 裝置名稱與 iOS 版本、獨立掃描 `Messages/Attachments`（保護 `chat.db`）、唯讀透視 `~/Library/Mail`
  - **系統共享與暫存**：唯讀透視 `/Library/Caches`、`/Library/Logs`、`/Library/Updates`、`/Library/Application Support`、`/private/var/folders`
  - **本機快照與可清除空間**：偵測 Time Machine APFS 本機快照（`tmutil listlocalsnapshots /`）與 APFS Purgeable Space
- **精準磁碟統計**：使用 POSIX `fts` 計算實際配置區塊（`st_blocks * 512`），正確處理 APFS 稀疏檔、iCloud dataless 檔、硬連結去重且不追蹤符號連結。
- **白話說明與子資料夾鑽取**：檢視器說明「這是什麼」、「為何歸類為系統資料」與「移除影響」；支援展開大型資料夾與在 Finder 顯示。
- **安全分級與防呆**：
  - `安全可清` / `謹慎確認` / `僅供檢視（鎖定）`
  - 清理一律透過 `FileManager.trashItem` 移至 macOS 垃圾桶（可於垃圾桶還原），絕不直接 `rm -rf`。
  - 內建 `SafetyGuard` 強制封鎖系統根目錄、SIP 目錄、個人資料夾、Keychain、Preferences、郵件/訊息主資料庫、`.app` 封裝與符號連結繞過。
  - **純本機運作**：零遙測、零帳號、不連網。

---

## 安裝方式

### 方式一：從 GitHub Releases 下載（推薦）

1. 前往本專案的 [Releases](https://github.com/milkteaokita/ClearLens/releases) 頁面，下載最新版本的 `ClearLens-vX.Y.Z-macOS-arm64.zip`。
2. 建議先驗證 SHA-256 校驗碼（比對同頁提供的 `SHA256SUMS.txt`）：
   ```bash
   shasum -a 256 ClearLens-v*.zip
   ```
3. 解壓縮並將 `ClearLens.app` 拖入 `/Applications`。
4. **首次開啟（未經 Apple Developer ID 公證之開源建置）**：
   開源版採 Ad-hoc 簽章，macOS Gatekeeper 初次開啟可能會攔截。請執行以下任一步驟：
   - 終端機移除隔離屬性：
     ```bash
     xattr -dr com.apple.quarantine /Applications/ClearLens.app
     ```
   - 或前往「系統設定 → 隱私權與安全性」，點擊「仍要打開」。

### 方式二：從原始碼自行建置

**系統需求**：macOS 14.0+、Xcode 16+（Swift 6.0+）

```bash
git clone https://github.com/milkteaokita/ClearLens.git
cd ClearLens

# 執行單元測試
swift test

# 編譯 Release 並打包 dist/ClearLens.app（含圖示與 ad-hoc 簽章）
./Scripts/bundle_app.sh

# 啟動 App
open dist/ClearLens.app
```

---

## 權限說明（完整磁碟取用權限）

- **不授權也可使用**：可正常掃描 `~/Library/Caches`、`Application Support`、開發者快取與多數容器。
- **授權後可完整透視**：macOS TCC 會保護 `~/Library/Mail`、`~/Library/Messages`、`~/Library/Safari` 與 iPhone/iPad 本機備份（`MobileSync/Backup`）。若要完整分析這些項目，請開啟：
  **系統設定 → 隱私權與安全性 → 完整磁碟取用權限**，加入並勾選 `ClearLens`，接著在 App 內按 `⌘R` 重新掃描。

---

## Release 發佈流程

### 自動發佈（GitHub Actions，推薦）

推送符合 `v*` 格式的語意化版本 Tag 即可觸發 `.github/workflows/release.yml`：

```bash
git tag -a v1.0.0 -m "Release v1.0.0"
git push origin v1.0.0
```

GitHub Actions 會在 `macos-15` 環境自動完成：
1. 執行 `swift test` 驗證核心安全與掃描邏輯
2. 建置 Release 版 `ClearLens.app`
3. 使用 `ditto` 封裝為 `ClearLens-<tag>-macOS-<arch>.zip` 並產生 `SHA256SUMS.txt`
4. 自動建立 GitHub Release 並附上壓縮檔與校驗碼

### 本地打包 Release 產物

```bash
./Scripts/package_release.sh v1.0.0
```

產物輸出於 `dist/ClearLens-v1.0.0-macOS-arm64.zip` 與 `dist/SHA256SUMS.txt`。

---

## 免責條款（Disclaimer）

1. **現狀提供（AS IS）**：本軟體依 [MIT License](./LICENSE) 開源釋出，依「現狀」提供，**不附帶任何明示或默示之擔保**（包含但不限於適售性、特定用途適用性及不侵權擔保）。
2. **使用者自行承擔風險**：磁碟清理屬於本機檔案系統操作。儘管 ClearLens 僅採用「移至 macOS 垃圾桶」模式並內建 `SafetyGuard` 受保護路徑防呆，**仍無法涵蓋所有第三方軟體的客製化資料存放行為**。
3. **清理前請確認並備份**：
   - 針對標示為「**謹慎確認**」的項目（如 `Application Support`、沙盒容器、Docker 磁碟、本地 AI 模型、訊息附件與 iOS 備份），請務必先透過檢視器或「在 Finder 顯示」確認內容。
   - 執行任何清理前，建議確保重要資料已有 **Time Machine 或雲端備份**。
   - 清理後建議先開啟常用軟體確認運作正常，再手動清空垃圾桶。
4. **責任限制**：在任何情況下，作者或貢獻者均不對因使用或無法使用本軟體所導致之任何直接、間接、附帶、特殊或衍生性損害（包含但不限於資料遺失、軟體設定重置或系統異常）承擔賠償責任。

---

## 相關文件

- [授權條款（MIT）](./LICENSE)
- [安全政策（Security Policy）](./SECURITY.md)
- [貢獻指南（Contributing）](./CONTRIBUTING.md)
- [更新日誌（Changelog）](./CHANGELOG.md)
