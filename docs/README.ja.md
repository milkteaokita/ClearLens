# ClearLens

[English](../README.md) | [繁體中文](./README.zh-Hant.md) | **日本語** | [简体中文](./README.zh-Hans.md) | [한국어](./README.ko.md)

macOS ストレージ設定でひとまとめにされる「**システムデータ / その他**」の内訳を分かりやすい解説・安全度付きで可視化し、復元可能なゴミ箱移動のみで安全に整理できるネイティブ SwiftUI アプリです。

![Platform: macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple)
![Swift: 6.0](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)
![Languages: EN · 繁中 · 日本語 · 简中 · 한국어](https://img.shields.io/badge/i18n-EN%20%7C%20繁中%20%7C%20日本語%20%7C%20简中%20%7C%20한국어-2563EB)
![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)

---

## 主な機能

- **「システムデータ / その他」を重複なしで 8 カテゴリに分解**
  - **アプリキャッシュ**：`~/Library/Caches`（ブラウザ・ストリーミング・サムネイル）
  - **開発者・ツールキャッシュ**：Xcode DerivedData / DeviceSupport / Archives / CoreSimulator、Homebrew、Docker 仮想ディスク（`Docker.raw`）、`~/.npm`、`~/.pnpm-store`、`~/.yarn`、`~/.cache`、`~/.gradle`、`~/.m2`、`~/.cargo`、`~/.ollama/models` など
  - **アプリケーションデータ**：`~/Library/Application Support`（削除済みアプリの残留候補を自動表示）
  - **アプリサンドボックスコンテナ**：`~/Library/Containers` & `Group Containers`（macOS Sequoia の UUID 名コンテナも `.com.apple.containermanagerd.metadata.plist` から実アプリ名・アイコンへ自動解決）
  - **ログと診断レポート**：`~/Library/Logs`、`~/Library/DiagnosticReports`
  - **メール・メッセージ・バックアップ**：`MobileSync/Backup` の端末名・iOS バージョン解析、`Messages/Attachments` の個別検出（`chat.db` は完全保護）、`~/Library/Mail` の読み取り専用確認
  - **システム共有・一時領域**：`/Library/Caches`、`/Library/Logs`、`/Library/Updates`、`/Library/Application Support`、`/private/var/folders` を読み取り専用で可視化
  - **ローカルスナップショットとパージ可能領域**：Time Machine の APFS ローカルスナップショット（`tmutil listlocalsnapshots /`）と APFS パージ可能領域を表示
- **正確な実ブロック集計**：POSIX `fts` により実割り当てブロック（`st_blocks * 512`）を高速計測。APFS スパースファイル、iCloud dataless ファイル、ハードリンク重複除外、シンボリックリンク非追跡に対応。
- **分かりやすい解説＆サブフォルダ展開**：各項目ごとに「何か」「なぜシステムデータに入るのか」「削除の影響」を表示し、内部フォルダの掘り下げや Finder 表示が可能。
- **安全優先設計**：
  - 3段階の安全度：**安全に削除可** / **要確認** / **閲覧のみ（ロック）**
  - **ゴミ箱移動のみ**：`FileManager.trashItem` のみ使用（Finder の「戻す」で復元可能）。完全削除（`rm -rf`）は行いません。
  - **`SafetyGuard` 保護**：`/`、`/System`、個人フォルダ、`Library` 親ディレクトリ、Keychain、Preferences、`chat.db`、`~/Library/Mail`、`.app`、シンボリックリンク経由の迂回を強制ブロック。
  - **完全ローカル動作**：テレメトリなし・アカウント不要・通信なし。

---

## インストール方法

### 方法 1：GitHub Releases からダウンロード（推奨）

1. [Releases](https://github.com/milkteaokita/ClearLens/releases) から最新の `ClearLens-vX.Y.Z-macOS-arm64.zip` をダウンロードします。
2. 同ページの `SHA256SUMS.txt` と SHA-256 チェックサムを照合します：
   ```bash
   shasum -a 256 ClearLens-v*.zip
   ```
3. 解凍して `ClearLens.app` を `/Applications` へ移動します。
4. **初回起動時（公証なしオープンソースビルド）**：
   Ad-hoc 署名のため Gatekeeper でブロックされる場合は、以下を実行してください：
   ```bash
   xattr -dr com.apple.quarantine /Applications/ClearLens.app
   ```
   または「システム設定 → プライバシーとセキュリティ」から「このまま開く」をクリックします。

### 方法 2：ソースコードからビルド

**動作要件**：macOS 14.0+、Xcode 16+（Swift 6.0+）

```bash
git clone https://github.com/milkteaokita/ClearLens.git
cd ClearLens

swift test
./Scripts/bundle_app.sh
open dist/ClearLens.app
```

---

## 多言語設定

**日本語・English・繁體中文・简体中文・한국어** の 5 言語に対応しています。

- **自動追従**：初期設定では macOS の現在言語を自動判定します。
- **アプリ内で即座に切替**：ツールバーの地球アイコン、メニューバー、または設定画面（`⌘,`）から再起動なしで即切り替え可能です。
- **macOS システム設定連携**：正規 `.lproj` と `CFBundleLocalizations` を同梱しているため、「システム設定 → 一般 → 言語と地域 → アプリケーション」から ClearLens 個別の言語も指定できます。

---

## フルディスクアクセス権限

- **権限なしでも利用可能**：`~/Library/Caches`、`Application Support`、開発者キャッシュ等は通常通りスキャンできます。
- **完全解析したい場合**：`~/Library/Mail`、`~/Library/Messages`、`~/Library/Safari`、`MobileSync/Backup` を確認するには、「システム設定 → プライバシーとセキュリティ → フルディスクアクセス」で `ClearLens` を許可し、`⌘R` で再スキャンしてください。

---

## リリース手順

### 自動リリース（GitHub Actions）

```bash
git tag -a v1.1.0 -m "Release v1.1.0"
git push origin v1.1.0
```

`v*` タグのプッシュで [`.github/workflows/release.yml`](../.github/workflows/release.yml) がテスト・パッケージ化・SHA-256 生成・GitHub Release 公開を自動実行します。

### ローカルパッケージ作成

```bash
./Scripts/package_release.sh v1.1.0
```

---

## 免責事項（Disclaimer）

1. **現状有姿（AS IS）**：本ソフトウェアは [MIT License](../LICENSE) に基づき「現状有姿」で提供され、明示・黙示を問わず一切の保証を行いません。
2. **自己責任での利用**：ディスク整理はローカルファイル操作を伴います。ゴミ箱移動および `SafetyGuard` 保護を備えていますが、すべてのサードパーティ製アプリの独自挙動を保証するものではありません。
3. **事前確認とバックアップ**：
   - 「**要確認**」項目（Application Support、コンテナ、Docker、ローカル AI モデル、メッセージ添付、iOS バックアップ等）は必ず中身を確認してください。
   - 実行前に **Time Machine 等のバックアップ**を確保し、各アプリの正常動作を確認してからゴミ箱を空にしてください。
4. **責任の制限**：本ソフトウェアの使用または使用不能により生じたデータ損失・設定初期化・システム障害等について、作者および貢献者は一切の責任を負いません。

---

## 関連ドキュメント

- [MIT License](../LICENSE) | [セキュリティポリシー](../SECURITY.md) | [コントリビューションガイド](../CONTRIBUTING.md) | [変更履歴](../CHANGELOG.md)
