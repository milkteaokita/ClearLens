import ClearLensCore
import SwiftUI

struct ItemInspectorView: View {
    @Bindable var viewModel: ScannerViewModel

    private var lang: AppLanguage { viewModel.effectiveLanguage }

    var body: some View {
        Group {
            if let item = viewModel.inspectedItem {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(alignment: .top, spacing: 12) {
                            ItemIconView(item: item, size: 44)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.name)
                                    .font(.headline)
                                    .fixedSize(horizontal: false, vertical: true)
                                HStack(spacing: 6) {
                                    SafetyBadge(level: item.safetyLevel, language: lang)
                                    if item.isAppInstalled == false {
                                        Text(viewModel.t("inspector.leftover_badge"))
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.purple)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.purple.opacity(0.12), in: Capsule())
                                    }
                                }
                            }
                        }

                        HStack(spacing: 0) {
                            statCell(
                                label: viewModel.t("inspector.stat.size"),
                                value: item.sizeBytes > 0 ? ByteFormatter.string(from: item.sizeBytes) : viewModel.t("inspector.stat.dynamic")
                            )
                            Divider().frame(height: 30)
                            statCell(
                                label: item.isVirtual ? viewModel.t("inspector.stat.snapshots") : viewModel.t("inspector.stat.files"),
                                value: item.fileCount > 0 ? item.fileCount.formatted() : "—"
                            )
                            Divider().frame(height: 30)
                            statCell(
                                label: viewModel.t("inspector.stat.modified"),
                                value: item.lastModified.map(Self.shortDateString) ?? "—"
                            )
                        }
                        .padding(.vertical, 8)
                        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                        if item.isSelectableForTrash {
                            let selected = viewModel.isSelected(item)
                            Button {
                                viewModel.toggleSelection(for: item)
                            } label: {
                                Label(
                                    viewModel.t(selected ? "inspector.cta.selected" : "inspector.cta.select"),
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
                                Text(viewModel.t("inspector.locked_notice"))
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
                            title: viewModel.t("inspector.section.what"),
                            bodyText: item.explanation
                        )

                        infoSection(
                            icon: "macwindow.badge.plus",
                            tint: item.category.color,
                            title: viewModel.t("inspector.section.why"),
                            bodyText: item.whySystemData
                        )

                        infoSection(
                            icon: item.safetyLevel.sfSymbol,
                            tint: item.safetyLevel.color,
                            title: viewModel.t("inspector.section.impact"),
                            bodyText: item.removalImpact
                        )

                        if let guidance = item.manualGuidance {
                            infoSection(
                                icon: "lightbulb.fill",
                                tint: .yellow,
                                title: viewModel.t("inspector.section.guidance"),
                                bodyText: guidance
                            )
                        }

                        if item.accessDeniedCount > 0 {
                            infoSection(
                                icon: "lock.trianglebadge.exclamationmark.fill",
                                tint: .orange,
                                title: viewModel.t("inspector.section.denied"),
                                bodyText: viewModel.f("inspector.section.denied_body", Int64(item.accessDeniedCount))
                            )
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 8) {
                            Text(viewModel.t("inspector.section.location"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                            Text(item.displayPath(in: lang))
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
                                        Label(viewModel.t("inspector.btn.reveal"), systemImage: "folder")
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)

                                    Button {
                                        viewModel.openSubfolderInspector(for: item)
                                    } label: {
                                        Label(viewModel.t("inspector.btn.subfolders"), systemImage: "list.bullet.indent")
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
                                    .help(viewModel.t("inspector.btn.copy_path_help"))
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
                    Text(viewModel.t("inspector.empty.title"))
                        .font(.headline)
                    Text(viewModel.t("inspector.empty.desc"))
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
