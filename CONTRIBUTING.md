# Contributing to ClearLens

歡迎提出 Issue、補齊常見軟體的「系統資料」說明規則，或提交 Pull Request。

## 專案架構

- `Sources/ClearLensCore/`：核心掃描與安全邏輯（無 SwiftUI 依賴，完整單元測試覆蓋）
  - `Safety/SafetyGuard.swift`：受保護路徑與符號連結防呆規則
  - `Scanner/DirectorySizer.swift`：POSIX `fts` 磁碟區塊計算器
  - `Scanner/AppMetadataResolver.swift`：已安裝 App、Sequoia UUID 容器與知識庫解析
  - `Scanner/SystemDataScanner.swift`：去重掃描排程器
  - `Cleaner/TrashCleaner.swift`：垃圾桶移動執行器
- `Sources/ClearLensApp/`：原生 macOS SwiftUI 介面
- `Tests/ClearLensCoreTests/`：Swift Testing 單元測試

## 開發與測試

```bash
# 執行全部單元測試
swift test

# 編譯與打包 App 測試
./Scripts/bundle_app.sh
```

## 提交 PR 規範

1. **安全優先**：任何涉及路徑掃描、分類或清理邏輯的變動，必須確保不弱化 `SafetyGuard`，並補上對應單元測試。
2. **零重複計算**：新增掃描路徑時，須檢查是否與 `~/Library/Caches`、`Application Support` 或 `Containers` 重疊並正確排除。
3. **隔離測試**：單元測試不得讀寫或影響真實家目錄與 `~/.Trash`，請使用 `FileManager.default.temporaryDirectory` 與 mock `TrashAction`。
4. 提交前確認 `swift test` 全數通過且無 Swift 6 並發警告。
