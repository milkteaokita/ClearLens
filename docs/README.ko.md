# ClearLens

[English](../README.md) | [繁體中文](./README.zh-Hant.md) | [日本語](./README.ja.md) | [简体中文](./README.zh-Hans.md) | **한국어**

macOS 저장 공간 설정에서 모호하게 묶여 표시되는 **'시스템 데이터 / 기타'**를 명확한 카테고리, 쉬운 설명, 안전 등급으로 분석하고 복원 가능한 휴지통 이동만으로 안전하게 정리하는 네이티브 SwiftUI 앱입니다.

![Platform: macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple)
![Swift: 6.0](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)
![Languages: EN · 繁中 · 日本語 · 简中 · 한국어](https://img.shields.io/badge/i18n-EN%20%7C%20繁中%20%7C%20日本語%20%7C%20简中%20%7C%20한국어-2563EB)
![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)

---

## 주요 기능

- **중복 계산 없는 8대 '시스템 데이터 / 기타' 정밀 분해**
  - **앱 캐시**: `~/Library/Caches` (브라우저, 스트리밍, 썸네일 캐시)
  - **개발자 및 도구 캐시**: Xcode DerivedData / DeviceSupport / Archives / CoreSimulator, Homebrew, Docker 가상 디스크(`Docker.raw`), `~/.npm`, `~/.pnpm-store`, `~/.yarn`, `~/.cache`, `~/.gradle`, `~/.m2`, `~/.cargo`, `~/.ollama/models` 등
  - **응용 프로그램 데이터**: `~/Library/Application Support` (삭제된 앱 잔여 데이터 후보 표시)
  - **앱 샌드박스 컨테이너**: `~/Library/Containers` 및 `Group Containers` (`.com.apple.containermanagerd.metadata.plist`를 읽어 macOS Sequoia UUID 컨테이너를 실제 앱 이름과 아이콘으로 복원)
  - **로그 및 진단 리포트**: `~/Library/Logs`, `~/Library/DiagnosticReports`
  - **메일, 메시지 및 백업**: `MobileSync/Backup` 기기명·iOS 버전 파싱, `Messages/Attachments` 분리 스캔(`chat.db` 완전 보호), `~/Library/Mail` 읽기 전용 조회
  - **시스템 공유 및 임시 영역**: `/Library/Caches`, `/Library/Logs`, `/Library/Updates`, `/Library/Application Support`, `/private/var/folders` 읽기 전용 분석
  - **로컬 스냅샷 및 제거 가능 공간**: Time Machine APFS 로컬 스냅샷(`tmutil listlocalsnapshots /`) 및 APFS 제거 가능 공간 표시
- **정확한 블록 단위 측정**: POSIX `fts`로 실제 할당 디스크 블록(`st_blocks * 512`)을 고속 집계하며 APFS 희소 파일, iCloud dataless 파일, 하드링크 중복 제외 및 심볼릭 링크 비추적을 지원합니다.
- **쉬운 설명 및 하위 폴더 탐색**: 각 항목이 무엇인지, 왜 시스템 데이터에 포함되는지, 삭제 시 어떤 영향이 있는지 설명하며 하위 폴더 드릴다운과 Finder 보기를 지원합니다.
- **안전 우선 설계**:
  - 3단계 안전 등급: **안전 삭제** / **확인 필요** / **조회 전용(잠금)**
  - **휴지통 이동 전용**: `FileManager.trashItem`만 사용(Finder 휴지통에서 되돌리기 가능), 영구 삭제(`rm -rf`) 없음
  - **`SafetyGuard` 경로 보호**: 루트, `/System`, 개인 폴더, `Library` 상위 경로, Keychain, Preferences, `chat.db`, `~/Library/Mail`, `.app` 번들 및 심볼릭 링크 우회를 강제 차단
  - **100% 로컬 동작**: 텔레메트리 없음 · 계정 불필요 · 네트워크 통신 없음

---

## 설치 방법

### 방법 1: GitHub Releases에서 다운로드 (권장)

1. [Releases](https://github.com/milkteaokita/ClearLens/releases) 페이지에서 최신 `ClearLens-vX.Y.Z-macOS-arm64.zip`을 다운로드합니다.
2. 같은 페이지의 `SHA256SUMS.txt`와 SHA-256 해시를 검증합니다:
   ```bash
   shasum -a 256 ClearLens-v*.zip
   ```
3. 압축을 풀고 `ClearLens.app`을 `/Applications` 폴더로 이동합니다.
4. **최초 실행(공증되지 않은 오픈소스 Ad-hoc 빌드)**:
   Gatekeeper 경고가 표시되면 터미널에서 다음을 실행하세요:
   ```bash
   xattr -dr com.apple.quarantine /Applications/ClearLens.app
   ```
   또는 **시스템 설정 → 개인정보 보호 및 보안**에서 **확인 없이 열기**를 클릭합니다.

### 방법 2: 소스 코드에서 직접 빌드

**요구 사항**: macOS 14.0+, Xcode 16+ (Swift 6.0+)

```bash
git clone https://github.com/milkteaokita/ClearLens.git
cd ClearLens

swift test
./Scripts/bundle_app.sh
open dist/ClearLens.app
```

---

## 다국어 지원

**한국어 · English · 繁體中文 · 日本語 · 简体中文** 5개 언어를 기본 내장하고 있습니다.

- **자동 감지**: 기본값은 macOS 현재 언어를 자동으로 따릅니다.
- **앱 내 즉시 전환**: 툴바의 지구본 아이콘, 메뉴 막대 또는 설정(`⌘,`)에서 재시작 없이 UI와 스캔 항목 설명을 즉시 전환할 수 있습니다.
- **macOS 시스템 설정 연동**: 표준 `.lproj` 번들과 `CFBundleLocalizations`를 포함하므로 **시스템 설정 → 일반 → 언어 및 지역 → 응용 프로그램**에서도 ClearLens 개별 언어를 설정할 수 있습니다.

---

## 전체 디스크 접근 권한

- **권한 없이도 사용 가능**: `~/Library/Caches`, `Application Support`, 개발자 캐시 등 대부분 항목을 정상 스캔합니다.
- **전체 분석 권장**: `~/Library/Mail`, `~/Library/Messages`, `~/Library/Safari`, iOS 로컬 백업을 확인하려면 **시스템 설정 → 개인정보 보호 및 보안 → 전체 디스크 접근 권한**에서 `ClearLens`를 활성화한 뒤 `⌘R`로 다시 스캔하세요.

---

## 릴리스 절차

### 자동 릴리스 (GitHub Actions)

```bash
git tag -a v1.1.0 -m "Release v1.1.0"
git push origin v1.1.0
```

`v*` 태그를 푸시하면 [`.github/workflows/release.yml`](../.github/workflows/release.yml)이 테스트, `.zip` 패키징, `SHA256SUMS.txt` 생성 및 GitHub Release 발행을 자동 수행합니다.

### 로컬 패키징

```bash
./Scripts/package_release.sh v1.1.0
```

---

## 면책 조항 (Disclaimer)

1. **있는 그대로 제공 (AS IS)**: 본 소프트웨어는 [MIT License](../LICENSE) 하에 어떠한 명시적·묵시적 보증 없이 제공됩니다.
2. **사용자 책임**: 디스크 정리는 로컬 파일 시스템 작업입니다. ClearLens는 휴지통 이동 전용 및 `SafetyGuard` 보호를 적용하지만 모든 서드파티 앱의 독자적 데이터 저장 방식을 보장할 수는 없습니다.
3. **사전 확인 및 백업 권장**:
   - **확인 필요** 등급 항목(Application Support, 컨테이너, Docker 디스크, 로컬 AI 모델, 메시지 첨부, iOS 백업 등)은 반드시 내용을 먼저 확인하세요.
   - 정리 전 **Time Machine 또는 클라우드 백업**을 유지하고, 주요 앱이 정상 작동하는지 확인한 뒤 휴지통을 비우세요.
4. **책임 제한**: 본 소프트웨어의 사용 또는 사용 불가로 발생한 데이터 손실, 설정 초기화, 시스템 오류에 대해 작성자 및 기여자는 책임을 지지 않습니다.

---

## 추가 문서

- [MIT License](../LICENSE) | [보안 정책](../SECURITY.md) | [기여 가이드](../CONTRIBUTING.md) | [변경 로그](../CHANGELOG.md)
