import ClearLensCore
import SwiftUI

/// Right-hand native macOS inspector pane that explains *what* an item is,
/// *why* macOS hides it under "系統資料 / 其他", and *what happens* if moved to Trash.
struct ItemInspectorView: View {
    @Bindable var viewModel: ScannerViewModel

    var body: some View {
        Group {
            if let item = viewModel.inspectedItem {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // Top Identity Header
                        HStack(alignment: .top, spacing: 12) {
                            ItemIconView(item: item, size: 44)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.name)
                                    .font(.headline)
                                    .fixedSize(horizontal: false, vertical: true)
                                HStack(spacing: 6) {
                                    SafetyBadge(level: item.safetyLevel)
                                    if item.isAppInstalled == false {
                                        Text("疑似已移除 App 殘留")
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.purple)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.purple.opacity(0.12), in: Capsule())
                                    }
                                }
                            }
                        }

                        // Key Numbers Box
                        HStack(spacing: 0) {
                            statCell(
                                label: "實際佔用",
                                value: item.sizeBytes > 0 ? ByteFormatter.string(from: item.sizeBytes) : "動態管理"
                            )
                            Divider().frame(height: 30)
                            statCell(
                                label: item.isVirtual ? "快照數" : "檔案數",
                                value: item.fileCount > 0 ? item.fileCount.formatted() : "—"
                            )
                            Divider().frame(height: 30)
                            statCell(
                                label: "最後修改",
                                value: item.lastModified.map(Self.shortDateString) ?? "—"
                            )
                        }
                        .padding(.vertical, 8)
                        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                        // Action CTA
                        if item.isSelectableForTrash {
                            let selected = viewModel.isSelected(item)
                            Button {
                                viewModel.toggleSelection(for: item)
                            } label: {
                                Label(
                                    selected ? "已加入清理清單（點擊取消）" : "加入清理清單（移至垃圾桶）",
                                    systemImage: selected ? "checkmark.circle.fill" : "trash"
                                )
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(selected ? .secondary : (item.safetyLevel == .safe ? .green : .orange))
                            .controlSize(.regular)
                        } else {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "lock.shield.fill")
                                    .foregroundStyle(.indigo)
                                Text("受保護項目：ClearLens 鎖定為「僅供檢視」，防止誤刪系統或重要資料。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.indigo.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }

                        Divider()

                        infoSection(
                            icon: "questionmark.circle.fill",
                            tint: .accentColor,
                            title: "這是什麼？",
                            bodyText: item.explanation
                        )

                        infoSection(
                            icon: "macwindow.badge.plus",
                            tint: item.category.color,
                            title: "為何 macOS 歸類為「系統資料 / 其他」？",
                            bodyText: item.whySystemData
                        )

                        infoSection(
                            icon: item.safetyLevel.sfSymbol,
                            tint: item.safetyLevel.color,
                            title: "移至垃圾桶後的影響",
                            bodyText: item.removalImpact
                        )

                        if let guidance = item.manualGuidance {
                            infoSection(
                                icon: "lightbulb.fill",
                                tint: .yellow,
                                title: "建議處理方式",
                                bodyText: guidance
                            )
                        }

                        if item.accessDeniedCount > 0 {
                            infoSection(
                                icon: "lock.trianglebadge.exclamationmark.fill",
                                tint: .orange,
                                title: "權限受限提示",
                                bodyText: "此目錄內有 \(item.accessDeniedCount) 個子路徑受 macOS 隱私權限限制無法讀取，實際大小可能高於目前顯示值。"
                            )
                        }

                        Divider()

                        // File path & utilities
                        VStack(alignment: .leading, spacing: 8) {
                            Text("實際位置")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                            Text(item.displayPath)
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                            if let url = item.url {
                                HStack(spacing: 8) {
                                    Button {
                                        viewModel.revealInFinder(url)
                                    } label: {
                                        Label("在 Finder 顯示", systemImage: "folder")
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)

                                    Button {
                                        viewModel.openSubfolderInspector(for: item)
                                    } label: {
                                        Label("展開內部", systemImage: "list.bullet.indent")
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)

                                    Button {
                                        viewModel.copyToClipboard(url.path)
                                    } label: {
                                        Image(systemName: "doc.on.doc")
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                    .help("複製完整路徑")
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "sidebar.right")
                        .font(.system(size: 32))
                        .foregroundStyle(.secondary)
                    Text("點選左側任一項目")
                        .font(.headline)
                    Text("即可查看該資料夾的用途說明、安全等級與刪除影響。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func statCell(label: String, value: String) -> some View {
        VStack(spacing: 3) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.weight(.semibold).monospacedDigit())
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private func infoSection(icon: String, tint: Color, title: String, bodyText: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
            Text(bodyText)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private static func shortDateString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy/MM/dd"
        return formatter.string(from: date)
    }
}
