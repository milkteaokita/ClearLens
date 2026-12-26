# ClearLens

[English](../README.md) | [繁體中文](./README.zh-Hant.md) | [日本語](./README.ja.md) | **简体中文** | [한국어](./README.ko.md)

原生 macOS SwiftUI 工具，将 macOS 存储空间设置中笼统的“系统数据 / 其他”拆解为清晰的分类、通俗说明与安全分级，并仅通过系统废纸篓执行可还原清理。

![Platform: macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple)
![Swift: 6.0](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)
![Languages: EN · 繁中 · 日本語 · 简中 · 한국어](https://img.shields.io/badge/i18n-EN%20%7C%20繁中%20%7C%20日本語%20%7C%20简中%20%7C%20한국어-2563EB)
![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)

---

## 核心功能

- **8 大“系统数据 / 其他”拆解（零重复计算）**
  - **应用程序缓存**：`~/Library/Caches`（浏览器、流媒体与应用缓存）
  - **开发者与工具缓存**：Xcode DerivedData / DeviceSupport / Archives / CoreSimulator、Homebrew、Docker 虚拟磁盘（`Docker.raw`）、`~/.npm`、`~/.pnpm-store`、`~/.yarn`、`~/.cache`、`~/.gradle`、`~/.m2`、`~/.cargo`、`~/.ollama/models` 等
  - **应用程序数据**：`~/Library/Application Support`（自动标注疑似已卸载应用残留）
  - **应用沙盒容器**：`~/Library/Containers` 与 `Group Containers`（读取 `.com.apple.containermanagerd.metadata.plist`，自动还原 macOS Sequoia UUID 容器对应的真实应用名与图标）
  - **日志与诊断报告**：`~/Library/Logs` 与 `~/Library/DiagnosticReports`
  - **邮件、信息与备份**：解析 `MobileSync/Backup` 设备名与 iOS 版本、独立扫描 `Messages/Attachments`（保护 `chat.db`）、只读透视 `~/Library/Mail`
  - **系统共享与临时空间**：只读透视 `/Library/Caches`、`/Library/Logs`、`/Library/Updates`、`/Library/Application Support`、`/private/var/folders`
  - **本地快照与可清除空间**：检测时间机器 APFS 本地快照（`tmutil listlocalsnapshots /`）与 APFS 可清除空间
- **精准块级统计**：基于 POSIX `fts` 按实际磁盘分配块（`st_blocks * 512`）统计，正确处理 APFS 稀疏文件、iCloud dataless 文件、硬链接去重且不追踪符号链接。
- **白话说明与子文件夹钻取**：右侧面板清晰说明“这是什么”“为何归入系统数据”“移除影响”，支持逐层展开文件夹与在访达中显示。
- **安全分级与防呆**：
  - 三级安全标示：**安全可清** / **谨慎确认** / **仅供查看（锁定）**
  - **仅移至废纸篓**：统一使用 `FileManager.trashItem`（可在访达废纸篓“放回原处”），绝不永久 `rm -rf`。
  - **`SafetyGuard` 路径保护**：强制拦截系统根目录、SIP 目录、个人文件夹、Library 父目录、Keychain、Preferences、`chat.db`、`~/Library/Mail`、`.app` 封装与符号链接绕过。
  - **纯本地运行**：零遥测、零账号、不联网。

---

## 安装方式

### 方式一：从 GitHub Releases 下载（推荐）

1. 前往 [Releases](https://github.com/milkteaokita/ClearLens/releases) 下载最新 `ClearLens-vX.Y.Z-macOS-arm64.zip`。
2. 核对同页提供的 `SHA256SUMS.txt` 校验码：
   ```bash
   shasum -a 256 ClearLens-v*.zip
   ```
3. 解压并将 `ClearLens.app` 拖入 `/Applications`。
4. **首次打开（未经 Apple Developer ID 公证的开源构建）**：
   ```bash
   xattr -dr com.apple.quarantine /Applications/ClearLens.app
   ```
   或在“系统设置 → 隐私与安全性”点击“仍要打开”。

### 方式二：从源码自行构建

**系统要求**：macOS 14.0+、Xcode 16+（Swift 6.0+）

```bash
git clone https://github.com/milkteaokita/ClearLens.git
cd ClearLens

swift test
./Scripts/bundle_app.sh
open dist/ClearLens.app
```

---

## 多语言设置

内置 **5 种语言**：**简体中文**、**繁體中文**、**English**、**日本語**、**한국어**。

- **自动跟随系统**：默认依照当前 macOS 语言自动显示。
- **应用内即时切换**：通过工具栏地球图标、菜单栏或设置窗口（`⌘,`）无需重启即可实时切换全部界面与扫描说明。
- **macOS 系统设置联动**：完整内置 `.lproj` 与 `CFBundleLocalizations`，可在“系统设置 → 通用 → 语言与地区 → 应用程序”中单独为 ClearLens 指定语言。

---

## 权限说明（完全磁盘访问权限）

- **不授权也可使用**：可正常扫描 `~/Library/Caches`、`Application Support`、开发者缓存及大多数容器。
- **完整透视**：macOS 会保护 `~/Library/Mail`、`~/Library/Messages`、`~/Library/Safari` 与 iOS 本地备份。如需完整扫描，请在“系统设置 → 隐私与安全性 → 完全磁盘访问权限”勾选 `ClearLens`，再按 `⌘R` 重新扫描。

---

## Release 发布流程

### 自动发布（GitHub Actions）

```bash
git tag -a v1.1.0 -m "Release v1.1.0"
git push origin v1.1.0
```

推送 `v*` Tag 后，[`.github/workflows/release.yml`](../.github/workflows/release.yml) 会自动执行测试、打包 `.zip`、生成 `SHA256SUMS.txt` 并发布/更新 GitHub Release。

### 本地打包

```bash
./Scripts/package_release.sh v1.1.0
```

---

## 免责条款（Disclaimer）

1. **按现状提供（AS IS）**：本软件依 [MIT License](../LICENSE) 开源，按“现状”提供，不附带任何明示或默示担保。
2. **风险自负**：磁盘清理涉及本地文件操作。尽管 ClearLens 仅移至 macOS 废纸篓并内置 `SafetyGuard` 防呆，仍无法覆盖所有第三方软件的自定义存储逻辑。
3. **清理前请确认并备份**：
   - 对标示为“**谨慎确认**”的项目（如 `Application Support`、沙盒容器、Docker 磁盘、本地 AI 模型、信息附件、iOS 备份），请务必先查看内容再清理。
   - 请保持 **时间机器或云端备份**，并在确认常用软件运行正常后再清空废纸篓。
4. **责任限制**：作者及贡献者不对因使用或无法使用本软件导致的数据丢失、设置重置或系统异常承担任何赔偿责任。

---

## 相关文档

- [MIT License](../LICENSE) | [安全政策](../SECURITY.md) | [贡献指南](../CONTRIBUTING.md) | [更新日志](../CHANGELOG.md)
