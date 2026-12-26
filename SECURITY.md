# Security Policy

## 安全設計原則

1. **不永久刪除檔案**：所有清理操作一律透過 macOS 原生 `FileManager.trashItem(at:resultingItemURL:)` 移至系統垃圾桶，保留 Finder「還原」能力。
2. **多層防呆 (`SafetyGuard`)**：
   - 在掃描階段自動將受保護路徑鎖定為 `inspectOnly`。
   - 在執行清理前對每筆路徑二次驗證，同時檢查標準化路徑與 `resolvingSymlinksInPath()` 解析後路徑，防止符號連結繞過。
   - 嚴格封鎖 `/`、`/System`、`/usr`、`/Library/Keychains`、`~`、個人目錄（Desktop / Documents / Downloads 等）、`~/Library` 父目錄、Keychains、Preferences、`chat.db`、`~/Library/Mail`、`.app` / `.kext` / `.photoslibrary` 等封裝。
3. **零網路傳輸與零遙測**：本專案不包含任何網路請求、分析 SDK 或資料上傳行為。
4. **最小權限**：不要求 `sudo` 或管理員提權；完整磁碟取用權限（Full Disk Access）為選用項目，僅用於唯讀掃描 TCC 受保護目錄。

## 回報安全漏洞

若發現任何可能導致誤刪受保護路徑、繞過 `SafetyGuard` 或其他安全疑慮的問題：

- **請勿在公開 Issue 揭露可直接觸發誤刪的細節**。
- 請透過 GitHub Repository 的 **Security → Advisories → Report a vulnerability** 私下回報，或直接聯繫維護者。
- 請附上重現步驟、macOS 版本與受影響路徑，我們將優先修復並於修正後公開說明。
